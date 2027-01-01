import { open } from './harness.mjs'
const db = await open(process.argv[2])
let bad=0, n=0
const run = async (role, uid, sql, p=[]) => { await db.exec(`set role ${role}`); await db.query(`select set_config('request.uid',$1,false)`,[uid??'']); try { return { rows:(await db.query(sql,p)).rows } } catch(e){ return { err:e.message } } finally { await db.exec('reset role') } }
const as = (uid, sql, p) => run('authenticated', uid, sql, p)
const sys = async (sql,p) => (await db.query(sql,p)).rows
const good = (name, r, c=()=>true) => { n++; const ok=!r.err && c(r.rows); if(!ok){bad++; console.log('FAIL', name, JSON.stringify(r).slice(0,300))} return r.rows }
const deny = (name, r, re=/./) => { n++; const ok = r.err ? re.test(r.err) : false; if(!ok){bad++; console.log('FAIL(not denied)', name, JSON.stringify(r).slice(0,300))} }
const eq = (name,a,b) => { n++; if(JSON.stringify(a)!==JSON.stringify(b)){bad++; console.log('FAIL', name, 'got', JSON.stringify(a), 'want', JSON.stringify(b))} }
const user = async (email, meta={}, confirmed=true) => (await sys(`insert into auth.users(email,raw_user_meta_data,email_confirmed_at) values($1,$2,$3) returning id`,[email,meta,confirmed?new Date():null]))[0].id
const inbox = async (uid,type) => (await sys(`select title from public.notifications where user_id=$1 and ($2::text is null or type=$2) order by created_at, title`,[uid,type??null])).map(r=>r.title)
const today=(await sys('select private.today()::text d'))[0].d
const plus = async d => (await sys('select (private.today()+$1::int)::text d',[d]))[0].d

// accounts
const admin=await user('admin@x.in',{full_name:'Admin'}), owner=await user('owner@x.in',{full_name:'Ravi',phone:'+91 98765 43210'}), owner2=await user('owner2@x.in',{name:'Other Owner'})
const t1=await user('t1@x.in',{full_name:'Arun',role:'admin'}), t2=await user('t2@x.in'), stranger=await user('s@x.in'), w=await user('Warden@x.in'), wu=await user('unconf@x.in',{},false)
eq('signup cannot choose role', (await sys('select role from public.profiles where id=$1',[t1]))[0].role,'tenant')
eq('phone cleaned', (await sys('select phone from public.profiles where id=$1',[owner]))[0].phone,'9876543210')
await db.query(`update public.profiles set role='admin' where id=$1`,[admin])
deny('cannot make self admin', await as(t1,`update public.profiles set role='admin' where id='${t1}'`),/permission/)
deny('cannot change stored email', await as(t1,`update public.profiles set email='admin@x.in' where id='${t1}'`),/permission/)
good('edit own name', await as(t1,`update public.profiles set full_name='Arun K', phone='9000000001' where id='${t1}' returning id`), r=>r.length===1)
good('cannot edit others', await as(t1,`update public.profiles set full_name='x' where id='${t2}' returning id`), r=>r.length===0)
good('cannot read other profiles', await as(t1,`select id from public.profiles`), r=>r.length===1)
deny('logged-out sees nothing', await run('anon',null,`select * from public.pgs`),/permission/)
deny('logged-out cannot act', await run('anon',null,`select public.raise_complaint('general','abc')`),/permission/)
good('tenant profile upsert', await as(t1,`insert into public.tenant_profiles(user_id,occupation,emergency_contact_name,emergency_contact_phone) values('${t1}','Student','Mom','9000000009') on conflict(user_id) do update set occupation=excluded.occupation returning id_status`), r=>r[0].id_status==='Not checked')
deny('cannot self-verify ID', await as(t1,`update public.tenant_profiles set id_status='Checked'`),/permission/)

// owner application
const app=`insert into public.owner_applications(owner_name,mobile,email,business_name,address,area,floors,sharing_rents,facilities,pg_type,advance_amount) values('Ravi','9876543210','owner@x.in','Sri PG','12 Main Rd, Porur, Chennai','Porur',2,'{"2":7000,"3":6000}','{Food,Wifi}','Men',5000) returning id`
const a=good('apply', await as(owner,app))[0].id
deny('apply twice', await as(owner,app),/duplicate/)
deny('apply as approved', await as(stranger,`insert into public.owner_applications(owner_name,mobile,email,business_name,address,status) values('Xx','9876543210','e','Biz','address','approved')`),/permission/)
good('others cannot read application', await as(stranger,'select * from public.owner_applications'), r=>r.length===0)
deny('owner cannot approve self', await as(owner,`select public.review_owner_application('${a}',true)`),/admin/)
deny('not yet owner cannot add PG', await as(owner,`insert into public.pgs(name,area,address,price_from,gender) values('Xx','Yy','Zzzzz',1,'men')`),/row-level/)
good('admin approves', await as(admin,`select public.review_owner_application('${a}',true)`))
deny('approve twice', await as(admin,`select public.review_owner_application('${a}',true)`),/already/)
const pg=good('PG created', await as(owner,`select id,price_from,sharing,food,listing_status,deposit from public.pgs`), r=>r.length===1&&r[0].price_from===6000&&r[0].food&&r[0].listing_status==='pending'&&r[0].sharing.length===2)[0].id
eq('admin told', await inbox(admin),['New owner application','PG waiting for review'])
good('pending PG hidden', await as(t1,'select id from public.pgs'), r=>r.length===0)
deny('owner cannot set live', await as(owner,`update public.pgs set listing_status='live'`),/permission/)
deny('owner cannot fake rating', await as(owner,`update public.pgs set rating=5`),/permission/)
deny('reject needs reason', await as(admin,`select public.review_pg('${pg}',false)`),/reason/)
good('reject', await as(admin,`select public.review_pg('${pg}',false,'Blurry photo')`))
good('edit sends back to review', await as(owner,`update public.pgs set contact_phone='9876500000' where id='${pg}' returning listing_status`), r=>r[0].listing_status==='pending')
good('admin makes live', await as(admin,`select public.review_pg('${pg}',true)`))
good('tenant sees live PG', await as(t1,'select id from public.pgs'), r=>r.length===1)
good('other owner cannot edit', await as(owner2,`update public.pgs set name='Hacked' returning id`), r=>r.length===0)

// rooms and beds
const room=good('add room', await as(owner,`insert into public.rooms(pg_id,floor,number,sharing) values('${pg}',1,'101',2) returning id`))[0].id
deny('floor limit', await as(owner,`insert into public.rooms(pg_id,floor,number,sharing) values('${pg}',3,'301',2)`),/floor/)
deny('others cannot add rooms', await as(owner2,`insert into public.rooms(pg_id,floor,number,sharing) values('${pg}',1,'102',2)`),/row-level|floor/)
good('sharing up', await as(owner,`update public.rooms set sharing=3 where id='${room}'`)); eq('beds grow',(await sys('select total_beds t,beds_available a from public.pgs where id=$1',[pg]))[0],{t:3,a:3})
good('sharing down', await as(owner,`update public.rooms set sharing=2 where id='${room}'`)); eq('beds shrink',(await sys('select total_beds t from public.pgs where id=$1',[pg]))[0].t,2)
deny('beds not directly editable', await as(owner,`update public.beds set status='paid'`),/permission/)
good('tenant cannot list beds table', await as(t1,`select * from public.beds`), r=>r.length===0)
const beds=good('tenant sees openings', await as(t1,`select * from public.bed_openings('${pg}')`), r=>r.length===2&&r[0].monthly_rent===6000)
const [A,B]=beds.map(b=>b.bed_id)

// booking
const req=(u,b,d,p='9000000001')=>as(u,`select public.request_booking('${b}','${d}','Arun K','${p}') id`)
deny('past date', await req(t1,A,await plus(-1)),/move-in/); deny('own PG', await req(owner,A,today),/own PG/); deny('bad phone', await req(t1,A,today,'123'),/check/)
const b1=good('request', await req(t1,A,today))[0].id; deny('request twice', await req(t1,A,today),/already/)
await db.exec(`update public.bookings set created_at=created_at-interval '1 min' where id='${b1}'`)
const b2=good('second person queues', await req(t2,A,today,'9000000002'))[0].id
deny('tenant cannot insert booking', await as(t1,`insert into public.bookings(pg_id) values('${pg}')`),/permission/)
deny('tenant cannot approve', await as(t1,`select public.approve_booking('${b1}')`),/owner/); deny('other owner cannot approve', await as(owner2,`select public.approve_booking('${b1}')`),/owner/)
deny('unknown booking', await as(owner,`select public.approve_booking('nope')`),/owner/)
deny('queue order', await as(owner,`select public.approve_booking('${b2}')`),/earlier/)
deny('pay before approval', await as(t1,`select public.submit_booking_payment('${b1}','GPay','UTR1234')`),/not waiting/)
good('approve', await as(owner,`select public.approve_booking('${b1}')`))
deny('double approve same bed', await as(owner,`select public.approve_booking('${b2}')`),/not vacant/)
good('held bed hidden', await as(stranger,`select * from public.bed_openings('${pg}')`), r=>r.length===1)
deny('confirm without payment', await as(owner,`select public.confirm_booking_payment('${b1}')`),/not sent/)
deny('others cannot pay', await as(t2,`select public.submit_booking_payment('${b1}','GPay','UTR1234')`),/not waiting/)
deny('needs reference', await as(t1,`select public.submit_booking_payment('${b1}','GPay','')`),/transaction/)
good('tenant pays', await as(t1,`select public.submit_booking_payment('${b1}','GPay','UTR1234')`))
await db.exec(`update public.bookings set approved_at=now()-interval '9 hours' where id='${b1}'`); await db.exec('select private.expire_bookings()')
eq('paid booking never expires',(await sys('select status from public.bookings where id=$1',[b1]))[0].status,'approved')
deny('tenant cannot confirm own payment', await as(t1,`select public.confirm_booking_payment('${b1}')`),/owner/)
const ten=good('owner confirms', await as(owner,`select public.confirm_booking_payment('${b1}') id`))[0].id
eq('loser cancelled',(await sys('select status,rejection_reason from public.bookings where id=$1',[b2]))[0],{status:'cancelled',rejection_reason:'Bed taken. Choose another bed or PG.'})
eq('bed paid',(await sys('select status from public.beds where id=$1',[A]))[0].status,'paid'); eq('emergency copied',(await sys('select emergency_name from public.tenants where id=$1',[ten]))[0].emergency_name,'Mom')
eq('tenant inbox', await inbox(t1,'booking'),['Booking approved','Booking confirmed']); eq('owner inbox', await inbox(owner,'booking'),['New booking request','New booking request','Booking payment sent'])
good('bookings private', await as(stranger,'select * from public.bookings'), r=>r.length===0); good('other owner blind', await as(owner2,'select * from public.tenants'), r=>r.length===0)
// expiry
const b3=good('req B', await req(t2,B,today,'9000000002'))[0].id; await as(owner,`select public.approve_booking('${b3}')`); await db.exec(`update public.bookings set approved_at=now()-interval '7 hours' where id='${b3}'`)
deny('late payment refused', await as(t2,`select public.submit_booking_payment('${b3}','GPay','UTR99')`),/not waiting/)
await db.exec('select private.expire_bookings()'); eq('expired',(await sys('select status from public.bookings where id=$1',[b3]))[0].status,'expired')
const b4=good('request again', await req(t2,B,today,'9000000002'))[0].id; good('tenant cancels', await as(t2,`select public.cancel_booking('${b4}')`)); deny('others cannot cancel', await as(stranger,`select public.cancel_booking('${b1}')`),/no longer/)

// warden
deny('other owner cannot invite', await as(owner2,`select public.invite_warden('${pg}','Kumar','9000000003','warden@x.in')`),/owner/)
const tok=good('invite', await as(owner,`select public.invite_warden('${pg}','Kumar','9000000003','Warden@x.in') t`))[0].t
deny('token hash hidden', await as(owner,'select token_hash from public.warden_invitations'),/permission/)
deny('stolen link useless', await as(stranger,`select public.accept_warden_invitation('${tok}')`),/No open/); deny('unconfirmed email', await as(wu,`select public.accept_warden_invitation()`),/Confirm/)
deny('wrong token', await as(w,`select public.accept_warden_invitation('bad')`),/No open/); good('warden joins', await as(w,`select public.accept_warden_invitation('${tok}')`)); deny('reuse', await as(w,`select public.accept_warden_invitation('${tok}')`),/No open/)
good('warden sees tenants', await as(w,'select id from public.tenants'), r=>r.length===1); good('warden cannot see payments', await as(w,'select * from public.rent_payments'), r=>r.length===0)
deny('warden cannot approve bookings', await as(w,`select public.approve_booking('${b1}')`),/owner/); deny('warden cannot move out', await as(w,`select public.move_out_tenant('${ten}')`),/owner/)
good('warden cannot change rent', await as(w,`update public.tenants set rent=1 returning id`), r=>r.length===0)
good('gate log', await as(w,`insert into public.gate_events(pg_id,person_name,room_number,arriving) values('${pg}','Arun','101',true) returning id`)); deny('stranger gate log', await as(stranger,`insert into public.gate_events(pg_id,person_name,room_number,arriving) values('${pg}','Arun','101',true)`),/row-level/)
const eb=good('EB reading', await as(w,`insert into public.eb_readings(pg_id,room_number,units) values('${pg}','101',40) returning id`))[0].id
deny('warden cannot approve EB', await as(w,`select public.review_eb_reading('${eb}',true)`),/owner/); good('owner approves EB', await as(owner,`select public.review_eb_reading('${eb}',true)`)); good('room task', await as(w,`select public.set_room_task('${room}',true,false)`))

// complaints, requests
deny('no stay no complaint', await as(stranger,`select public.raise_complaint('general','Hello')`),/active stay/)
const c=good('complain', await as(t1,`select public.raise_complaint('maintenance','Fan broken','Not working') id`))[0].id
eq('assigned to warden',(await sys('select assigned_warden_id w from public.complaints where id=$1',[c]))[0].w,w); eq('warden told', await inbox(w,'complaint'),['New complaint'])
deny('tenant cannot resolve', await as(t1,`select public.respond_to_complaint('${c}','resolved','x')`),/warden/); good('warden resolves', await as(w,`select public.respond_to_complaint('${c}','resolved','Fixed')`)); eq('tenant told', await inbox(t1,'complaint'),['Complaint resolved'])
const q=good('tenant request', await as(t1,`select public.submit_tenant_request('Extra key') id`))[0].id; good('owner answers', await as(owner,`select public.respond_to_tenant_request('${q}','resolved','Done')`))
for(let i=0;i<9;i++) await as(t1,`select public.raise_complaint('general','Spam ${i}')`); deny('complaint spam limit', await as(t1,`select public.raise_complaint('general','One more')`),/many/)

// rent
const nextM=(await sys(`select (date_trunc('month',private.today())+interval '1 month')::date::text d`))[0].d
good('tenant pays rent', await as(t1,`select public.submit_rent_payment('${nextM}','PhonePe','REF777')`)); eq('full month',(await sys('select amount,status from public.rent_payments where tenant_id=$1 and month=$2',[ten,nextM]))[0],{amount:6000,status:'submitted'})
deny('pay twice', await as(t1,`select public.submit_rent_payment('${nextM}','PhonePe','REF777')`),/already/); deny('tenant cannot mark paid', await as(t1,`select public.mark_rent_paid('${ten}','${nextM}')`),/owner/); deny('tenant cannot write payments', await as(t1,`update public.rent_payments set status='paid'`),/permission/)
good('owner rejects', await as(owner,`select public.mark_rent_unpaid('${ten}','${nextM}')`)); good('owner confirms cash', await as(owner,`select public.mark_rent_paid('${ten}','${nextM}','Cash')`)); eq('rent inbox', await inbox(t1,'rent'),['Rent payment not found','Rent received'])
eq('proration',(await sys(`select private.prorated_rent(6000,'2026-04-16','2026-04-01') a, private.prorated_rent(6000,'2026-04-01','2026-04-01') b, private.prorated_rent(6000,'2026-04-16','2026-05-01') c`))[0],{a:3000,b:6000,c:6000})
const pl=good('pay later', await as(t1,`select public.submit_pay_later(3000,'Salary late','${await plus(5)}') id`))[0].id; deny('tenant cannot approve pay later', await as(t1,`select public.review_pay_later('${pl}',true)`),/owner/); good('owner approves pay later', await as(owner,`select public.review_pay_later('${pl}',true)`))
// walk-in
const wk=good('walk-in', await as(owner,`select public.add_walkin_tenant('${B}','Walk In','9000000008',5000,'${today}') id`))[0].id; deny('bed taken', await as(owner,`select public.add_walkin_tenant('${B}','Other','9000000008',5000,'${today}')`),/taken/); deny('cannot remove PG with tenants', await as(owner,`select public.remove_pg('${pg}')`),/still has/); deny('cannot delete used room', await as(owner,`delete from public.rooms where id='${room}'`),/occupied/)
deny('foreign walk-in', await as(owner2,`select public.add_walkin_tenant('${B}','Other','9000000008',5000,'${today}')`),/owner/)
// reminders
await db.exec(`select private.send_reminders('${nextM.slice(0,8)}03')`); eq('paid tenant not reminded',(await inbox(t1,'rent')).filter(x=>x.startsWith('Rent for')).length,0)
await db.exec(`update public.rent_payments set status='pending' where tenant_id='${ten}' and month='${nextM}'; delete from public.pay_later_requests; select private.send_reminders('${nextM.slice(0,8)}03')`); eq('unpaid tenant reminded',(await inbox(t1,'rent')).filter(x=>x.startsWith('Rent for')).length,1)
// leave
const lv=good('leave', await as(t1,`select public.submit_leave_request('${today}','New job') id`))[0].id; deny('leave twice', await as(t1,`select public.submit_leave_request('${today}','New job')`),/already/); deny('warden cannot approve leave', await as(w,`select public.review_leave_request('${lv}',true)`),/owner/)
good('owner approves leave', await as(owner,`select public.review_leave_request('${lv}',true)`)); eq('notice',(await sys('select status from public.beds where id=$1',[A]))[0].status,'notice'); good('notice bed offered later', await as(t2,`select * from public.bed_openings('${pg}')`), r=>r.length===1&&r[0].available_from!==null)
await db.exec('select private.daily_rollover()'); eq('bed free',(await sys('select status from public.beds where id=$1',[A]))[0].status,'vacant'); eq('leave inbox', await inbox(t1,'leave'),['Leave approved','Stay completed']); deny('old tenant cannot complain', await as(t1,`select public.raise_complaint('general','Hello')`),/active stay/)
good('warden off', await as(owner,`select public.set_warden_active((select id from public.warden_assignments),false)`)); good('removed warden blind', await as(w,'select id from public.tenants'), r=>r.length===0); deny('removed warden cannot act', await as(w,`select public.set_room_task('${room}',true,false)`),/warden/)
good('owner moves walk-in out', await as(owner,`select public.move_out_tenant('${wk}')`)); good('remove PG', await as(owner,`select public.remove_pg('${pg}')`)); good('gone from search', await as(stranger,'select * from public.pgs'), r=>r.length===0)
// platform charges
await db.exec(`update public.pgs set archived_at=null; select private.create_owner_charges(private.today())`); const ch=good('owner charge', await as(owner,`select * from public.owner_charges where month='${today.slice(0,8)}01'`), r=>r.length===1&&r[0].booking_count===1&&r[0].subscription===999&&r[0].commission===Math.round(r[0].booking_value/100))[0]
good('owner pays platform', await as(owner,`select public.submit_owner_charge_payment('${ch.id}','GPay','PLAT1')`)); deny('owner cannot confirm own', await as(owner,`select public.review_owner_charge('${ch.id}',true)`),/admin/); good('admin confirms', await as(admin,`select public.review_owner_charge('${ch.id}',true)`))
// push queue
await as(t1,`select public.register_device('${'t'.repeat(40)}','android')`); await db.exec(`select private.notify('${t1}','x','No url','b')`); eq('no push before setup',(await sys('select count(*)::int c from net.calls'))[0].c,0)
await db.exec(`insert into vault.decrypted_secrets values('send_push_url','https://f'),('send_push_secret','s'); select private.notify('${t1}','x','Go','b'); select private.notify('${t2}','x','No phone','b')`); eq('push queued once',(await sys('select count(*)::int c from net.calls'))[0].c,1)
good('mute', await as(t1,`update public.profiles set push_enabled=false where id='${t1}'`)); await db.exec(`select private.notify('${t1}','x','Muted','b')`); eq('muted',(await sys('select count(*)::int c from net.calls'))[0].c,1)
deny('cannot call private code', await as(t1,`select private.notify('${t2}','x','spoof','b')`),/permission/); deny('cannot expire bookings', await as(t1,`select private.daily_rollover()`),/permission/)
// files
good('upload own file', await as(t1,`insert into storage.objects values('avatars','${t1}/me.jpg')`)); deny('upload into another folder', await as(t1,`insert into storage.objects values('avatars','${t2}/me.jpg')`),/row-level/); good('cannot read others files', await as(t2,`select * from storage.objects`), r=>r.length===0)
const open_=await sys(`select relname from pg_class where relnamespace='public'::regnamespace and relkind='r' and not relrowsecurity`); eq('every table locked',open_,[])
const pub=await sys(`select p.proname from pg_proc p where p.pronamespace in ('public'::regnamespace,'private'::regnamespace) and has_function_privilege('anon',p.oid,'execute')`); eq('nothing callable logged-out',pub,[])
const priv=await sys(`select p.proname from pg_proc p where p.pronamespace='private'::regnamespace and has_function_privilege('authenticated',p.oid,'execute') order by 1`); eq('private helpers',priv.map(r=>r.proname),['is_admin','is_owner','my_tenant_ids','owned_pg_ids','staff_pg_ids'])
console.log(bad?`${bad} of ${n} FAILED`:`ALL ${n} CHECKS PASSED`); process.exit(bad?1:0)
