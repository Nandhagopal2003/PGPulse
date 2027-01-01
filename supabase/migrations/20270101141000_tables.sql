-- Accounts, PGs, rooms, beds, stays, payments and daily operations.
--
-- Enum values match the Dart enum names, so the app can map them by name.
-- Money is in whole rupees. "Today" is always the date in India.

create type public.user_role as enum ('tenant', 'owner', 'warden', 'admin');
create type public.review_status as enum ('pending', 'approved', 'rejected');
create type public.listing_status as enum ('pending', 'live', 'rejected');
create type public.pg_gender as enum ('men', 'women');
create type public.bed_status as enum ('vacant', 'paid', 'due', 'notice');
create type public.booking_status as enum
  ('requested', 'approved', 'confirmed', 'expired', 'cancelled');
create type public.complaint_category as enum
  ('general', 'maintenance', 'security', 'billing', 'other');
create type public.complaint_status as enum ('open', 'inProgress', 'resolved');
create type public.request_status as enum ('pending', 'inProgress', 'resolved');
create type public.leave_status as enum
  ('pending', 'approved', 'rejected', 'cancelled', 'completed');
create type public.payment_status as enum ('pending', 'submitted', 'paid');
create type public.invitation_status as enum ('pending', 'accepted', 'cancelled');

create function private.today() returns date
language sql stable set search_path = ''
as $$ select (now() at time zone 'Asia/Kolkata')::date $$;

-- People ---------------------------------------------------------------------

create table public.profiles (
  id uuid primary key references auth.users (id) on delete cascade,
  role public.user_role not null default 'tenant',
  full_name text not null default '' check (char_length(full_name) <= 100),
  phone text check (phone ~ '^[6-9][0-9]{9}$'),
  email text,
  avatar_path text,
  push_enabled boolean not null default true,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table public.tenant_profiles (
  user_id uuid primary key default auth.uid()
    references public.profiles (id) on delete cascade,
  gender text,
  preferred_city text not null default '',
  preferred_area text,
  workplace_location text,
  move_in_date date,
  accommodation text not null default '',
  occupation text not null default '',
  monthly_budget integer check (monthly_budget >= 0),
  room_sharing text not null default '',
  food_preference text not null default '',
  facilities text[] not null default '{}',
  permanent_address text,
  emergency_contact_name text,
  emergency_contact_phone text,
  id_type text,
  id_status text not null default 'Not checked',
  updated_at timestamptz not null default now()
);

create table public.owner_applications (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null default auth.uid()
    references public.profiles (id) on delete cascade,
  owner_name text not null check (char_length(owner_name) between 2 and 100),
  mobile text not null check (mobile ~ '^[6-9][0-9]{9}$'),
  email text not null,
  whatsapp text,
  home_address text,
  emergency_contact_name text,
  emergency_contact_phone text,
  business_name text not null check (char_length(business_name) between 2 and 120),
  address text not null check (char_length(address) between 5 and 500),
  area text,
  city text,
  pincode text,
  nearby_landmark text,
  building_count integer not null default 1 check (building_count between 1 and 100),
  pg_type text,
  floors integer check (floors between 1 and 50),
  year_started integer,
  manager_name text,
  manager_phone text,
  total_rooms integer,
  total_beds integer,
  vacant_beds integer,
  sharing_rents jsonb not null default '{}'::jsonb
    check (jsonb_typeof(sharing_rents) = 'object'),
  ac_type text,
  advance_amount integer,
  notice_period_days integer,
  electricity text,
  facilities text[] not null default '{}',
  house_rules text,
  gate_closing_time text,
  licence_status text,
  owner_id_type text,
  verification_details text not null default '',
  agreed_to_contact boolean not null default false,
  owner_photo_path text,
  photo_paths text[] not null default '{}',
  document_paths text[] not null default '{}',
  status public.review_status not null default 'pending',
  submitted_at timestamptz not null default now(),
  reviewed_at timestamptz,
  review_note text
);

-- A rejected owner may apply again; otherwise one application per person.
create unique index owner_applications_one_open_idx
  on public.owner_applications (user_id) where status <> 'rejected';
create index owner_applications_status_idx
  on public.owner_applications (status, submitted_at);

-- Property -------------------------------------------------------------------

create table public.pgs (
  id uuid primary key default gen_random_uuid(),
  owner_id uuid not null default auth.uid()
    references public.profiles (id) on delete restrict,
  name text not null check (char_length(name) between 2 and 120),
  area text not null check (char_length(area) between 2 and 120),
  address text not null check (char_length(address) between 5 and 500),
  contact_name text not null default '',
  contact_phone text,
  latitude double precision check (latitude between -90 and 90),
  longitude double precision check (longitude between -180 and 180),
  floors integer not null default 1 check (floors between 1 and 50),
  price_from integer not null check (price_from between 0 and 1000000),
  deposit integer not null default 0 check (deposit between 0 and 1000000),
  sharing smallint[] not null default '{}'
    check (sharing <@ array[1, 2, 3, 4]::smallint[]),
  ac boolean not null default false,
  food boolean not null default false,
  gender public.pg_gender not null,
  amenities text[] not null default '{}',
  photo_paths text[] not null default '{}',
  has_tneb_bill boolean not null default false,
  owner_id_verified boolean not null default false,
  listing_status public.listing_status not null default 'pending',
  rejection_reason text,
  rating numeric(2, 1) not null default 0,
  review_count integer not null default 0,
  total_beds integer not null default 0,
  beds_available integer not null default 0,
  archived_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create unique index pgs_owner_name_area_idx
  on public.pgs (owner_id, lower(name), lower(area)) where archived_at is null;
create index pgs_live_idx on public.pgs (area) where listing_status = 'live' and archived_at is null;
create index pgs_status_idx on public.pgs (listing_status);

create table public.rooms (
  id uuid primary key default gen_random_uuid(),
  pg_id uuid not null references public.pgs (id) on delete cascade,
  floor integer not null check (floor >= 1),
  number text not null check (number ~ '^[0-9]{3}$'),
  sharing smallint not null check (sharing between 1 and 4),
  ac boolean not null default false,
  monthly_rent integer check (monthly_rent between 1 and 1000000),
  created_at timestamptz not null default now(),
  unique (pg_id, number)
);

create table public.beds (
  id uuid primary key default gen_random_uuid(),
  room_id uuid not null references public.rooms (id) on delete cascade,
  pg_id uuid not null references public.pgs (id) on delete cascade,
  code text not null check (code in ('A', 'B', 'C', 'D')),
  status public.bed_status not null default 'vacant',
  rent_due_date date,
  unique (room_id, code)
);
create index beds_pg_idx on public.beds (pg_id, status);

-- Bookings and stays ---------------------------------------------------------

create table public.bookings (
  id text primary key
    default ('PGP-' || upper(replace(gen_random_uuid()::text, '-', ''))),
  pg_id uuid not null references public.pgs (id) on delete restrict,
  bed_id uuid references public.beds (id) on delete set null,
  user_id uuid not null references public.profiles (id) on delete restrict,
  pg_name text not null,
  room_number text not null,
  bed_code text not null,
  guest_name text not null check (char_length(guest_name) between 2 and 100),
  phone text not null check (phone ~ '^[6-9][0-9]{9}$'),
  sharing smallint not null,
  ac boolean not null,
  status public.booking_status not null default 'requested',
  move_in date not null,
  check_out date,
  rent integer not null,
  deposit integer not null default 0,
  platform_fee integer not null default 0,
  booking_amount integer not null,
  payment_method text,
  payment_reference text,
  payment_submitted_at timestamptz,
  created_at timestamptz not null default now(),
  approved_at timestamptz,
  confirmed_at timestamptz,
  rejection_reason text,
  actual_move_out_at timestamptz
);

-- The database itself refuses to give one bed to two people.
create unique index bookings_one_holder_per_bed_idx on public.bookings (bed_id)
  where status = 'approved' or (status = 'confirmed' and actual_move_out_at is null);
create unique index bookings_one_request_per_user_bed_idx
  on public.bookings (bed_id, user_id) where status = 'requested';
create index bookings_pg_idx on public.bookings (pg_id, created_at desc);
create index bookings_user_idx on public.bookings (user_id, created_at desc);
create index bookings_expiry_idx on public.bookings (approved_at) where status = 'approved';

-- People living in a PG. user_id is empty for walk-ins without the app.
create table public.tenants (
  id uuid primary key default gen_random_uuid(),
  pg_id uuid not null references public.pgs (id) on delete restrict,
  bed_id uuid references public.beds (id) on delete set null,
  user_id uuid references public.profiles (id) on delete set null,
  booking_id text unique references public.bookings (id) on delete set null,
  name text not null check (char_length(name) between 2 and 100),
  phone text not null check (phone ~ '^[6-9][0-9]{9}$'),
  email text,
  room_number text not null,
  bed_code text not null,
  rent integer not null check (rent between 0 and 1000000),
  eb_share integer not null default 0 check (eb_share between 0 and 1000000),
  check_in date not null,
  check_out date,
  emergency_name text not null default '',
  emergency_phone text not null default '',
  aadhaar_uploaded boolean not null default false,
  left_at timestamptz,
  created_at timestamptz not null default now()
);
create unique index tenants_one_per_bed_idx on public.tenants (bed_id) where left_at is null;
create unique index tenants_one_stay_per_user_idx on public.tenants (user_id) where left_at is null;
create index tenants_pg_idx on public.tenants (pg_id) where left_at is null;
create index tenants_user_idx on public.tenants (user_id);

create table public.rent_payments (
  id uuid primary key default gen_random_uuid(),
  tenant_id uuid not null references public.tenants (id) on delete cascade,
  pg_id uuid not null references public.pgs (id) on delete restrict,
  month date not null check (extract(day from month) = 1),
  amount integer not null check (amount >= 0),
  status public.payment_status not null default 'pending',
  method text,
  reference text,
  submitted_at timestamptz,
  confirmed_at timestamptz,
  confirmed_by uuid references public.profiles (id) on delete set null,
  unique (tenant_id, month)
);
create index rent_payments_pg_month_idx on public.rent_payments (pg_id, month);

create table public.pay_later_requests (
  id uuid primary key default gen_random_uuid(),
  tenant_id uuid not null references public.tenants (id) on delete cascade,
  pg_id uuid not null references public.pgs (id) on delete restrict,
  tenant_name text not null,
  amount integer not null check (amount > 0),
  reason text not null check (char_length(reason) between 3 and 500),
  promise_date date not null,
  status public.review_status not null default 'pending',
  created_at timestamptz not null default now(),
  reviewed_at timestamptz
);
create unique index pay_later_one_open_idx
  on public.pay_later_requests (tenant_id) where status = 'pending';
create index pay_later_pg_idx on public.pay_later_requests (pg_id, created_at desc);

create table public.leave_requests (
  id uuid primary key default gen_random_uuid(),
  tenant_id uuid not null references public.tenants (id) on delete cascade,
  pg_id uuid not null references public.pgs (id) on delete restrict,
  booking_id text references public.bookings (id) on delete set null,
  tenant_name text not null,
  tenant_phone text not null,
  room_number text not null,
  requested_move_out date not null,
  reason text not null check (char_length(reason) between 2 and 200),
  remarks text not null default '' check (char_length(remarks) <= 500),
  status public.leave_status not null default 'pending',
  owner_response text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create unique index leave_requests_one_open_idx
  on public.leave_requests (tenant_id) where status in ('pending', 'approved');
create index leave_requests_pg_idx on public.leave_requests (pg_id, created_at desc);

-- Wardens --------------------------------------------------------------------

create table public.warden_invitations (
  id uuid primary key default gen_random_uuid(),
  -- Only a hash is stored; the link itself is shown to the owner once.
  token_hash text not null unique,
  pg_id uuid not null references public.pgs (id) on delete cascade,
  name text not null check (char_length(name) between 2 and 100),
  phone text not null check (phone ~ '^[6-9][0-9]{9}$'),
  email text not null check (email ~ '^[^@\s]+@[^@\s]+\.[^@\s]+$' and email = lower(email)),
  status public.invitation_status not null default 'pending',
  created_at timestamptz not null default now(),
  expires_at timestamptz not null default now() + interval '7 days',
  accepted_by uuid references public.profiles (id) on delete set null
);
create unique index warden_invitations_one_open_idx
  on public.warden_invitations (pg_id, email) where status = 'pending';
create index warden_invitations_email_idx
  on public.warden_invitations (email) where status = 'pending';

create table public.warden_assignments (
  id uuid primary key default gen_random_uuid(),
  pg_id uuid not null references public.pgs (id) on delete cascade,
  user_id uuid not null references public.profiles (id) on delete cascade,
  name text not null,
  phone text not null,
  active boolean not null default true,
  created_at timestamptz not null default now(),
  unique (pg_id, user_id)
);
create index warden_assignments_user_idx on public.warden_assignments (user_id) where active;

-- Complaints and requests ----------------------------------------------------

create table public.complaints (
  id uuid primary key default gen_random_uuid(),
  tenant_id uuid not null references public.tenants (id) on delete cascade,
  pg_id uuid not null references public.pgs (id) on delete restrict,
  tenant_name text not null,
  room_number text not null,
  assigned_warden_id uuid references public.profiles (id) on delete set null,
  category public.complaint_category not null default 'general',
  title text not null check (char_length(title) between 3 and 120),
  detail text not null default '' check (char_length(detail) <= 1000),
  status public.complaint_status not null default 'open',
  response text check (char_length(response) <= 1000),
  created_at timestamptz not null default now(),
  responded_at timestamptz,
  resolved_at timestamptz
);
create index complaints_pg_idx on public.complaints (pg_id, created_at desc);
create index complaints_tenant_idx on public.complaints (tenant_id, created_at desc);

create table public.tenant_requests (
  id uuid primary key default gen_random_uuid(),
  tenant_id uuid not null references public.tenants (id) on delete cascade,
  pg_id uuid not null references public.pgs (id) on delete restrict,
  tenant_name text not null,
  tenant_phone text not null,
  room_number text not null,
  title text not null check (char_length(title) between 3 and 120),
  detail text not null default '' check (char_length(detail) <= 1000),
  status public.request_status not null default 'pending',
  owner_response text check (char_length(owner_response) <= 1000),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index tenant_requests_pg_idx on public.tenant_requests (pg_id, created_at desc);
create index tenant_requests_tenant_idx on public.tenant_requests (tenant_id, created_at desc);

-- Daily operations by wardens and owners -------------------------------------

create table public.gate_events (
  id uuid primary key default gen_random_uuid(),
  pg_id uuid not null references public.pgs (id) on delete cascade,
  person_name text not null check (char_length(person_name) between 2 and 100),
  room_number text not null,
  arriving boolean not null,
  at timestamptz not null default now(),
  recorded_by uuid default auth.uid() references public.profiles (id) on delete set null
);
create index gate_events_pg_idx on public.gate_events (pg_id, at desc);

create table public.visitor_visits (
  id uuid primary key default gen_random_uuid(),
  pg_id uuid not null references public.pgs (id) on delete cascade,
  name text not null check (char_length(name) between 2 and 100),
  room_number text not null,
  time_in timestamptz not null default now(),
  time_out timestamptz,
  recorded_by uuid default auth.uid() references public.profiles (id) on delete set null
);
create index visitor_visits_pg_idx on public.visitor_visits (pg_id, time_in desc);

create table public.eb_readings (
  id uuid primary key default gen_random_uuid(),
  pg_id uuid not null references public.pgs (id) on delete cascade,
  room_number text not null,
  units integer not null check (units >= 0),
  saved_at timestamptz not null default now(),
  submitted_by uuid default auth.uid() references public.profiles (id) on delete set null,
  status public.review_status not null default 'pending',
  reviewed_at timestamptz
);
create index eb_readings_pg_idx on public.eb_readings (pg_id, saved_at desc);

create table public.room_tasks (
  room_id uuid primary key references public.rooms (id) on delete cascade,
  pg_id uuid not null references public.pgs (id) on delete cascade,
  cleaned boolean not null default false,
  needs_repair boolean not null default false,
  updated_at timestamptz not null default now()
);
create index room_tasks_pg_idx on public.room_tasks (pg_id);

create table public.saved_pgs (
  user_id uuid not null default auth.uid() references public.profiles (id) on delete cascade,
  pg_id uuid not null references public.pgs (id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (user_id, pg_id)
);

-- What each owner owes the platform for a month.
create table public.owner_charges (
  id uuid primary key default gen_random_uuid(),
  owner_id uuid not null references public.profiles (id) on delete restrict,
  month date not null check (extract(day from month) = 1),
  booking_count integer not null,
  booking_value integer not null,
  subscription integer not null,
  commission integer not null,
  total integer generated always as (subscription + commission) stored,
  status public.payment_status not null default 'pending',
  method text,
  reference text,
  submitted_at timestamptz,
  confirmed_at timestamptz,
  unique (owner_id, month)
);
create index owner_charges_status_idx on public.owner_charges (status, month);

-- Who can see what -----------------------------------------------------------

create function private.is_admin() returns boolean
language sql stable security definer set search_path = ''
as $$
  select exists (
    select 1 from public.profiles where id = auth.uid() and role = 'admin'
  )
$$;

create function private.owned_pg_ids() returns setof uuid
language sql stable security definer set search_path = ''
as $$ select id from public.pgs where owner_id = auth.uid() $$;

-- PGs the signed-in person runs, as owner or as an active warden.
create function private.staff_pg_ids() returns setof uuid
language sql stable security definer set search_path = ''
as $$
  select id from public.pgs where owner_id = auth.uid()
  union
  select pg_id from public.warden_assignments where user_id = auth.uid() and active
$$;

create function private.my_tenant_ids() returns setof uuid
language sql stable security definer set search_path = ''
as $$ select id from public.tenants where user_id = auth.uid() $$;

create function private.is_owner() returns boolean
language sql stable security definer set search_path = ''
as $$
  select exists (
    select 1 from public.profiles where id = auth.uid() and role = 'owner'
  )
$$;

grant execute on function private.is_admin(), private.owned_pg_ids(),
  private.staff_pg_ids(), private.my_tenant_ids(), private.is_owner()
  to authenticated;

do $$
declare t text;
begin
  foreach t in array array[
    'profiles', 'tenant_profiles', 'owner_applications', 'pgs', 'rooms', 'beds',
    'bookings', 'tenants', 'rent_payments', 'pay_later_requests', 'leave_requests',
    'warden_invitations', 'warden_assignments', 'complaints', 'tenant_requests',
    'gate_events', 'visitor_visits', 'eb_readings', 'room_tasks', 'saved_pgs',
    'owner_charges'
  ] loop
    execute format('alter table public.%I enable row level security', t);
    execute format('revoke all on public.%I from anon, authenticated', t);
    execute format('grant select on public.%I to authenticated', t);
    execute format('grant all on public.%I to service_role', t);
  end loop;
end $$;

-- The invitation token hash is never readable.
revoke select on public.warden_invitations from authenticated;
grant select (id, pg_id, name, phone, email, status, created_at, expires_at, accepted_by)
  on public.warden_invitations to authenticated;

create policy "Read own profile" on public.profiles for select to authenticated
  using (id = (select auth.uid()) or (select private.is_admin()));
create policy "Edit own profile" on public.profiles for update to authenticated
  using (id = (select auth.uid())) with check (id = (select auth.uid()));
-- role and email are deliberately not editable.
grant update (full_name, phone, avatar_path, push_enabled) on public.profiles to authenticated;

create policy "Read own tenant profile" on public.tenant_profiles for select to authenticated
  using (user_id = (select auth.uid()) or (select private.is_admin()));
create policy "Create own tenant profile" on public.tenant_profiles for insert to authenticated
  with check (user_id = (select auth.uid()));
create policy "Edit own tenant profile" on public.tenant_profiles for update to authenticated
  using (user_id = (select auth.uid())) with check (user_id = (select auth.uid()));
grant insert (user_id, gender, preferred_city, preferred_area, workplace_location,
    move_in_date, accommodation, occupation, monthly_budget, room_sharing,
    food_preference, facilities, permanent_address, emergency_contact_name,
    emergency_contact_phone, id_type),
  update (user_id, gender, preferred_city, preferred_area, workplace_location,
    move_in_date, accommodation, occupation, monthly_budget, room_sharing,
    food_preference, facilities, permanent_address, emergency_contact_name,
    emergency_contact_phone, id_type)
  on public.tenant_profiles to authenticated;

create policy "Read own application" on public.owner_applications for select to authenticated
  using (user_id = (select auth.uid()) or (select private.is_admin()));
create policy "Apply as owner" on public.owner_applications for insert to authenticated
  with check (user_id = (select auth.uid()));
grant insert (owner_name, mobile, email, whatsapp, home_address, emergency_contact_name,
    emergency_contact_phone, business_name, address, area, city, pincode, nearby_landmark,
    building_count, pg_type, floors, year_started, manager_name, manager_phone, total_rooms,
    total_beds, vacant_beds, sharing_rents, ac_type, advance_amount, notice_period_days,
    electricity, facilities, house_rules, gate_closing_time, licence_status, owner_id_type,
    verification_details, agreed_to_contact, owner_photo_path, photo_paths, document_paths)
  on public.owner_applications to authenticated;

create policy "Read PGs" on public.pgs for select to authenticated
  using (
    (listing_status = 'live' and archived_at is null)
    or owner_id = (select auth.uid())
    or id in (select private.staff_pg_ids())
    or id in (select pg_id from public.tenants where user_id = (select auth.uid()))
    or (select private.is_admin())
  );
create policy "Owners add PGs" on public.pgs for insert to authenticated
  with check (owner_id = (select auth.uid()) and (select private.is_owner()));
create policy "Owners edit their PGs" on public.pgs for update to authenticated
  using (owner_id = (select auth.uid()) and archived_at is null)
  with check (owner_id = (select auth.uid()));
grant insert (name, area, address, contact_name, contact_phone, latitude, longitude, floors,
    price_from, deposit, sharing, ac, food, gender, amenities, photo_paths, has_tneb_bill),
  update (name, area, address, contact_name, contact_phone, latitude, longitude, floors,
    price_from, deposit, sharing, ac, food, gender, amenities, photo_paths, has_tneb_bill)
  on public.pgs to authenticated;

create policy "Staff read rooms" on public.rooms for select to authenticated
  using (pg_id in (select private.staff_pg_ids()) or (select private.is_admin()));
create policy "Owners add rooms" on public.rooms for insert to authenticated
  with check (pg_id in (select private.owned_pg_ids()));
create policy "Owners edit rooms" on public.rooms for update to authenticated
  using (pg_id in (select private.owned_pg_ids()))
  with check (pg_id in (select private.owned_pg_ids()));
create policy "Owners delete rooms" on public.rooms for delete to authenticated
  using (pg_id in (select private.owned_pg_ids()));
grant insert (pg_id, floor, number, sharing, ac, monthly_rent),
  update (floor, sharing, ac, monthly_rent), delete on public.rooms to authenticated;

create policy "Staff read beds" on public.beds for select to authenticated
  using (pg_id in (select private.staff_pg_ids()) or (select private.is_admin()));

create policy "Read bookings" on public.bookings for select to authenticated
  using (
    user_id = (select auth.uid())
    or pg_id in (select private.staff_pg_ids())
    or (select private.is_admin())
  );

create policy "Read tenants" on public.tenants for select to authenticated
  using (
    user_id = (select auth.uid())
    or pg_id in (select private.staff_pg_ids())
    or (select private.is_admin())
  );
create policy "Owners edit tenants" on public.tenants for update to authenticated
  using (pg_id in (select private.owned_pg_ids()))
  with check (pg_id in (select private.owned_pg_ids()));
grant update (name, phone, email, rent, eb_share, emergency_name, emergency_phone,
  aadhaar_uploaded) on public.tenants to authenticated;

-- Payment records are visible to the tenant, the owner and admins, not to wardens.
create policy "Read rent payments" on public.rent_payments for select to authenticated
  using (
    tenant_id in (select private.my_tenant_ids())
    or pg_id in (select private.owned_pg_ids())
    or (select private.is_admin())
  );
create policy "Read pay later" on public.pay_later_requests for select to authenticated
  using (
    tenant_id in (select private.my_tenant_ids())
    or pg_id in (select private.owned_pg_ids())
    or (select private.is_admin())
  );
create policy "Read owner charges" on public.owner_charges for select to authenticated
  using (owner_id = (select auth.uid()) or (select private.is_admin()));

create policy "Read leave requests" on public.leave_requests for select to authenticated
  using (
    tenant_id in (select private.my_tenant_ids())
    or pg_id in (select private.staff_pg_ids())
    or (select private.is_admin())
  );
create policy "Read complaints" on public.complaints for select to authenticated
  using (
    tenant_id in (select private.my_tenant_ids())
    or pg_id in (select private.staff_pg_ids())
    or (select private.is_admin())
  );
create policy "Read tenant requests" on public.tenant_requests for select to authenticated
  using (
    tenant_id in (select private.my_tenant_ids())
    or pg_id in (select private.staff_pg_ids())
    or (select private.is_admin())
  );

create policy "Owners read invitations" on public.warden_invitations for select to authenticated
  using (pg_id in (select private.owned_pg_ids()) or (select private.is_admin()));
create policy "Read warden assignments" on public.warden_assignments for select to authenticated
  using (
    user_id = (select auth.uid())
    or pg_id in (select private.owned_pg_ids())
    or (select private.is_admin())
  );

create policy "Staff read gate log" on public.gate_events for select to authenticated
  using (pg_id in (select private.staff_pg_ids()));
create policy "Staff add gate log" on public.gate_events for insert to authenticated
  with check (pg_id in (select private.staff_pg_ids()));
grant insert (pg_id, person_name, room_number, arriving) on public.gate_events to authenticated;

create policy "Staff read visitors" on public.visitor_visits for select to authenticated
  using (pg_id in (select private.staff_pg_ids()));
create policy "Staff add visitors" on public.visitor_visits for insert to authenticated
  with check (pg_id in (select private.staff_pg_ids()));
create policy "Staff check visitors out" on public.visitor_visits for update to authenticated
  using (pg_id in (select private.staff_pg_ids()))
  with check (pg_id in (select private.staff_pg_ids()));
grant insert (pg_id, name, room_number), update (time_out)
  on public.visitor_visits to authenticated;

create policy "Staff read EB" on public.eb_readings for select to authenticated
  using (pg_id in (select private.staff_pg_ids()));
create policy "Staff add EB" on public.eb_readings for insert to authenticated
  with check (pg_id in (select private.staff_pg_ids()));
grant insert (pg_id, room_number, units) on public.eb_readings to authenticated;

create policy "Staff read room tasks" on public.room_tasks for select to authenticated
  using (pg_id in (select private.staff_pg_ids()));

create policy "Own saved PGs" on public.saved_pgs for all to authenticated
  using (user_id = (select auth.uid())) with check (user_id = (select auth.uid()));
grant insert (pg_id), delete on public.saved_pgs to authenticated;
