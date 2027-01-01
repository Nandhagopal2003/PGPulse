-- Notifications for every role, push delivery, timed jobs and file storage.

create extension if not exists pg_net;
create extension if not exists pg_cron;

create function private.notify(p_user_id uuid, p_type text, p_title text, p_body text,
  p_data jsonb default '{}'::jsonb) returns void
language plpgsql security definer set search_path = ''
as $$
begin
  if p_user_id is null then return; end if; -- walk-in tenants have no account
  insert into public.notifications (user_id, type, title, body, data)
  values (p_user_id, p_type, left(p_title, 120), left(p_body, 500), p_data);
end $$;

create function private.notify_admins(p_type text, p_title text, p_body text, p_data jsonb)
returns void
language sql security definer set search_path = ''
as $$
  select private.notify(id, p_type, p_title, p_body, p_data)
  from public.profiles where role = 'admin'
$$;

create function private.pg_owner(p_pg_id uuid) returns uuid
language sql stable security definer set search_path = ''
as $$ select owner_id from public.pgs where id = p_pg_id $$;

create function private.tenant_user(p_tenant_id uuid) returns uuid
language sql stable security definer set search_path = ''
as $$ select user_id from public.tenants where id = p_tenant_id $$;

create function private.notify_wardens(p_pg_id uuid, p_type text, p_title text, p_body text,
  p_data jsonb) returns void
language sql security definer set search_path = ''
as $$
  select private.notify(user_id, p_type, p_title, p_body, p_data)
  from public.warden_assignments where pg_id = p_pg_id and active
$$;

create function private.on_booking() returns trigger
language plpgsql security definer set search_path = ''
as $$
declare d jsonb := jsonb_build_object('booking_id', new.id);
begin
  if tg_op = 'INSERT' then
    perform private.notify(private.pg_owner(new.pg_id), 'booking', 'New booking request',
      format('%s asked for room %s, bed %s at %s from %s.', new.guest_name, new.room_number,
        new.bed_code, new.pg_name, to_char(new.move_in, 'DD Mon YYYY')), d);
  elsif new.status <> old.status then
    case new.status
      when 'approved' then
        perform private.notify(new.user_id, 'booking', 'Booking approved',
          format('%s approved your booking. Pay within 6 hours to keep the bed.', new.pg_name), d);
      when 'confirmed' then
        perform private.notify(new.user_id, 'booking', 'Booking confirmed',
          format('Your bed at %s is confirmed. Room %s, bed %s.', new.pg_name, new.room_number,
            new.bed_code), d);
      when 'expired' then
        perform private.notify(new.user_id, 'booking', 'Booking expired',
          format('Payment for %s was not sent in time. You can request the bed again.', new.pg_name), d);
      when 'cancelled' then
        if auth.uid() is not distinct from new.user_id then
          perform private.notify(private.pg_owner(new.pg_id), 'booking', 'Booking cancelled',
            format('%s cancelled the request for room %s, bed %s.', new.guest_name,
              new.room_number, new.bed_code), d);
        else
          perform private.notify(new.user_id, 'booking', 'Booking not accepted',
            format('%s: %s', new.pg_name, new.rejection_reason), d);
        end if;
      else null;
    end case;
  elsif old.payment_submitted_at is null and new.payment_submitted_at is not null then
    perform private.notify(private.pg_owner(new.pg_id), 'booking', 'Booking payment sent',
      format('%s says Rs %s was paid by %s (%s). Check and confirm.', new.guest_name,
        new.booking_amount, new.payment_method, new.payment_reference), d);
  end if;
  return null;
end $$;
create trigger notify after insert or update on public.bookings
  for each row execute function private.on_booking();

create function private.on_complaint() returns trigger
language plpgsql security definer set search_path = ''
as $$
declare d jsonb := jsonb_build_object('complaint_id', new.id);
  v_text text := format('Room %s: %s', new.room_number, new.title);
begin
  if tg_op = 'INSERT' then
    perform private.notify(private.pg_owner(new.pg_id), 'complaint', 'New complaint', v_text, d);
    perform private.notify_wardens(new.pg_id, 'complaint', 'New complaint', v_text, d);
  elsif (new.status, new.response) is distinct from (old.status, old.response) then
    perform private.notify(private.tenant_user(new.tenant_id), 'complaint',
      case new.status when 'resolved' then 'Complaint resolved'
        when 'inProgress' then 'Complaint in progress' else 'Complaint updated' end,
      new.title || coalesce(': ' || new.response, ''), d);
  end if;
  return null;
end $$;
create trigger notify after insert or update on public.complaints
  for each row execute function private.on_complaint();

create function private.on_tenant_request() returns trigger
language plpgsql security definer set search_path = ''
as $$
declare d jsonb := jsonb_build_object('tenant_request_id', new.id);
  v_text text := format('Room %s: %s', new.room_number, new.title);
begin
  if tg_op = 'INSERT' then
    perform private.notify(private.pg_owner(new.pg_id), 'request', 'New tenant request', v_text, d);
    perform private.notify_wardens(new.pg_id, 'request', 'New tenant request', v_text, d);
  elsif (new.status, new.owner_response) is distinct from (old.status, old.owner_response) then
    perform private.notify(private.tenant_user(new.tenant_id), 'request', 'Request updated',
      new.title || coalesce(': ' || new.owner_response, ''), d);
  end if;
  return null;
end $$;
create trigger notify after insert or update on public.tenant_requests
  for each row execute function private.on_tenant_request();

create function private.on_leave_request() returns trigger
language plpgsql security definer set search_path = ''
as $$
declare d jsonb := jsonb_build_object('leave_request_id', new.id);
  v_date text := to_char(new.requested_move_out, 'DD Mon YYYY');
begin
  if tg_op = 'INSERT' then
    perform private.notify(private.pg_owner(new.pg_id), 'leave', 'New leave request',
      format('%s (room %s) wants to leave on %s.', new.tenant_name, new.room_number, v_date), d);
  elsif new.status <> old.status then
    case new.status
      when 'approved' then
        perform private.notify(private.tenant_user(new.tenant_id), 'leave', 'Leave approved',
          format('Your move-out on %s is approved.', v_date), d);
      when 'rejected' then
        perform private.notify(private.tenant_user(new.tenant_id), 'leave', 'Leave not approved',
          coalesce(new.owner_response, 'Contact your PG owner.'), d);
      when 'completed' then
        perform private.notify(private.tenant_user(new.tenant_id), 'leave', 'Stay completed',
          'Your move-out is complete.', d);
      else null;
    end case;
  end if;
  return null;
end $$;
create trigger notify after insert or update on public.leave_requests
  for each row execute function private.on_leave_request();

create function private.on_rent_payment() returns trigger
language plpgsql security definer set search_path = ''
as $$
declare d jsonb := jsonb_build_object('rent_payment_id', new.id);
  v_month text := to_char(new.month, 'FMMonth YYYY');
begin
  if new.status = old.status then return null; end if;
  if new.status = 'submitted' then
    perform private.notify(private.pg_owner(new.pg_id), 'rent', 'Rent payment sent',
      format('%s says Rs %s was paid for %s by %s (%s). Check and confirm.',
        (select name from public.tenants where id = new.tenant_id), new.amount, v_month,
        new.method, new.reference), d);
  elsif new.status = 'paid' then
    perform private.notify(private.tenant_user(new.tenant_id), 'rent', 'Rent received',
      format('Rs %s for %s is marked as paid.', new.amount, v_month), d);
  elsif old.status = 'submitted' then
    perform private.notify(private.tenant_user(new.tenant_id), 'rent', 'Rent payment not found',
      format('The owner could not find your payment for %s. Please check and send it again.',
        v_month), d);
  end if;
  return null;
end $$;
create trigger notify after update on public.rent_payments
  for each row execute function private.on_rent_payment();

create function private.on_pay_later() returns trigger
language plpgsql security definer set search_path = ''
as $$
declare d jsonb := jsonb_build_object('pay_later_id', new.id);
begin
  if tg_op = 'INSERT' then
    perform private.notify(private.pg_owner(new.pg_id), 'rent', 'Pay-later request',
      format('%s asks to pay Rs %s by %s.', new.tenant_name, new.amount,
        to_char(new.promise_date, 'DD Mon YYYY')), d);
  elsif new.status <> old.status then
    perform private.notify(private.tenant_user(new.tenant_id), 'rent',
      case new.status when 'approved' then 'Pay-later approved' else 'Pay-later not approved' end,
      case new.status when 'approved' then format('Please pay by %s.', to_char(new.promise_date, 'DD Mon YYYY'))
        else 'Please pay your rent on time or contact the owner.' end, d);
  end if;
  return null;
end $$;
create trigger notify after insert or update on public.pay_later_requests
  for each row execute function private.on_pay_later();

create function private.on_owner_application() returns trigger
language plpgsql security definer set search_path = ''
as $$
declare d jsonb := jsonb_build_object('owner_application_id', new.id);
begin
  if tg_op = 'INSERT' then
    perform private.notify_admins('approval', 'New owner application',
      format('%s applied for %s.', new.owner_name, new.business_name), d);
  elsif new.status <> old.status then
    perform private.notify(new.user_id, 'approval',
      case new.status when 'approved' then 'Owner account approved' else 'Owner application not approved' end,
      case new.status when 'approved' then 'Add your rooms now. Your PG goes live after a final check.'
        else coalesce(new.review_note, 'Please check your details and apply again.') end, d);
  end if;
  return null;
end $$;
create trigger notify after insert or update on public.owner_applications
  for each row execute function private.on_owner_application();

create function private.on_pg_listing() returns trigger
language plpgsql security definer set search_path = ''
as $$
declare d jsonb := jsonb_build_object('pg_id', new.id);
begin
  if new.listing_status = 'pending' and (tg_op = 'INSERT' or old.listing_status <> 'pending') then
    perform private.notify_admins('approval', 'PG waiting for review',
      format('%s, %s', new.name, new.area), d);
  elsif tg_op = 'UPDATE' and new.listing_status <> old.listing_status then
    perform private.notify(new.owner_id, 'approval',
      case new.listing_status when 'live' then 'Your PG is live' else 'PG not approved' end,
      case new.listing_status when 'live' then format('Tenants can now find and book %s.', new.name)
        else format('%s: %s', new.name, new.rejection_reason) end, d);
  end if;
  return null;
end $$;
create trigger notify_insert after insert on public.pgs
  for each row execute function private.on_pg_listing();
create trigger notify_update after update of listing_status, name, area, address, photo_paths,
    contact_phone, price_from, has_tneb_bill, floors, sharing, gender, amenities on public.pgs
  for each row when (old.listing_status is distinct from new.listing_status)
  execute function private.on_pg_listing();

create function private.on_warden_assignment() returns trigger
language plpgsql security definer set search_path = ''
as $$
begin
  perform private.notify(private.pg_owner(new.pg_id), 'warden', 'Warden joined',
    format('%s accepted your invitation.', new.name), jsonb_build_object('pg_id', new.pg_id));
  return null;
end $$;
create trigger notify after insert on public.warden_assignments
  for each row execute function private.on_warden_assignment();

create function private.on_eb_reading() returns trigger
language plpgsql security definer set search_path = ''
as $$
declare d jsonb := jsonb_build_object('eb_reading_id', new.id);
begin
  if tg_op = 'INSERT' then
    if new.submitted_by is distinct from private.pg_owner(new.pg_id) then
      perform private.notify(private.pg_owner(new.pg_id), 'eb', 'EB reading to approve',
        format('Room %s: %s units.', new.room_number, new.units), d);
    end if;
  elsif new.status <> old.status and new.submitted_by is distinct from private.pg_owner(new.pg_id) then
    perform private.notify(new.submitted_by, 'eb', 'EB reading ' || new.status,
      format('Room %s: %s units.', new.room_number, new.units), d);
  end if;
  return null;
end $$;
create trigger notify after insert or update on public.eb_readings
  for each row execute function private.on_eb_reading();

create function private.on_owner_charge() returns trigger
language plpgsql security definer set search_path = ''
as $$
declare d jsonb := jsonb_build_object('owner_charge_id', new.id);
  v_month text := to_char(new.month, 'FMMonth YYYY');
begin
  if tg_op = 'UPDATE' and new.status <> old.status then
    if new.status = 'submitted' then
      perform private.notify_admins('charge', 'Owner payment sent',
        format('Rs %s for %s, reference %s.', new.total, v_month, new.reference), d);
    else
      perform private.notify(new.owner_id, 'charge',
        case new.status when 'paid' then 'Payment received' else 'Payment not found' end,
        case new.status when 'paid' then format('Thank you. Charges for %s are paid.', v_month)
          else format('We could not find your payment for %s. Please check and send it again.', v_month) end, d);
    end if;
  end if;
  return null;
end $$;
create trigger notify after update on public.owner_charges
  for each row execute function private.on_owner_charge();

-- Push delivery --------------------------------------------------------------
-- Hands each new notification to the send-push function. The address and the
-- shared secret live in Vault; until both are set, notifications only appear
-- inside the app. A push problem must never undo a booking or a payment.

create function private.push_notification() returns trigger
language plpgsql security definer set search_path = ''
as $$
declare v_url text; v_secret text;
begin
  if not exists (select 1 from public.profiles where id = new.user_id and push_enabled)
     or not exists (select 1 from public.device_tokens where user_id = new.user_id) then
    return null;
  end if;
  select decrypted_secret into v_url from vault.decrypted_secrets where name = 'send_push_url';
  select decrypted_secret into v_secret from vault.decrypted_secrets where name = 'send_push_secret';
  if v_url is null or v_secret is null then return null; end if;
  perform net.http_post(
    url := v_url,
    headers := jsonb_build_object('Content-Type', 'application/json', 'x-push-secret', v_secret),
    body := jsonb_build_object('notification_id', new.id)
  );
  return null;
exception when others then
  raise warning 'push not queued: %', sqlerrm;
  return null;
end $$;
create trigger push after insert on public.notifications
  for each row execute function private.push_notification();

-- Timed jobs -----------------------------------------------------------------

create function private.daily_rollover() returns void
language plpgsql security definer set search_path = ''
as $$
declare v_tenant_id uuid; v_today date := private.today();
begin
  for v_tenant_id in
    select tenant_id from public.leave_requests
    where status = 'approved' and requested_move_out <= v_today
  loop
    perform private.finish_stay(v_tenant_id);
  end loop;

  if extract(day from v_today) = 1 then
    update public.beds b set status = 'due', rent_due_date = v_today + 4
    from public.tenants t
    where t.bed_id = b.id and t.left_at is null and b.status = 'paid' and t.check_in <= v_today
      and not exists (select 1 from public.rent_payments r
                      where r.tenant_id = t.id and r.month = v_today and r.status = 'paid');
    perform private.create_owner_charges((v_today - 1));
  end if;

  delete from public.notifications where created_at < now() - interval '90 days';
  -- Firebase treats a phone unseen for this long as gone.
  delete from public.device_tokens where updated_at < now() - interval '270 days';
end $$;

-- Same days and wording as the reminders inside the app.
create function private.send_reminders(p_today date default private.today()) returns void
language plpgsql security definer set search_path = ''
as $$
declare v_day integer := extract(day from p_today); v_month date := date_trunc('month', p_today)::date;
  v_text text;
begin
  v_text := case v_day
    when 1 then 'Your monthly rent payment is due. Please complete your payment.'
    when 3 then 'Reminder: Your monthly rent payment is still pending.'
    when 5 then 'Final reminder: Please pay your rent today.'
    when 7 then 'Your rent payment is overdue. Please complete your payment.' end;
  if v_text is not null then
    perform private.notify(t.user_id, 'rent', 'Rent for ' || to_char(v_month, 'FMMonth'), v_text,
      jsonb_build_object('month', v_month))
    from public.tenants t
    where t.left_at is null and t.user_id is not null and t.check_in <= p_today
      and not exists (select 1 from public.rent_payments r where r.tenant_id = t.id
                      and r.month = v_month and r.status in ('submitted', 'paid'))
      and not exists (select 1 from public.pay_later_requests l where l.tenant_id = t.id
                      and l.status = 'approved' and l.promise_date >= p_today);
  end if;

  v_text := case v_day
    when 5 then 'Your ColivPulse monthly charges are ready. Please complete your payment.'
    when 8 then 'Reminder: Your ColivPulse payment is still pending.'
    when 10 then 'Final reminder: Please complete your ColivPulse payment today.'
    when 12 then 'Your ColivPulse charges are overdue. Please complete your payment.' end;
  if v_text is not null then
    perform private.notify(c.owner_id, 'charge', 'ColivPulse charges', v_text,
      jsonb_build_object('owner_charge_id', c.id))
    from public.owner_charges c where c.status = 'pending' and c.month < v_month;
  end if;
end $$;

-- Cron runs in UTC; India is 5:30 ahead.
select cron.schedule('expire-bookings', '*/5 * * * *', 'select private.expire_bookings()');
select cron.schedule('daily-rollover', '35 18 * * *', 'select private.daily_rollover()'); -- 00:05 IST
select cron.schedule('send-reminders', '30 3 * * *', 'select private.send_reminders()');  -- 09:00 IST
select cron.schedule('trim-cron-log', '0 20 * * *',
  $$delete from cron.job_run_details where end_time < now() - interval '7 days'$$);

-- Files ----------------------------------------------------------------------
-- Each person writes only inside a folder named after their own user id.

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types) values
  ('pg-photos', 'pg-photos', true, 2097152, array['image/jpeg', 'image/png', 'image/webp']),
  ('avatars', 'avatars', false, 1048576, array['image/jpeg', 'image/png', 'image/webp']),
  ('owner-documents', 'owner-documents', false, 5242880,
    array['image/jpeg', 'image/png', 'image/webp', 'application/pdf']);

create policy "Read own files" on storage.objects for select to authenticated
  using (bucket_id in ('pg-photos', 'avatars', 'owner-documents')
    and ((storage.foldername(name))[1] = (select auth.uid())::text or (select private.is_admin())));
create policy "Upload own files" on storage.objects for insert to authenticated
  with check (bucket_id in ('pg-photos', 'avatars', 'owner-documents')
    and (storage.foldername(name))[1] = (select auth.uid())::text);
create policy "Replace own files" on storage.objects for update to authenticated
  using (bucket_id in ('pg-photos', 'avatars') and (storage.foldername(name))[1] = (select auth.uid())::text)
  with check (bucket_id in ('pg-photos', 'avatars') and (storage.foldername(name))[1] = (select auth.uid())::text);
create policy "Delete own files" on storage.objects for delete to authenticated
  using (bucket_id in ('pg-photos', 'avatars', 'owner-documents')
    and (storage.foldername(name))[1] = (select auth.uid())::text);
