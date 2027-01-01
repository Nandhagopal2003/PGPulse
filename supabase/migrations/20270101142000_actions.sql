-- Every change that involves money, a bed or another person goes through one of
-- these functions. Each checks who is calling and the current state first.
-- Error messages are written for the person using the app.

-- Accounts -------------------------------------------------------------------

-- New accounts always start as tenants, whatever the app sends.
create function private.handle_new_user() returns trigger
language plpgsql security definer set search_path = ''
as $$
declare
  v_phone text := right(regexp_replace(coalesce(new.raw_user_meta_data ->> 'phone', ''), '\D', '', 'g'), 10);
begin
  insert into public.profiles (id, full_name, email, phone)
  values (
    new.id,
    left(trim(coalesce(new.raw_user_meta_data ->> 'full_name',
                       new.raw_user_meta_data ->> 'name', '')), 100),
    new.email,
    case when v_phone ~ '^[6-9][0-9]{9}$' then v_phone end
  );
  return new;
end $$;

create trigger on_auth_user_created after insert on auth.users
  for each row execute function private.handle_new_user();

create function private.sync_user_email() returns trigger
language plpgsql security definer set search_path = ''
as $$
begin
  update public.profiles set email = new.email where id = new.id;
  return new;
end $$;

create trigger on_auth_user_email_changed after update of email on auth.users
  for each row when (old.email is distinct from new.email)
  execute function private.sync_user_email();

create function private.touch_updated_at() returns trigger
language plpgsql set search_path = ''
as $$ begin new.updated_at := now(); return new; end $$;

create trigger touch before update on public.profiles
  for each row execute function private.touch_updated_at();
create trigger touch before update on public.tenant_profiles
  for each row execute function private.touch_updated_at();
create trigger touch before update on public.room_tasks
  for each row execute function private.touch_updated_at();

-- Checks used below ----------------------------------------------------------

create function private.require_user() returns uuid
language plpgsql stable set search_path = ''
as $$
begin
  if auth.uid() is null then
    raise exception 'Please sign in first.' using errcode = '42501';
  end if;
  return auth.uid();
end $$;

create function private.require_admin() returns void
language plpgsql stable set search_path = ''
as $$
begin
  if not private.is_admin() then
    raise exception 'Only an admin can do this.' using errcode = '42501';
  end if;
end $$;

create function private.require_pg_owner(p_pg_id uuid) returns void
language plpgsql stable set search_path = ''
as $$
begin
  if auth.uid() is null or p_pg_id is null
     or p_pg_id not in (select private.owned_pg_ids()) then
    raise exception 'Only the owner of this PG can do this.' using errcode = '42501';
  end if;
end $$;

create function private.require_pg_staff(p_pg_id uuid) returns void
language plpgsql stable set search_path = ''
as $$
begin
  if auth.uid() is null or p_pg_id is null
     or p_pg_id not in (select private.staff_pg_ids()) then
    raise exception 'Only the owner or warden of this PG can do this.' using errcode = '42501';
  end if;
end $$;

create function private.my_stay() returns public.tenants
language plpgsql stable security definer set search_path = ''
as $$
declare v public.tenants;
begin
  perform private.require_user();
  select * into v from public.tenants where user_id = auth.uid() and left_at is null;
  if not found then
    raise exception 'You do not have an active stay.';
  end if;
  return v;
end $$;

-- First month is charged from the move-in day; later months in full.
create function private.prorated_rent(p_rent integer, p_check_in date, p_month date)
returns integer language sql immutable set search_path = ''
as $$
  select case
    when date_trunc('month', p_check_in) = date_trunc('month', p_month) then
      round(p_rent::numeric
        * (d.days - extract(day from p_check_in)::integer + 1) / d.days)::integer
    else p_rent
  end
  from (select extract(day from (date_trunc('month', p_month)
    + interval '1 month - 1 day'))::integer as days) d
$$;

-- Owners and PGs -------------------------------------------------------------

create function public.review_owner_application(
  p_application_id uuid, p_approve boolean, p_note text default null
) returns void
language plpgsql security definer set search_path = ''
as $$
declare
  a public.owner_applications;
  v_note text := nullif(trim(p_note), '');
begin
  perform private.require_admin();
  select * into a from public.owner_applications where id = p_application_id for update;
  if not found or a.status <> 'pending' then
    raise exception 'This application has already been reviewed.';
  end if;
  if not p_approve and v_note is null then
    raise exception 'Write a reason so the owner knows what to fix.';
  end if;

  update public.owner_applications
  set status = case when p_approve then 'approved' else 'rejected' end::public.review_status,
      reviewed_at = now(), review_note = v_note
  where id = a.id;

  if p_approve then
    update public.profiles set role = 'owner' where id = a.user_id and role <> 'admin';
    insert into public.pgs (owner_id, name, area, address, contact_name, contact_phone,
      floors, price_from, deposit, sharing, ac, food, gender, amenities, photo_paths)
    values (
      a.user_id, a.business_name,
      coalesce(nullif(trim(a.area), ''), nullif(trim(split_part(a.address, ',', 1)), ''), a.business_name),
      a.address, a.owner_name, a.mobile, coalesce(a.floors, 1),
      coalesce((select min(value::integer) from jsonb_each_text(a.sharing_rents)
                where value ~ '^[0-9]{1,6}$'), 0),
      least(greatest(coalesce(a.advance_amount, 0), 0), 1000000),
      coalesce((select array_agg(key::smallint order by key) from jsonb_object_keys(a.sharing_rents) key
                where key in ('1', '2', '3', '4')), '{}'),
      coalesce(a.ac_type = 'AC', false), 'Food' = any (a.facilities),
      case when a.pg_type = 'Women' then 'women' else 'men' end::public.pg_gender,
      a.facilities, a.photo_paths
    )
    on conflict do nothing;
  end if;
end $$;

create function public.review_pg(p_pg_id uuid, p_approve boolean, p_reason text default null)
returns void
language plpgsql security definer set search_path = ''
as $$
begin
  perform private.require_admin();
  if not p_approve and nullif(trim(p_reason), '') is null then
    raise exception 'Write a reason so the owner knows what to fix.';
  end if;
  update public.pgs
  set listing_status = case when p_approve then 'live' else 'rejected' end::public.listing_status,
      rejection_reason = case when p_approve then null else trim(p_reason) end,
      owner_id_verified = owner_id_verified or p_approve
  where id = p_pg_id and archived_at is null;
  if not found then raise exception 'This PG no longer exists.'; end if;
end $$;

-- Editing a rejected PG sends it back for review.
create function private.before_pg_update() returns trigger
language plpgsql set search_path = ''
as $$
begin
  new.updated_at := now();
  if old.listing_status = 'rejected' and new.listing_status = 'rejected'
     and (new.name, new.area, new.address, new.photo_paths, new.contact_phone, new.price_from,
          new.has_tneb_bill, new.floors, new.sharing, new.gender, new.amenities)
       is distinct from
         (old.name, old.area, old.address, old.photo_paths, old.contact_phone, old.price_from,
          old.has_tneb_bill, old.floors, old.sharing, old.gender, old.amenities) then
    new.listing_status := 'pending';
    new.rejection_reason := null;
  end if;
  if new.floors < old.floors and exists (
    select 1 from public.rooms where pg_id = new.id and floor > new.floors
  ) then
    raise exception 'Remove the rooms on the upper floors first.';
  end if;
  return new;
end $$;
create trigger before_update before update on public.pgs
  for each row execute function private.before_pg_update();

create function public.remove_pg(p_pg_id uuid) returns void
language plpgsql security definer set search_path = ''
as $$
begin
  perform private.require_pg_owner(p_pg_id);
  if exists (select 1 from public.tenants where pg_id = p_pg_id and left_at is null)
     or exists (select 1 from public.bookings where pg_id = p_pg_id and (
       status in ('requested', 'approved')
       or (status = 'confirmed' and actual_move_out_at is null))) then
    raise exception 'This PG still has tenants or open bookings.';
  end if;
  update public.pgs set archived_at = now() where id = p_pg_id;
end $$;

-- Rooms create their own beds: A, B, C, D up to the sharing count.
create function private.before_room_write() returns trigger
language plpgsql security definer set search_path = ''
as $$
begin
  if not exists (select 1 from public.pgs
                 where id = new.pg_id and archived_at is null and new.floor <= floors) then
    raise exception 'Select an existing floor for this room.';
  end if;
  return new;
end $$;
create trigger before_write before insert or update on public.rooms
  for each row execute function private.before_room_write();

create function private.sync_room_beds() returns trigger
language plpgsql security definer set search_path = ''
as $$
begin
  delete from public.beds where room_id = new.id and ascii(code) >= 65 + new.sharing;
  insert into public.beds (room_id, pg_id, code)
  select new.id, new.pg_id, chr(64 + n) from generate_series(1, new.sharing) n
  on conflict (room_id, code) do nothing;
  return new;
end $$;
create trigger sync_beds after insert or update of sharing on public.rooms
  for each row execute function private.sync_room_beds();

create function private.protect_used_bed() returns trigger
language plpgsql security definer set search_path = ''
as $$
begin
  if old.status <> 'vacant' or exists (
    select 1 from public.bookings where bed_id = old.id and (
      status in ('requested', 'approved')
      or (status = 'confirmed' and actual_move_out_at is null))
  ) then
    raise exception 'Bed % is occupied or has an open booking.', old.code;
  end if;
  return old;
end $$;
create trigger protect_used before delete on public.beds
  for each row execute function private.protect_used_bed();

create function private.count_pg_beds() returns trigger
language plpgsql security definer set search_path = ''
as $$
declare v_pg_id uuid := case when tg_op = 'DELETE' then old.pg_id else new.pg_id end;
begin
  update public.pgs p
  set total_beds = c.total, beds_available = c.vacant
  from (select count(*) as total, count(*) filter (where status = 'vacant') as vacant
        from public.beds where pg_id = v_pg_id) c
  where p.id = v_pg_id and (p.total_beds, p.beds_available) is distinct from (c.total, c.vacant);
  return null;
end $$;
create trigger count_beds after insert or delete or update of status on public.beds
  for each row execute function private.count_pg_beds();

-- What a tenant sees when choosing a bed. Shows no one's personal details.
create function public.bed_openings(p_pg_id uuid)
returns table (bed_id uuid, room_number text, floor integer, bed_code text,
  sharing smallint, ac boolean, monthly_rent integer, available_from date)
language sql stable security definer set search_path = ''
as $$
  select b.id, r.number, r.floor, b.code, r.sharing, r.ac,
    coalesce(r.monthly_rent, p.price_from),
    case when b.status = 'notice' then t.check_out end
  from public.beds b
  join public.rooms r on r.id = b.room_id
  join public.pgs p on p.id = b.pg_id
  left join public.tenants t on t.bed_id = b.id and t.left_at is null
  where b.pg_id = p_pg_id and p.listing_status = 'live' and p.archived_at is null
    and auth.uid() is not null
    and (b.status = 'vacant' or (b.status = 'notice' and t.check_out is not null))
    and not exists (select 1 from public.bookings k
                    where k.bed_id = b.id and k.status = 'approved')
  order by (b.status = 'notice'), t.check_out nulls first, r.number, b.code
$$;

-- Bookings -------------------------------------------------------------------

-- An approved booking is held for 6 hours unless the tenant has sent a payment.
create function private.expire_bookings() returns void
language sql security definer set search_path = ''
as $$
  update public.bookings set status = 'expired'
  where status = 'approved' and payment_submitted_at is null
    and approved_at < now() - interval '6 hours'
$$;

create function public.request_booking(
  p_bed_id uuid, p_move_in date, p_guest_name text, p_phone text
) returns text
language plpgsql security definer set search_path = ''
as $$
declare
  v_user uuid := private.require_user();
  o record;
  v_id text;
begin
  select b.id as bed_id, b.code, b.status, r.number, r.sharing, r.ac,
         coalesce(r.monthly_rent, p.price_from) as rent, p.id as pg_id, p.name, p.deposit,
         p.owner_id, t.check_out
  into o
  from public.beds b
  join public.rooms r on r.id = b.room_id
  join public.pgs p on p.id = b.pg_id
  left join public.tenants t on t.bed_id = b.id and t.left_at is null
  where b.id = p_bed_id and p.listing_status = 'live' and p.archived_at is null;

  if not found or o.status not in ('vacant', 'notice') then
    raise exception 'This bed is not available. Choose another bed.';
  end if;
  if o.owner_id = v_user then
    raise exception 'You cannot book a bed in your own PG.';
  end if;
  if p_move_in is null or p_move_in < private.today()
     or p_move_in > private.today() + 180 then
    raise exception 'Choose a move-in date within the next 6 months.';
  end if;
  if o.status = 'notice' and (o.check_out is null or p_move_in < o.check_out) then
    raise exception 'This bed is free only after the current tenant leaves.';
  end if;
  if (select count(*) from public.bookings
      where user_id = v_user and status = 'requested') >= 5 then
    raise exception 'You already have 5 open requests. Cancel one first.';
  end if;

  insert into public.bookings (pg_id, bed_id, user_id, pg_name, room_number, bed_code,
    guest_name, phone, sharing, ac, move_in, rent, deposit, booking_amount)
  values (o.pg_id, o.bed_id, v_user, o.name, o.number, o.code, trim(p_guest_name), p_phone,
    o.sharing, o.ac, p_move_in, o.rent, o.deposit,
    private.prorated_rent(o.rent, p_move_in, p_move_in))
  returning id into v_id;
  return v_id;
exception when unique_violation then
  raise exception 'You have already requested this bed.';
end $$;

create function private.booking_for_owner(p_booking_id text) returns public.bookings
language plpgsql security definer set search_path = ''
as $$
declare b public.bookings;
begin
  select * into b from public.bookings where id = p_booking_id;
  perform private.require_pg_owner(b.pg_id);
  -- Lock the bed first so two approvals for it cannot run at once.
  perform 1 from public.beds where id = b.bed_id for update;
  perform private.expire_bookings();
  select * into b from public.bookings where id = p_booking_id for update;
  return b;
end $$;

create function public.approve_booking(p_booking_id text) returns void
language plpgsql security definer set search_path = ''
as $$
declare b public.bookings := private.booking_for_owner(p_booking_id);
begin
  if b.status <> 'requested' then
    raise exception 'This request is no longer open.';
  end if;
  if not exists (select 1 from public.beds where id = b.bed_id and status = 'vacant')
     or exists (select 1 from public.bookings where bed_id = b.bed_id and (
       status = 'approved' or (status = 'confirmed' and actual_move_out_at is null))) then
    raise exception 'This bed is not vacant yet.';
  end if;
  if exists (select 1 from public.bookings where bed_id = b.bed_id
             and status = 'requested' and (created_at, id) < (b.created_at, b.id)) then
    raise exception 'Someone asked for this bed earlier. Answer that request first.';
  end if;
  update public.bookings set status = 'approved', approved_at = now() where id = b.id;
end $$;

create function public.reject_booking(p_booking_id text, p_reason text) returns void
language plpgsql security definer set search_path = ''
as $$
declare b public.bookings := private.booking_for_owner(p_booking_id);
begin
  if b.status not in ('requested', 'approved') then
    raise exception 'This request is no longer open.';
  end if;
  if nullif(trim(p_reason), '') is null then
    raise exception 'Write a reason for the tenant.';
  end if;
  update public.bookings
  set status = 'cancelled', rejection_reason = left(trim(p_reason), 500) where id = b.id;
end $$;

create function public.cancel_booking(p_booking_id text) returns void
language plpgsql security definer set search_path = ''
as $$
begin
  update public.bookings
  set status = 'cancelled', rejection_reason = 'Cancelled by the tenant.'
  where id = p_booking_id and user_id = private.require_user()
    and (status = 'requested' or (status = 'approved' and payment_submitted_at is null));
  if not found then
    raise exception 'This booking can no longer be cancelled here. Contact the owner.';
  end if;
end $$;

-- The tenant says "I have paid". The owner checks the money and confirms.
create function public.submit_booking_payment(
  p_booking_id text, p_method text, p_reference text
) returns void
language plpgsql security definer set search_path = ''
as $$
begin
  perform private.expire_bookings();
  if char_length(trim(coalesce(p_reference, ''))) not between 4 and 64
     or char_length(trim(coalesce(p_method, ''))) not between 2 and 40 then
    raise exception 'Enter the payment app and the transaction number.';
  end if;
  update public.bookings
  set payment_method = trim(p_method), payment_reference = trim(p_reference),
      payment_submitted_at = now()
  where id = p_booking_id and user_id = private.require_user()
    and status = 'approved' and payment_submitted_at is null;
  if not found then
    raise exception 'This booking is not waiting for a payment.';
  end if;
end $$;

create function public.confirm_booking_payment(p_booking_id text) returns uuid
language plpgsql security definer set search_path = ''
as $$
declare
  b public.bookings := private.booking_for_owner(p_booking_id);
  v_tenant_id uuid;
begin
  if b.status <> 'approved' or b.payment_submitted_at is null then
    raise exception 'The tenant has not sent a payment for this booking.';
  end if;
  if not exists (select 1 from public.beds where id = b.bed_id and status = 'vacant') then
    raise exception 'This bed is not vacant.';
  end if;
  if exists (select 1 from public.tenants where user_id = b.user_id and left_at is null) then
    raise exception 'This tenant still has an active stay in another bed.';
  end if;

  update public.bookings set status = 'confirmed', confirmed_at = now() where id = b.id;
  insert into public.tenants (pg_id, bed_id, user_id, booking_id, name, phone, email,
    room_number, bed_code, rent, check_in, emergency_name, emergency_phone)
  select b.pg_id, b.bed_id, b.user_id, b.id, b.guest_name, b.phone, p.email,
    b.room_number, b.bed_code, b.rent, b.move_in,
    coalesce(tp.emergency_contact_name, ''), coalesce(tp.emergency_contact_phone, '')
  from public.profiles p left join public.tenant_profiles tp on tp.user_id = p.id
  where p.id = b.user_id
  returning id into v_tenant_id;
  insert into public.rent_payments (tenant_id, pg_id, month, amount, status, method, reference,
    submitted_at, confirmed_at, confirmed_by)
  values (v_tenant_id, b.pg_id, date_trunc('month', b.move_in)::date, b.booking_amount, 'paid',
    b.payment_method, b.payment_reference, b.payment_submitted_at, now(), auth.uid());
  update public.beds set status = 'paid', rent_due_date = null where id = b.bed_id;
  update public.bookings
  set status = 'cancelled', rejection_reason = 'Bed taken. Choose another bed or PG.'
  where bed_id = b.bed_id and status = 'requested';
  return v_tenant_id;
end $$;

-- Stays ----------------------------------------------------------------------

create function public.add_walkin_tenant(
  p_bed_id uuid, p_name text, p_phone text, p_rent integer, p_check_in date,
  p_email text default null, p_emergency_name text default '', p_emergency_phone text default ''
) returns uuid
language plpgsql security definer set search_path = ''
as $$
declare o record; v_id uuid;
begin
  select b.id, b.pg_id, b.code, b.status, r.number into o
  from public.beds b join public.rooms r on r.id = b.room_id where b.id = p_bed_id for update of b;
  perform private.require_pg_owner(o.pg_id);
  if o.status <> 'vacant' or exists (
    select 1 from public.bookings where bed_id = o.id and status = 'approved') then
    raise exception 'This bed is taken or held for a booking.';
  end if;
  insert into public.tenants (pg_id, bed_id, name, phone, email, room_number, bed_code, rent,
    check_in, emergency_name, emergency_phone)
  values (o.pg_id, o.id, trim(p_name), p_phone, nullif(trim(p_email), ''), o.number, o.code,
    p_rent, p_check_in, coalesce(p_emergency_name, ''), coalesce(p_emergency_phone, ''))
  returning id into v_id;
  update public.beds set status = 'due', rent_due_date = greatest(p_check_in, private.today())
  where id = o.id;
  return v_id;
end $$;

create function private.finish_stay(p_tenant_id uuid) returns void
language plpgsql security definer set search_path = ''
as $$
declare t public.tenants;
begin
  update public.tenants
  set left_at = now(), check_out = coalesce(check_out, private.today())
  where id = p_tenant_id and left_at is null returning * into t;
  if not found then return; end if;
  update public.beds set status = 'vacant', rent_due_date = null where id = t.bed_id;
  update public.bookings set actual_move_out_at = now(), check_out = t.check_out
  where id = t.booking_id and actual_move_out_at is null;
  update public.leave_requests set status = 'completed', updated_at = now()
  where tenant_id = t.id and status = 'approved';
  update public.leave_requests set status = 'cancelled', updated_at = now()
  where tenant_id = t.id and status = 'pending';
end $$;

create function public.move_out_tenant(p_tenant_id uuid) returns void
language plpgsql security definer set search_path = ''
as $$
begin
  perform private.require_pg_owner((select pg_id from public.tenants where id = p_tenant_id));
  perform private.finish_stay(p_tenant_id);
end $$;

create function public.submit_leave_request(p_move_out date, p_reason text, p_remarks text default '')
returns uuid
language plpgsql security definer set search_path = ''
as $$
declare t public.tenants := private.my_stay(); v_id uuid;
begin
  if p_move_out is null or p_move_out < private.today() or p_move_out < t.check_in then
    raise exception 'Choose today or a later date.';
  end if;
  insert into public.leave_requests (tenant_id, pg_id, booking_id, tenant_name, tenant_phone,
    room_number, requested_move_out, reason, remarks)
  values (t.id, t.pg_id, t.booking_id, t.name, t.phone, t.room_number, p_move_out,
    trim(p_reason), trim(coalesce(p_remarks, '')))
  returning id into v_id;
  return v_id;
exception when unique_violation then
  raise exception 'You already have an open leave request.';
end $$;

create function public.cancel_leave_request(p_request_id uuid) returns void
language plpgsql security definer set search_path = ''
as $$
begin
  update public.leave_requests set status = 'cancelled', updated_at = now()
  where id = p_request_id and status = 'pending'
    and tenant_id in (select private.my_tenant_ids());
  if not found then raise exception 'This leave request is no longer open.'; end if;
end $$;

create function public.review_leave_request(
  p_request_id uuid, p_approve boolean, p_response text default null
) returns void
language plpgsql security definer set search_path = ''
as $$
declare r public.leave_requests; v_response text := nullif(trim(p_response), '');
begin
  select * into r from public.leave_requests where id = p_request_id for update;
  perform private.require_pg_owner(r.pg_id);
  if r.status <> 'pending' then
    raise exception 'This leave request is no longer open.';
  end if;
  if not p_approve and v_response is null then
    raise exception 'Write a reason for the tenant.';
  end if;
  update public.leave_requests
  set status = case when p_approve then 'approved' else 'rejected' end::public.leave_status,
      owner_response = left(v_response, 500), updated_at = now()
  where id = r.id;
  if p_approve then
    update public.tenants set check_out = r.requested_move_out where id = r.tenant_id;
    update public.beds set status = 'notice'
    where id = (select bed_id from public.tenants where id = r.tenant_id);
  end if;
end $$;

-- Rent -----------------------------------------------------------------------

create function private.rent_row(p_tenant public.tenants, p_month date)
returns public.rent_payments
language plpgsql security definer set search_path = ''
as $$
declare v_month date := date_trunc('month', p_month)::date; r public.rent_payments;
begin
  if v_month is null or v_month < date_trunc('month', p_tenant.check_in)::date
     or v_month > private.today() + 62 then
    raise exception 'Choose a month during the stay.';
  end if;
  insert into public.rent_payments (tenant_id, pg_id, month, amount)
  values (p_tenant.id, p_tenant.pg_id, v_month,
    private.prorated_rent(p_tenant.rent, p_tenant.check_in, v_month) + p_tenant.eb_share)
  on conflict (tenant_id, month) do nothing;
  select * into r from public.rent_payments
  where tenant_id = p_tenant.id and month = v_month for update;
  return r;
end $$;

create function public.submit_rent_payment(p_month date, p_method text, p_reference text)
returns void
language plpgsql security definer set search_path = ''
as $$
declare r public.rent_payments := private.rent_row(private.my_stay(), p_month);
begin
  if char_length(trim(coalesce(p_reference, ''))) not between 4 and 64
     or char_length(trim(coalesce(p_method, ''))) not between 2 and 40 then
    raise exception 'Enter the payment app and the transaction number.';
  end if;
  if r.status <> 'pending' then
    raise exception 'Rent for this month is already paid or waiting for the owner.';
  end if;
  update public.rent_payments
  set status = 'submitted', method = trim(p_method), reference = trim(p_reference),
      submitted_at = now()
  where id = r.id;
end $$;

-- Used both to confirm a submitted payment and to record cash.
create function public.mark_rent_paid(p_tenant_id uuid, p_month date, p_method text default null)
returns void
language plpgsql security definer set search_path = ''
as $$
declare t public.tenants; r public.rent_payments;
begin
  select * into t from public.tenants where id = p_tenant_id;
  perform private.require_pg_owner(t.pg_id);
  r := private.rent_row(t, p_month);
  if r.status = 'paid' then return; end if;
  update public.rent_payments
  set status = 'paid', method = coalesce(nullif(trim(p_method), ''), r.method, 'Cash'),
      confirmed_at = now(), confirmed_by = auth.uid()
  where id = r.id;
  if t.left_at is null and r.month = date_trunc('month', private.today())::date then
    update public.beds set status = 'paid', rent_due_date = null
    where id = t.bed_id and status = 'due';
  end if;
end $$;

-- Undo, or reject a payment that never arrived.
create function public.mark_rent_unpaid(p_tenant_id uuid, p_month date) returns void
language plpgsql security definer set search_path = ''
as $$
declare t public.tenants; v_month date := date_trunc('month', p_month)::date;
begin
  select * into t from public.tenants where id = p_tenant_id;
  perform private.require_pg_owner(t.pg_id);
  update public.rent_payments
  set status = 'pending', method = null, reference = null, submitted_at = null,
      confirmed_at = null, confirmed_by = null
  where tenant_id = t.id and month = v_month;
  if t.left_at is null and v_month = date_trunc('month', private.today())::date then
    update public.beds set status = 'due', rent_due_date = v_month + 4
    where id = t.bed_id and status = 'paid';
  end if;
end $$;

create function public.submit_pay_later(p_amount integer, p_reason text, p_promise_date date)
returns uuid
language plpgsql security definer set search_path = ''
as $$
declare t public.tenants := private.my_stay(); v_id uuid;
begin
  if p_promise_date is null or p_promise_date <= private.today()
     or p_promise_date > private.today() + 60 then
    raise exception 'Choose a date within the next 60 days.';
  end if;
  insert into public.pay_later_requests (tenant_id, pg_id, tenant_name, amount, reason, promise_date)
  values (t.id, t.pg_id, t.name, p_amount, trim(p_reason), p_promise_date)
  returning id into v_id;
  return v_id;
exception when unique_violation then
  raise exception 'You already have an open pay-later request.';
end $$;

create function public.review_pay_later(p_request_id uuid, p_approve boolean) returns void
language plpgsql security definer set search_path = ''
as $$
declare r public.pay_later_requests;
begin
  select * into r from public.pay_later_requests where id = p_request_id for update;
  perform private.require_pg_owner(r.pg_id);
  if r.status <> 'pending' then
    raise exception 'This request has already been answered.';
  end if;
  update public.pay_later_requests
  set status = case when p_approve then 'approved' else 'rejected' end::public.review_status,
      reviewed_at = now()
  where id = r.id;
  if p_approve then
    update public.beds set rent_due_date = r.promise_date
    where status = 'due' and id = (select bed_id from public.tenants
                                   where id = r.tenant_id and left_at is null);
  end if;
end $$;

-- Complaints and requests ----------------------------------------------------

create function public.raise_complaint(
  p_category public.complaint_category, p_title text, p_detail text default ''
) returns uuid
language plpgsql security definer set search_path = ''
as $$
declare t public.tenants := private.my_stay(); v_id uuid;
begin
  if (select count(*) from public.complaints
      where tenant_id = t.id and created_at > now() - interval '1 day') >= 10 then
    raise exception 'You have sent many complaints today. Please try again tomorrow.';
  end if;
  insert into public.complaints (tenant_id, pg_id, tenant_name, room_number, category, title,
    detail, assigned_warden_id)
  values (t.id, t.pg_id, t.name, t.room_number, p_category, trim(p_title),
    trim(coalesce(p_detail, '')),
    (select user_id from public.warden_assignments
     where pg_id = t.pg_id and active order by created_at limit 1))
  returning id into v_id;
  return v_id;
end $$;

create function public.respond_to_complaint(
  p_complaint_id uuid, p_status public.complaint_status, p_response text default null
) returns void
language plpgsql security definer set search_path = ''
as $$
declare v_response text := nullif(trim(p_response), '');
begin
  perform private.require_pg_staff((select pg_id from public.complaints where id = p_complaint_id));
  update public.complaints
  set status = p_status,
      response = coalesce(v_response, response),
      responded_at = case when v_response is null then responded_at else now() end,
      resolved_at = case when p_status <> 'resolved' then null
                         when status = 'resolved' then coalesce(resolved_at, now())
                         else now() end
  where id = p_complaint_id;
end $$;

create function public.submit_tenant_request(p_title text, p_detail text default '') returns uuid
language plpgsql security definer set search_path = ''
as $$
declare t public.tenants := private.my_stay(); v_id uuid;
begin
  if (select count(*) from public.tenant_requests
      where tenant_id = t.id and created_at > now() - interval '1 day') >= 10 then
    raise exception 'You have sent many requests today. Please try again tomorrow.';
  end if;
  insert into public.tenant_requests (tenant_id, pg_id, tenant_name, tenant_phone, room_number,
    title, detail)
  values (t.id, t.pg_id, t.name, t.phone, t.room_number, trim(p_title), trim(coalesce(p_detail, '')))
  returning id into v_id;
  return v_id;
end $$;

create function public.respond_to_tenant_request(
  p_request_id uuid, p_status public.request_status, p_response text default null
) returns void
language plpgsql security definer set search_path = ''
as $$
begin
  perform private.require_pg_staff((select pg_id from public.tenant_requests where id = p_request_id));
  update public.tenant_requests
  set status = p_status, owner_response = coalesce(nullif(trim(p_response), ''), owner_response),
      updated_at = now()
  where id = p_request_id;
end $$;

-- Wardens --------------------------------------------------------------------

-- Returns the secret for the invitation link. It is not stored, so show it once.
create function public.invite_warden(p_pg_id uuid, p_name text, p_phone text, p_email text)
returns text
language plpgsql security definer set search_path = ''
as $$
declare v_token text := replace(gen_random_uuid()::text || gen_random_uuid()::text, '-', '');
begin
  perform private.require_pg_owner(p_pg_id);
  update public.warden_invitations set status = 'cancelled'
  where pg_id = p_pg_id and email = lower(trim(p_email)) and status = 'pending'
    and expires_at < now();
  insert into public.warden_invitations (token_hash, pg_id, name, phone, email)
  values (encode(sha256(v_token::bytea), 'hex'), p_pg_id, trim(p_name), p_phone, lower(trim(p_email)));
  return v_token;
exception when unique_violation then
  raise exception 'This person already has an open invitation.';
end $$;

create function public.cancel_warden_invitation(p_invitation_id uuid) returns void
language plpgsql security definer set search_path = ''
as $$
begin
  perform private.require_pg_owner(
    (select pg_id from public.warden_invitations where id = p_invitation_id));
  update public.warden_invitations set status = 'cancelled'
  where id = p_invitation_id and status = 'pending';
end $$;

-- The signed-in account must own the invited email address. The link is
-- optional, because proving the email already proves who they are.
create function public.accept_warden_invitation(p_token text default null) returns uuid
language plpgsql security definer set search_path = ''
as $$
declare
  v_user uuid := private.require_user();
  v_email text;
  v_role public.user_role;
  i public.warden_invitations;
begin
  select lower(email) into v_email from auth.users
  where id = v_user and email_confirmed_at is not null;
  if v_email is null then
    raise exception 'Confirm your email address first.';
  end if;
  select * into i from public.warden_invitations
  where status = 'pending' and expires_at > now() and email = v_email
    and (p_token is null or token_hash = encode(sha256(p_token::bytea), 'hex'))
  order by created_at desc limit 1 for update;
  if not found then
    raise exception 'No open Warden invitation for this email. Contact your PG owner.';
  end if;
  select role into v_role from public.profiles where id = v_user;
  if v_role in ('owner', 'admin')
     or exists (select 1 from public.tenants where user_id = v_user and left_at is null) then
    raise exception 'This account is already in use as an owner or tenant. Use another email.';
  end if;

  update public.warden_invitations set status = 'accepted', accepted_by = v_user where id = i.id;
  update public.profiles
  set role = 'warden', full_name = case when full_name = '' then i.name else full_name end,
      phone = coalesce(phone, i.phone)
  where id = v_user;
  insert into public.warden_assignments (pg_id, user_id, name, phone)
  values (i.pg_id, v_user, i.name, i.phone)
  on conflict (pg_id, user_id) do update set active = true, name = excluded.name,
    phone = excluded.phone;
  return i.pg_id;
end $$;

create function public.set_warden_active(p_assignment_id uuid, p_active boolean) returns void
language plpgsql security definer set search_path = ''
as $$
declare a public.warden_assignments;
begin
  select * into a from public.warden_assignments where id = p_assignment_id;
  perform private.require_pg_owner(a.pg_id);
  update public.warden_assignments set active = p_active where id = a.id;
  if not p_active then
    update public.complaints set assigned_warden_id = null
    where pg_id = a.pg_id and assigned_warden_id = a.user_id and status <> 'resolved';
  end if;
end $$;

create function public.set_room_task(p_room_id uuid, p_cleaned boolean, p_needs_repair boolean)
returns void
language plpgsql security definer set search_path = ''
as $$
declare v_pg_id uuid := (select pg_id from public.rooms where id = p_room_id);
begin
  perform private.require_pg_staff(v_pg_id);
  insert into public.room_tasks (room_id, pg_id, cleaned, needs_repair)
  values (p_room_id, v_pg_id, p_cleaned, p_needs_repair)
  on conflict (room_id) do update
    set cleaned = excluded.cleaned, needs_repair = excluded.needs_repair;
end $$;

create function public.review_eb_reading(p_reading_id uuid, p_approve boolean) returns void
language plpgsql security definer set search_path = ''
as $$
begin
  perform private.require_pg_owner((select pg_id from public.eb_readings where id = p_reading_id));
  update public.eb_readings
  set status = case when p_approve then 'approved' else 'rejected' end::public.review_status,
      reviewed_at = now()
  where id = p_reading_id and status = 'pending';
end $$;

-- Platform charges: subscription of 999 a month plus 1% of confirmed bookings.
create function private.create_owner_charges(p_month date) returns void
language sql security definer set search_path = ''
as $$
  insert into public.owner_charges (owner_id, month, booking_count, booking_value,
    subscription, commission)
  select o.owner_id, date_trunc('month', p_month)::date, count(b.id),
    coalesce(sum(b.booking_amount), 0), 999, round(coalesce(sum(b.booking_amount), 0) / 100.0)
  from (select distinct owner_id from public.pgs
        where listing_status = 'live' and archived_at is null) o
  join public.pgs p on p.owner_id = o.owner_id
  left join public.bookings b on b.pg_id = p.id and b.status = 'confirmed'
    and date_trunc('month', b.created_at at time zone 'Asia/Kolkata') = date_trunc('month', p_month)
  group by o.owner_id
  on conflict (owner_id, month) do nothing
$$;

create function public.submit_owner_charge_payment(
  p_charge_id uuid, p_method text, p_reference text
) returns void
language plpgsql security definer set search_path = ''
as $$
begin
  if char_length(trim(coalesce(p_reference, ''))) not between 4 and 64
     or char_length(trim(coalesce(p_method, ''))) not between 2 and 40 then
    raise exception 'Enter the payment app and the transaction number.';
  end if;
  update public.owner_charges
  set status = 'submitted', method = trim(p_method), reference = trim(p_reference),
      submitted_at = now()
  where id = p_charge_id and owner_id = private.require_user() and status = 'pending';
  if not found then raise exception 'This charge is not waiting for a payment.'; end if;
end $$;

create function public.review_owner_charge(p_charge_id uuid, p_received boolean) returns void
language plpgsql security definer set search_path = ''
as $$
begin
  perform private.require_admin();
  update public.owner_charges
  set status = case when p_received then 'paid' else 'pending' end::public.payment_status,
      confirmed_at = case when p_received then now() end
  where id = p_charge_id and status = 'submitted';
  if not found then raise exception 'This charge has no payment to review.'; end if;
end $$;

-- Only signed-in people may call the actions above.
do $$
declare f regprocedure;
begin
  for f in select p.oid from pg_proc p where p.pronamespace = 'public'::regnamespace
           and p.prosecdef loop
    execute format('revoke all on function %s from public, anon', f);
    execute format('grant execute on function %s to authenticated', f);
  end loop;
end $$;
