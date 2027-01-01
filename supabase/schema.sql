-- =====================================================================
-- SmartPark – Supabase / PostgreSQL schema
-- Run this whole file once in: Supabase Dashboard > SQL Editor.
-- Then run seed.sql for demo parking locations.
-- =====================================================================

create extension if not exists btree_gist;

-- ---------------------------------------------------------------------
-- TABLES
-- ---------------------------------------------------------------------
create table if not exists parking_locations (
  id uuid primary key default gen_random_uuid(),
  name text not null,
  address text not null,
  lat double precision not null,
  lng double precision not null,
  images text[] not null default '{}',
  open_time time not null default '00:00',
  close_time time not null default '23:59',
  supports_two_wheeler boolean not null default true,
  supports_four_wheeler boolean not null default true,
  facilities text[] not null default '{}',
  allow_cash boolean not null default true,
  upi_id text,
  upi_name text,
  is_active boolean not null default true,
  created_at timestamptz not null default now()
);
alter table parking_locations add column if not exists upi_id text;
alter table parking_locations add column if not exists upi_name text;

create table if not exists users (
  id uuid primary key references auth.users(id) on delete cascade,
  full_name text not null,
  mobile text not null unique,
  email text,
  avatar_url text,
  created_at timestamptz not null default now()
);

create table if not exists admins (
  id uuid primary key references auth.users(id) on delete cascade,
  full_name text not null,
  email text not null,
  role text not null check (role in ('super_admin','manager','staff')),
  location_id uuid references parking_locations(id) on delete set null,
  created_at timestamptz not null default now()
);

create table if not exists parking_slots (
  id uuid primary key default gen_random_uuid(),
  location_id uuid not null references parking_locations(id) on delete cascade,
  code text not null,
  vehicle_type text not null check (vehicle_type in ('two_wheeler','four_wheeler')),
  is_disabled boolean not null default false,
  created_at timestamptz not null default now(),
  unique (location_id, code)
);

create table if not exists vehicles (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references users(id) on delete cascade,
  reg_number text not null,
  vehicle_type text not null check (vehicle_type in ('two_wheeler','four_wheeler')),
  model text,
  color text,
  created_at timestamptz not null default now(),
  unique (user_id, reg_number)
);

create table if not exists pricing_rules (
  id uuid primary key default gen_random_uuid(),
  location_id uuid not null unique references parking_locations(id) on delete cascade,
  two_hourly numeric(10,2) not null default 20,
  two_daily numeric(10,2) not null default 120,
  two_extra_hour numeric(10,2) not null default 30,
  four_hourly numeric(10,2) not null default 40,
  four_daily numeric(10,2) not null default 240,
  four_extra_hour numeric(10,2) not null default 60,
  min_hours int not null default 1,
  max_hours int not null default 72,
  grace_minutes int not null default 15,
  cancellation_fee numeric(10,2) not null default 10,
  tax_percent numeric(5,2) not null default 5,
  peak_enabled boolean not null default false,
  peak_start int not null default 9,
  peak_end int not null default 20,
  peak_multiplier numeric(4,2) not null default 1.25,
  updated_at timestamptz not null default now()
);

create table if not exists bookings (
  id uuid primary key default gen_random_uuid(),
  booking_code text not null unique,
  qr_token text not null unique,
  user_id uuid references users(id) on delete set null,
  vehicle_id uuid references vehicles(id) on delete set null,
  location_id uuid not null references parking_locations(id),
  slot_id uuid not null references parking_slots(id),
  customer_name text not null,
  customer_mobile text not null,
  customer_email text,
  vehicle_number text not null,
  vehicle_type text not null check (vehicle_type in ('two_wheeler','four_wheeler')),
  vehicle_model text,
  vehicle_color text,
  booking_type text not null default 'online' check (booking_type in ('online','offline')),
  start_time timestamptz not null,
  end_time timestamptz not null,
  base_amount numeric(10,2) not null,
  tax_amount numeric(10,2) not null,
  total_amount numeric(10,2) not null,
  final_amount numeric(10,2) not null,
  extra_charge numeric(10,2) not null default 0,
  cancel_fee numeric(10,2),
  payment_method text not null default 'upi',
  payment_status text not null default 'pending' check (payment_status in ('pending','paid','refunded','failed')),
  status text not null default 'confirmed' check (status in ('confirmed','checked_in','completed','cancelled','expired')),
  created_by uuid,
  created_at timestamptz not null default now(),
  checked_in_at timestamptz,
  checked_out_at timestamptz,
  cancelled_at timestamptz,
  actual_minutes int,
  check (end_time > start_time),
  -- THE double-booking guard: two active bookings can never overlap on one slot.
  constraint no_overlapping_bookings exclude using gist
    (slot_id with =, (tstzrange(start_time, end_time)) with &&)
    where (status in ('confirmed','checked_in'))
);
create index if not exists idx_bookings_user on bookings(user_id, start_time desc);
create index if not exists idx_bookings_location on bookings(location_id, created_at desc);
create index if not exists idx_bookings_status on bookings(status);

create table if not exists payments (
  id uuid primary key default gen_random_uuid(),
  booking_id uuid not null references bookings(id) on delete cascade,
  method text not null,
  amount numeric(10,2) not null,
  status text not null check (status in ('success','pending','failed','refunded')),
  provider_ref text,
  created_at timestamptz not null default now()
);

create table if not exists check_in_records (
  id uuid primary key default gen_random_uuid(),
  booking_id uuid not null unique references bookings(id) on delete cascade,
  slot_id uuid not null references parking_slots(id),
  staff_id uuid,
  checked_in_at timestamptz not null default now()
);

create table if not exists check_out_records (
  id uuid primary key default gen_random_uuid(),
  booking_id uuid not null unique references bookings(id) on delete cascade,
  staff_id uuid,
  checked_out_at timestamptz not null default now(),
  booked_minutes int not null,
  actual_minutes int not null,
  extra_minutes int not null default 0,
  extra_charge numeric(10,2) not null default 0,
  final_amount numeric(10,2) not null
);

create table if not exists notifications (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references users(id) on delete cascade,
  booking_id uuid references bookings(id) on delete cascade,
  title text not null,
  body text not null,
  type text not null default 'info',
  is_read boolean not null default false,
  created_at timestamptz not null default now()
);
create index if not exists idx_notifications_user on notifications(user_id, created_at desc);

create table if not exists parking_history (
  id uuid primary key default gen_random_uuid(),
  booking_id uuid references bookings(id) on delete set null,
  location_id uuid,
  action text not null,
  actor_id uuid,
  details jsonb,
  created_at timestamptz not null default now()
);

-- Lightweight, publicly readable "something changed here" table used for realtime
-- (users cannot read other people's bookings, but they can watch this table).
create table if not exists location_activity (
  location_id uuid primary key,
  updated_at timestamptz not null default now()
);

-- ---------------------------------------------------------------------
-- HELPER FUNCTIONS (roles)
-- ---------------------------------------------------------------------
create or replace function is_admin() returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from admins where id = auth.uid());
$$;

create or replace function admin_role() returns text
language sql stable security definer set search_path = public as $$
  select role from admins where id = auth.uid();
$$;

-- super_admin: every location. manager / staff: only their assigned location.
create or replace function admin_can_access(p_location uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select exists (
    select 1 from admins a
    where a.id = auth.uid()
      and (a.role = 'super_admin' or a.location_id = p_location)
  );
$$;

-- ---------------------------------------------------------------------
-- TRIGGERS
-- ---------------------------------------------------------------------
create or replace function touch_location_activity() returns trigger
language plpgsql security definer set search_path = public as $$
declare v_loc uuid;
begin
  if tg_op = 'DELETE' then v_loc := old.location_id; else v_loc := new.location_id; end if;
  insert into location_activity(location_id, updated_at) values (v_loc, now())
  on conflict (location_id) do update set updated_at = now();
  return null;
end $$;

drop trigger if exists trg_bookings_activity on bookings;
create trigger trg_bookings_activity after insert or update or delete on bookings
  for each row execute function touch_location_activity();
drop trigger if exists trg_slots_activity on parking_slots;
create trigger trg_slots_activity after insert or update or delete on parking_slots
  for each row execute function touch_location_activity();

create or replace function create_default_pricing() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  insert into pricing_rules(location_id) values (new.id) on conflict do nothing;
  return new;
end $$;
drop trigger if exists trg_location_pricing on parking_locations;
create trigger trg_location_pricing after insert on parking_locations
  for each row execute function create_default_pricing();

create or replace function handle_new_user() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if new.raw_user_meta_data ? 'mobile' then
    insert into public.users(id, full_name, mobile, email)
    values (
      new.id,
      coalesce(new.raw_user_meta_data->>'full_name', 'Guest'),
      new.raw_user_meta_data->>'mobile',
      nullif(new.raw_user_meta_data->>'contact_email', '')
    );
  end if;
  return new;
end $$;
drop trigger if exists on_auth_user_created on auth.users;
create trigger on_auth_user_created after insert on auth.users
  for each row execute function handle_new_user();

-- ---------------------------------------------------------------------
-- READ FUNCTIONS
-- ---------------------------------------------------------------------
-- State of every slot of a location for a time window.
-- available | reserved | occupied | maintenance
create or replace function slot_states(p_location uuid, p_start timestamptz, p_end timestamptz)
returns table (
  slot_id uuid, code text, vehicle_type text, is_disabled boolean, state text,
  booking_id uuid, booking_code text, vehicle_number text, checked_in_at timestamptz
)
language sql stable security definer set search_path = public as $$
  select
    s.id, s.code, s.vehicle_type, s.is_disabled,
    case when s.is_disabled then 'maintenance'
         when ob.id is not null then 'occupied'
         when rb.id is not null then 'reserved'
         else 'available' end,
    case when is_admin() then coalesce(ob.id, rb.id) end,
    case when is_admin() then coalesce(ob.booking_code, rb.booking_code) end,
    case when is_admin() then coalesce(ob.vehicle_number, rb.vehicle_number) end,
    case when is_admin() then ob.checked_in_at end
  from parking_slots s
  left join lateral (
    select b.id, b.booking_code, b.vehicle_number, b.checked_in_at from bookings b
    where b.slot_id = s.id and b.status = 'checked_in'
      and tstzrange(b.start_time, greatest(b.end_time, now())) && tstzrange(p_start, p_end)
    limit 1) ob on true
  left join lateral (
    select b.id, b.booking_code, b.vehicle_number from bookings b
    where b.slot_id = s.id and b.status = 'confirmed'
      and tstzrange(b.start_time, b.end_time) && tstzrange(p_start, p_end)
    limit 1) rb on true
  where s.location_id = p_location
  order by s.code;
$$;

create or replace function get_nearby_locations(
  p_lat double precision, p_lng double precision, p_radius_km double precision default 10)
returns table (
  id uuid, name text, address text, lat double precision, lng double precision,
  images text[], open_time time, close_time time,
  supports_two_wheeler boolean, supports_four_wheeler boolean,
  facilities text[], allow_cash boolean, is_active boolean, upi_id text, upi_name text,
  distance_km double precision,
  total_slots int, available_slots int, reserved_slots int, occupied_slots int, maintenance_slots int,
  two_hourly numeric, four_hourly numeric
)
language sql stable security definer set search_path = public as $$
  select l.id, l.name, l.address, l.lat, l.lng, l.images, l.open_time, l.close_time,
         l.supports_two_wheeler, l.supports_four_wheeler, l.facilities, l.allow_cash, l.is_active, l.upi_id, l.upi_name,
         d.km, st.total, st.available, st.reserved, st.occupied, st.maintenance,
         pr.two_hourly, pr.four_hourly
  from parking_locations l
  cross join lateral (
    select 6371 * 2 * asin(sqrt(
      power(sin(radians(l.lat - p_lat) / 2), 2) +
      cos(radians(p_lat)) * cos(radians(l.lat)) * power(sin(radians(l.lng - p_lng) / 2), 2)
    ))
  ) as d(km)
  cross join lateral (
    select count(*)::int as total,
           (count(*) filter (where s.state = 'available'))::int as available,
           (count(*) filter (where s.state = 'reserved'))::int as reserved,
           (count(*) filter (where s.state = 'occupied'))::int as occupied,
           (count(*) filter (where s.state = 'maintenance'))::int as maintenance
    from slot_states(l.id, now(), now() + interval '1 hour') s
  ) st
  left join pricing_rules pr on pr.location_id = l.id
  where l.is_active and d.km <= p_radius_km
  order by d.km;
$$;

create or replace function email_for_mobile(p_mobile text) returns text
language sql stable security definer set search_path = public as $$
  select email from users where mobile = p_mobile limit 1;
$$;

-- ---------------------------------------------------------------------
-- PRICING
-- ---------------------------------------------------------------------
create or replace function calc_price(
  p_location uuid, p_vehicle_type text, p_start timestamptz, p_end timestamptz)
returns jsonb language plpgsql stable security definer set search_path = public as $$
declare
  r pricing_rules%rowtype;
  v_hours int; v_hourly numeric; v_daily numeric;
  v_days int; v_rem int; v_base numeric; v_mult numeric := 1; v_peak boolean := false;
  v_hour int; v_tax numeric;
begin
  select * into r from pricing_rules where location_id = p_location;
  if not found then raise exception 'Pricing is not configured for this parking location'; end if;
  if p_end <= p_start then raise exception 'Exit time must be after entry time'; end if;
  v_hours := ceil(extract(epoch from (p_end - p_start)) / 3600.0);
  if v_hours < r.min_hours then raise exception 'Minimum booking duration is % hour(s)', r.min_hours; end if;
  if v_hours > r.max_hours then raise exception 'Maximum booking duration is % hour(s)', r.max_hours; end if;

  if p_vehicle_type = 'two_wheeler' then
    v_hourly := r.two_hourly; v_daily := r.two_daily;
  else
    v_hourly := r.four_hourly; v_daily := r.four_daily;
  end if;

  if r.peak_enabled then
    v_hour := extract(hour from (p_start at time zone 'Asia/Kolkata'))::int;
    if (r.peak_start <= r.peak_end and v_hour >= r.peak_start and v_hour < r.peak_end)
       or (r.peak_start > r.peak_end and (v_hour >= r.peak_start or v_hour < r.peak_end)) then
      v_mult := r.peak_multiplier; v_peak := true;
    end if;
  end if;

  v_days := v_hours / 24;
  v_rem := v_hours % 24;
  v_base := v_days * v_daily;
  if v_rem > 0 then
    if v_daily > 0 then
      v_base := v_base + least(v_rem * v_hourly * v_mult, v_daily);
    else
      v_base := v_base + v_rem * v_hourly * v_mult;
    end if;
  end if;
  v_base := round(v_base, 2);
  v_tax := round(v_base * r.tax_percent / 100, 2);

  return jsonb_build_object(
    'hours', v_hours, 'rate_hourly', v_hourly, 'peak_applied', v_peak, 'peak_multiplier', v_mult,
    'base_amount', v_base, 'tax_percent', r.tax_percent, 'tax_amount', v_tax,
    'total_amount', v_base + v_tax);
end $$;

-- ---------------------------------------------------------------------
-- BOOKING WORKFLOW (all transactional)
-- ---------------------------------------------------------------------
create or replace function create_booking(
  p_location uuid, p_slot uuid, p_vehicle_type text, p_vehicle_number text,
  p_model text, p_color text, p_name text, p_mobile text, p_email text,
  p_start timestamptz, p_end timestamptz, p_payment_method text,
  p_booking_type text default 'online')
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  v_uid uuid := auth.uid();
  v_loc parking_locations%rowtype;
  v_slot parking_slots%rowtype;
  v_quote jsonb;
  v_id uuid; v_code text; v_token text; v_pay text; v_vehicle_id uuid;
  v_veh text := upper(regexp_replace(coalesce(p_vehicle_number, ''), '\s+', '', 'g'));
begin
  if v_uid is null then raise exception 'Please sign in to continue'; end if;
  if p_booking_type not in ('online', 'offline') then raise exception 'Invalid booking type'; end if;
  if p_booking_type = 'offline' and not admin_can_access(p_location) then
    raise exception 'You are not allowed to create bookings for this location';
  end if;
  if p_start is null or p_end is null or p_end <= p_start then raise exception 'Exit time must be after entry time'; end if;
  if v_veh = '' then raise exception 'Vehicle registration number is required'; end if;
  if coalesce(trim(p_name), '') = '' or coalesce(trim(p_mobile), '') = '' then
    raise exception 'Customer name and mobile number are required';
  end if;
  if p_vehicle_type not in ('two_wheeler', 'four_wheeler') then raise exception 'Invalid vehicle type'; end if;

  select * into v_loc from parking_locations where id = p_location and is_active;
  if not found then raise exception 'This parking location is not available'; end if;
  if (p_vehicle_type = 'two_wheeler' and not v_loc.supports_two_wheeler)
     or (p_vehicle_type = 'four_wheeler' and not v_loc.supports_four_wheeler) then
    raise exception 'This parking location does not support the selected vehicle type';
  end if;
  if p_booking_type = 'online' and p_start < now() - interval '15 minutes' then
    raise exception 'Entry time cannot be in the past';
  end if;
  if p_payment_method = 'cash' and p_booking_type = 'online' and not v_loc.allow_cash then
    raise exception 'Cash payment is not enabled for this location';
  end if;
  if p_payment_method = 'upi' and coalesce(v_loc.upi_id, '') = '' then
    raise exception 'UPI is not set up for this location. Choose another payment method.';
  end if;

  if p_slot is null then
    select s.* into v_slot from parking_slots s
    where s.location_id = p_location and s.vehicle_type = p_vehicle_type and not s.is_disabled
      and not exists (
        select 1 from bookings b
        where b.slot_id = s.id and b.status in ('confirmed', 'checked_in')
          and tstzrange(b.start_time, b.end_time) && tstzrange(p_start, p_end))
    order by s.code limit 1
    for update of s skip locked;
    if not found then raise exception 'No slots are available for the selected time'; end if;
  else
    select * into v_slot from parking_slots where id = p_slot and location_id = p_location for update;
    if not found then raise exception 'Slot not found'; end if;
    if v_slot.is_disabled then raise exception 'This slot is under maintenance'; end if;
    if v_slot.vehicle_type <> p_vehicle_type then
      raise exception 'This slot does not support the selected vehicle type';
    end if;
  end if;

  v_quote := calc_price(p_location, p_vehicle_type, p_start, p_end);
  -- Cash and UPI-QR payments cannot be verified by the app: they stay 'pending' until staff confirm.
  v_pay := case when p_payment_method in ('cash', 'upi') then 'pending' else 'paid' end;

  loop
    v_code := 'SP' || to_char(now() at time zone 'Asia/Kolkata', 'YYMMDD')
              || upper(substr(md5(random()::text || clock_timestamp()::text), 1, 5));
    exit when not exists (select 1 from bookings where booking_code = v_code);
  end loop;
  v_token := replace(gen_random_uuid()::text, '-', '');

  if p_booking_type = 'online' then
    insert into vehicles(user_id, reg_number, vehicle_type, model, color)
    values (v_uid, v_veh, p_vehicle_type, nullif(p_model, ''), nullif(p_color, ''))
    on conflict (user_id, reg_number) do update
      set model = excluded.model, color = excluded.color, vehicle_type = excluded.vehicle_type
    returning id into v_vehicle_id;
  end if;

  begin
    insert into bookings(
      booking_code, qr_token, user_id, vehicle_id, location_id, slot_id,
      customer_name, customer_mobile, customer_email,
      vehicle_number, vehicle_type, vehicle_model, vehicle_color,
      booking_type, start_time, end_time,
      base_amount, tax_amount, total_amount, final_amount,
      payment_method, payment_status, status, created_by)
    values (
      v_code, v_token, case when p_booking_type = 'online' then v_uid end, v_vehicle_id,
      p_location, v_slot.id,
      trim(p_name), trim(p_mobile), nullif(trim(coalesce(p_email, '')), ''),
      v_veh, p_vehicle_type, nullif(p_model, ''), nullif(p_color, ''),
      p_booking_type, p_start, p_end,
      (v_quote->>'base_amount')::numeric, (v_quote->>'tax_amount')::numeric,
      (v_quote->>'total_amount')::numeric, (v_quote->>'total_amount')::numeric,
      p_payment_method, v_pay, 'confirmed', v_uid)
    returning id into v_id;
  exception when exclusion_violation then
    raise exception 'This slot was just booked by someone else. Please choose another slot.';
  end;

  insert into payments(booking_id, method, amount, status, provider_ref)
  values (v_id, p_payment_method, (v_quote->>'total_amount')::numeric,
          case when v_pay = 'paid' then 'success' else 'pending' end,
          case when v_pay = 'paid' then 'SIM-' || upper(substr(md5(v_id::text), 1, 10)) end);

  insert into parking_history(booking_id, location_id, action, actor_id, details)
  values (v_id, p_location, 'booking_created', v_uid,
          jsonb_build_object('type', p_booking_type, 'slot', v_slot.code, 'code', v_code));

  if p_booking_type = 'online' then
    insert into notifications(user_id, booking_id, title, body, type) values
      (v_uid, v_id, 'Booking successful',
       'Booking ' || v_code || ' confirmed at ' || v_loc.name || ' (slot ' || v_slot.code || ').', 'booking');
    if v_pay = 'paid' then
      insert into notifications(user_id, booking_id, title, body, type) values
        (v_uid, v_id, 'Payment successful',
         'We received Rs. ' || (v_quote->>'total_amount') || ' for booking ' || v_code || '.', 'payment');
    end if;
  end if;

  return jsonb_build_object('id', v_id, 'booking_code', v_code);
end $$;

-- Staff confirm that a UPI / cash payment really arrived (checked in their bank or UPI app).
create or replace function confirm_payment(p_booking uuid, p_reference text default null) returns void
language plpgsql security definer set search_path = public as $$
declare b bookings%rowtype;
begin
  if not is_admin() then raise exception 'Only parking staff can confirm payments'; end if;
  select * into b from bookings where id = p_booking for update;
  if not found then raise exception 'Booking not found'; end if;
  if not admin_can_access(b.location_id) then raise exception 'This booking belongs to a different parking location'; end if;
  if b.status in ('cancelled', 'expired') then raise exception 'This booking is % and cannot be paid', b.status; end if;
  if b.payment_status = 'paid' then raise exception 'Payment is already confirmed'; end if;
  update bookings set payment_status = 'paid' where id = b.id;
  update payments set status = 'success',
         provider_ref = coalesce(nullif(trim(p_reference), ''), 'CONFIRMED-' || upper(substr(md5(b.id::text), 1, 8)))
  where booking_id = b.id and status = 'pending';
  insert into parking_history(booking_id, location_id, action, actor_id, details)
  values (b.id, b.location_id, 'payment_confirmed', auth.uid(), jsonb_build_object('method', b.payment_method));
  if b.user_id is not null then
    insert into notifications(user_id, booking_id, title, body, type)
    values (b.user_id, b.id, 'Payment successful',
            'We confirmed your payment of Rs. ' || b.total_amount || ' for booking ' || b.booking_code || '.', 'payment');
  end if;
end $$;

create or replace function check_in(p_booking uuid) returns jsonb
language plpgsql security definer set search_path = public as $$
declare b bookings%rowtype; v_slot parking_slots%rowtype; v_slot_id uuid;
begin
  if not is_admin() then raise exception 'Only parking staff can check in vehicles'; end if;
  select * into b from bookings where id = p_booking for update;
  if not found then raise exception 'Booking not found'; end if;
  if not admin_can_access(b.location_id) then
    raise exception 'This booking belongs to a different parking location';
  end if;
  if b.status = 'checked_in' then
    raise exception 'Duplicate check-in: this vehicle was already checked in at %',
      to_char(b.checked_in_at at time zone 'Asia/Kolkata', 'HH12:MI AM');
  end if;
  if b.status = 'cancelled' then raise exception 'This booking was cancelled and cannot be used'; end if;
  if b.status = 'completed' then raise exception 'This ticket was already used and checked out'; end if;
  if b.status = 'expired' or now() > b.end_time then raise exception 'This booking has expired'; end if;
  if now() < b.start_time - interval '30 minutes' then
    raise exception 'Too early: entry opens 30 minutes before the booked start time';
  end if;
  if b.payment_status = 'failed' then raise exception 'Payment failed for this booking'; end if;

  select * into v_slot from parking_slots where id = b.slot_id for update;
  v_slot_id := b.slot_id;
  if v_slot.is_disabled or exists (
       select 1 from bookings o where o.slot_id = b.slot_id and o.status = 'checked_in' and o.id <> b.id) then
    -- assigned slot is not usable right now: assign another free slot
    select s.id into v_slot_id from parking_slots s
    where s.location_id = b.location_id and s.vehicle_type = b.vehicle_type and not s.is_disabled
      and not exists (
        select 1 from bookings o
        where o.slot_id = s.id and o.status in ('confirmed', 'checked_in') and o.id <> b.id
          and tstzrange(o.start_time, greatest(o.end_time, now())) && tstzrange(b.start_time, b.end_time))
    order by s.code limit 1
    for update of s skip locked;
    if v_slot_id is null then
      raise exception 'The assigned slot is unavailable and no replacement slot is free';
    end if;
  end if;

  update bookings set status = 'checked_in', checked_in_at = now(), slot_id = v_slot_id where id = b.id;
  insert into check_in_records(booking_id, slot_id, staff_id) values (b.id, v_slot_id, auth.uid());
  insert into parking_history(booking_id, location_id, action, actor_id, details)
  values (b.id, b.location_id, 'checked_in', auth.uid(), jsonb_build_object('slot_id', v_slot_id));
  if b.user_id is not null then
    insert into notifications(user_id, booking_id, title, body, type)
    values (b.user_id, b.id, 'Vehicle checked in',
            'Your vehicle ' || b.vehicle_number || ' has entered the parking.', 'checkin');
  end if;
  return jsonb_build_object('booking_code', b.booking_code, 'slot_id', v_slot_id, 'checked_in_at', now());
end $$;

create or replace function checkout_calc(p_booking uuid) returns jsonb
language plpgsql security definer set search_path = public as $$
declare
  b bookings%rowtype; r pricing_rules%rowtype;
  v_booked int; v_actual int; v_extra int; v_extra_hours int;
  v_rate numeric; v_extra_charge numeric; v_extra_tax numeric; v_final numeric; v_due numeric;
begin
  if not is_admin() then raise exception 'Only parking staff can check out vehicles'; end if;
  select * into b from bookings where id = p_booking;
  if not found then raise exception 'Booking not found'; end if;
  if not admin_can_access(b.location_id) then
    raise exception 'This booking belongs to a different parking location';
  end if;
  if b.status <> 'checked_in' then
    raise exception 'No valid active check-in found for this booking (status: %)', b.status;
  end if;
  select * into r from pricing_rules where location_id = b.location_id;

  v_booked := ceil(extract(epoch from (b.end_time - b.start_time)) / 60);
  v_actual := greatest(1, ceil(extract(epoch from (now() - b.checked_in_at)) / 60));
  -- overstay = time past the booked exit time (not stay length), after the grace period
  v_extra := greatest(0, ceil(extract(epoch from (now() - b.end_time)) / 60)::int - r.grace_minutes);
  v_extra_hours := ceil(v_extra / 60.0);
  v_rate := case when b.vehicle_type = 'two_wheeler' then r.two_extra_hour else r.four_extra_hour end;
  v_extra_charge := v_extra_hours * v_rate;
  v_extra_tax := round(v_extra_charge * r.tax_percent / 100, 2);
  v_final := b.total_amount + v_extra_charge + v_extra_tax;
  v_due := case when b.payment_status = 'paid' then v_extra_charge + v_extra_tax else v_final end;

  return jsonb_build_object(
    'booking_id', b.id, 'booking_code', b.booking_code,
    'checked_in_at', b.checked_in_at, 'checked_out_at', now(),
    'booked_minutes', v_booked, 'actual_minutes', v_actual,
    'extra_minutes', v_extra, 'extra_hours', v_extra_hours, 'extra_rate', v_rate,
    'extra_charge', v_extra_charge, 'extra_tax', v_extra_tax,
    'booked_amount', b.total_amount, 'final_amount', v_final,
    'payment_status', b.payment_status, 'amount_due', v_due);
end $$;

create or replace function check_out(p_booking uuid) returns jsonb
language plpgsql security definer set search_path = public as $$
declare b bookings%rowtype; v jsonb; v_due numeric;
begin
  v := checkout_calc(p_booking);
  select * into b from bookings where id = p_booking for update;
  if b.status <> 'checked_in' then raise exception 'This vehicle is not checked in'; end if;
  v_due := (v->>'amount_due')::numeric;

  update bookings set
    status = 'completed', checked_out_at = now(),
    actual_minutes = (v->>'actual_minutes')::int,
    extra_charge = (v->>'extra_charge')::numeric + (v->>'extra_tax')::numeric,
    final_amount = (v->>'final_amount')::numeric,
    payment_status = 'paid'
  where id = b.id;

  -- Anything still unpaid is collected at the counter and recorded as received.
  if b.payment_status <> 'paid' then
    update payments set status = 'success', provider_ref = coalesce(provider_ref, 'COUNTER-' || upper(substr(md5(b.id::text), 1, 8)))
    where booking_id = b.id and status = 'pending';
  end if;
  if (v->>'extra_charge')::numeric + (v->>'extra_tax')::numeric > 0 then
    insert into payments(booking_id, method, amount, status, provider_ref)
    values (b.id, 'cash', (v->>'extra_charge')::numeric + (v->>'extra_tax')::numeric, 'success',
            'EXTRA-' || upper(substr(md5(b.id::text), 1, 8)));
  end if;
  insert into check_out_records(booking_id, staff_id, booked_minutes, actual_minutes, extra_minutes, extra_charge, final_amount)
  values (b.id, auth.uid(), (v->>'booked_minutes')::int, (v->>'actual_minutes')::int,
          (v->>'extra_minutes')::int, (v->>'extra_charge')::numeric + (v->>'extra_tax')::numeric,
          (v->>'final_amount')::numeric);
  insert into parking_history(booking_id, location_id, action, actor_id, details)
  values (b.id, b.location_id, 'checked_out', auth.uid(), v);
  if b.user_id is not null then
    insert into notifications(user_id, booking_id, title, body, type)
    values (b.user_id, b.id, 'Checkout completed',
            'Final amount Rs. ' || (v->>'final_amount') || ' for booking ' || b.booking_code || '. Thank you!', 'checkout');
  end if;
  return v;
end $$;

create or replace function cancel_booking(p_booking uuid) returns jsonb
language plpgsql security definer set search_path = public as $$
declare b bookings%rowtype; r pricing_rules%rowtype; v_fee numeric := 0; v_refund numeric := 0;
begin
  if auth.uid() is null then raise exception 'Please sign in to continue'; end if;
  select * into b from bookings where id = p_booking for update;
  if not found then raise exception 'Booking not found'; end if;
  if not (b.user_id = auth.uid() or (is_admin() and admin_can_access(b.location_id))) then
    raise exception 'You cannot cancel this booking';
  end if;
  if b.status <> 'confirmed' then
    raise exception 'Only upcoming bookings can be cancelled (current status: %)', b.status;
  end if;
  select * into r from pricing_rules where location_id = b.location_id;

  if b.payment_status = 'paid' then
    -- Policy: free cancellation up to 1 hour before start, otherwise the cancellation fee applies.
    if now() > b.start_time - interval '1 hour' then
      v_fee := least(coalesce(r.cancellation_fee, 0), b.total_amount);
    end if;
    v_refund := b.total_amount - v_fee;
  end if;

  update bookings set
    status = 'cancelled', cancelled_at = now(), cancel_fee = v_fee,
    payment_status = case when b.payment_status = 'paid' then 'refunded' else b.payment_status end
  where id = b.id;

  if v_refund > 0 then
    insert into payments(booking_id, method, amount, status, provider_ref)
    values (b.id, b.payment_method, v_refund, 'refunded', 'REF-' || upper(substr(md5(b.id::text), 1, 8)));
  end if;
  insert into parking_history(booking_id, location_id, action, actor_id, details)
  values (b.id, b.location_id, 'cancelled', auth.uid(), jsonb_build_object('fee', v_fee, 'refund', v_refund));
  if b.user_id is not null then
    insert into notifications(user_id, booking_id, title, body, type)
    values (b.user_id, b.id, 'Booking cancelled',
            'Booking ' || b.booking_code || ' was cancelled.' ||
            case when v_refund > 0 then ' Rs. ' || v_refund || ' will be refunded.' else '' end, 'cancel');
  end if;
  return jsonb_build_object('fee', v_fee, 'refund', v_refund);
end $$;

create or replace function expire_stale_bookings() returns int
language plpgsql security definer set search_path = public as $$
declare n int;
begin
  update bookings set status = 'expired' where status = 'confirmed' and end_time < now();
  get diagnostics n = row_count;
  return n;
end $$;

-- Creates "upcoming reminder" / "parking almost over" notifications for the caller.
-- (Call from a pg_cron job for push-style delivery; the app also calls it when opened.)
create or replace function generate_reminders() returns void
language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is null then return; end if;
  insert into notifications(user_id, booking_id, title, body, type)
  select b.user_id, b.id, 'Upcoming parking reminder',
         'Booking ' || b.booking_code || ' at ' || l.name || ' starts at ' ||
         to_char(b.start_time at time zone 'Asia/Kolkata', 'HH12:MI AM') || '.', 'reminder'
  from bookings b join parking_locations l on l.id = b.location_id
  where b.user_id = auth.uid() and b.status = 'confirmed'
    and b.start_time between now() and now() + interval '60 minutes'
    and not exists (select 1 from notifications n where n.booking_id = b.id and n.type = 'reminder');

  insert into notifications(user_id, booking_id, title, body, type)
  select b.user_id, b.id, 'Parking duration almost completed',
         'Your booked time at ' || l.name || ' ends at ' ||
         to_char(b.end_time at time zone 'Asia/Kolkata', 'HH12:MI AM') || '. Extra hours are charged.', 'ending'
  from bookings b join parking_locations l on l.id = b.location_id
  where b.user_id = auth.uid() and b.status = 'checked_in'
    and b.end_time between now() and now() + interval '30 minutes'
    and not exists (select 1 from notifications n where n.booking_id = b.id and n.type = 'ending');
end $$;

-- ---------------------------------------------------------------------
-- ADMIN REPORTING
-- ---------------------------------------------------------------------
create or replace view booking_revenue with (security_invoker = true) as
select
  b.id as booking_id, b.location_id, l.name as location_name,
  b.booking_type, b.vehicle_type,
  case when b.status = 'cancelled' then coalesce(b.cancel_fee, 0) else b.final_amount end as revenue,
  coalesce(b.checked_out_at, b.cancelled_at, b.created_at) as revenue_at,
  round(extract(epoch from (b.end_time - b.start_time)) / 3600.0, 2) as hours
from bookings b
join parking_locations l on l.id = b.location_id
where b.payment_status in ('paid', 'refunded');

create or replace function admin_stats(p_location uuid default null) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare
  v_total int := 0; v_av int := 0; v_res int := 0; v_occ int := 0; v_maint int := 0;
  v_today timestamptz := date_trunc('day', now() at time zone 'Asia/Kolkata') at time zone 'Asia/Kolkata';
  v_month timestamptz := date_trunc('month', now() at time zone 'Asia/Kolkata') at time zone 'Asia/Kolkata';
  v_bk_today int; v_active int; v_rev_today numeric; v_rev_month numeric;
begin
  if not is_admin() then raise exception 'Admins only'; end if;
  select count(*)::int,
         (count(*) filter (where s.state = 'available'))::int,
         (count(*) filter (where s.state = 'reserved'))::int,
         (count(*) filter (where s.state = 'occupied'))::int,
         (count(*) filter (where s.state = 'maintenance'))::int
    into v_total, v_av, v_res, v_occ, v_maint
  from parking_locations l
  cross join lateral slot_states(l.id, now(), now() + interval '1 hour') s
  where (p_location is null or l.id = p_location) and admin_can_access(l.id);

  select count(*)::int into v_bk_today from bookings b
   where b.created_at >= v_today and (p_location is null or b.location_id = p_location) and admin_can_access(b.location_id);
  select count(*)::int into v_active from bookings b
   where b.status = 'checked_in' and (p_location is null or b.location_id = p_location) and admin_can_access(b.location_id);
  select coalesce(sum(r.revenue), 0) into v_rev_today from booking_revenue r
   where r.revenue_at >= v_today and (p_location is null or r.location_id = p_location) and admin_can_access(r.location_id);
  select coalesce(sum(r.revenue), 0) into v_rev_month from booking_revenue r
   where r.revenue_at >= v_month and (p_location is null or r.location_id = p_location) and admin_can_access(r.location_id);

  return jsonb_build_object(
    'total_slots', v_total, 'available', v_av, 'reserved', v_res, 'occupied', v_occ, 'maintenance', v_maint,
    'bookings_today', v_bk_today, 'active_vehicles', v_active,
    'revenue_today', v_rev_today, 'revenue_month', v_rev_month);
end $$;

create or replace function admin_customers(p_location uuid default null)
returns table (
  customer_id text, customer_name text, mobile text, email text,
  total_bookings bigint, total_hours numeric, total_spent numeric, last_booking timestamptz)
language sql stable security definer set search_path = public as $$
  select
    'CUS-' || upper(substr(md5(b.customer_mobile), 1, 6)),
    (array_agg(b.customer_name order by b.created_at desc))[1],
    b.customer_mobile,
    (array_agg(b.customer_email order by b.created_at desc) filter (where b.customer_email is not null))[1],
    count(*),
    round(coalesce(sum(extract(epoch from (b.end_time - b.start_time)) / 3600.0) filter (where b.status <> 'cancelled'), 0), 1),
    coalesce(sum(case when b.status = 'cancelled' then coalesce(b.cancel_fee, 0) else b.final_amount end)
             filter (where b.payment_status in ('paid', 'refunded')), 0),
    max(b.created_at)
  from bookings b
  where is_admin() and admin_can_access(b.location_id)
    and (p_location is null or b.location_id = p_location)
  group by b.customer_mobile
  order by max(b.created_at) desc;
$$;

-- ---------------------------------------------------------------------
-- ROW LEVEL SECURITY
-- ---------------------------------------------------------------------
alter table parking_locations enable row level security;
alter table users enable row level security;
alter table admins enable row level security;
alter table parking_slots enable row level security;
alter table vehicles enable row level security;
alter table pricing_rules enable row level security;
alter table bookings enable row level security;
alter table payments enable row level security;
alter table check_in_records enable row level security;
alter table check_out_records enable row level security;
alter table notifications enable row level security;
alter table parking_history enable row level security;
alter table location_activity enable row level security;

drop policy if exists loc_select on parking_locations;
create policy loc_select on parking_locations for select using (is_active or admin_can_access(id));
drop policy if exists loc_insert on parking_locations;
create policy loc_insert on parking_locations for insert to authenticated with check (admin_role() = 'super_admin');
drop policy if exists loc_update on parking_locations;
create policy loc_update on parking_locations for update to authenticated
  using (admin_can_access(id) and admin_role() in ('super_admin', 'manager'));
drop policy if exists loc_delete on parking_locations;
create policy loc_delete on parking_locations for delete to authenticated using (admin_role() = 'super_admin');

drop policy if exists users_select on users;
create policy users_select on users for select to authenticated using (id = auth.uid() or is_admin());
drop policy if exists users_update on users;
create policy users_update on users for update to authenticated using (id = auth.uid());

drop policy if exists admins_select on admins;
create policy admins_select on admins for select to authenticated using (id = auth.uid());

drop policy if exists slots_select on parking_slots;
create policy slots_select on parking_slots for select using (true);
drop policy if exists slots_write on parking_slots;
create policy slots_write on parking_slots for all to authenticated
  using (admin_can_access(location_id) and admin_role() in ('super_admin', 'manager'))
  with check (admin_can_access(location_id) and admin_role() in ('super_admin', 'manager'));

drop policy if exists vehicles_own on vehicles;
create policy vehicles_own on vehicles for all to authenticated using (user_id = auth.uid()) with check (user_id = auth.uid());

drop policy if exists pricing_select on pricing_rules;
create policy pricing_select on pricing_rules for select using (true);
drop policy if exists pricing_write on pricing_rules;
create policy pricing_write on pricing_rules for all to authenticated
  using (admin_can_access(location_id) and admin_role() in ('super_admin', 'manager'))
  with check (admin_can_access(location_id) and admin_role() in ('super_admin', 'manager'));

-- Bookings are only ever written through the RPC functions above.
drop policy if exists bookings_select on bookings;
create policy bookings_select on bookings for select to authenticated
  using (user_id = auth.uid() or (is_admin() and admin_can_access(location_id)));

drop policy if exists payments_select on payments;
create policy payments_select on payments for select to authenticated
  using (exists (select 1 from bookings b where b.id = booking_id));

drop policy if exists cin_select on check_in_records;
create policy cin_select on check_in_records for select to authenticated using (is_admin());
drop policy if exists cout_select on check_out_records;
create policy cout_select on check_out_records for select to authenticated using (is_admin());
drop policy if exists hist_select on parking_history;
create policy hist_select on parking_history for select to authenticated
  using (is_admin() and (location_id is null or admin_can_access(location_id)));

drop policy if exists notif_select on notifications;
create policy notif_select on notifications for select to authenticated using (user_id = auth.uid());
drop policy if exists notif_update on notifications;
create policy notif_update on notifications for update to authenticated using (user_id = auth.uid());

drop policy if exists activity_select on location_activity;
create policy activity_select on location_activity for select using (true);

-- ---------------------------------------------------------------------
-- REALTIME + STORAGE
-- ---------------------------------------------------------------------
do $$ begin
  begin alter publication supabase_realtime add table location_activity; exception when others then null; end;
  begin alter publication supabase_realtime add table notifications; exception when others then null; end;
end $$;

insert into storage.buckets (id, name, public) values ('avatars', 'avatars', true)
on conflict (id) do nothing;

drop policy if exists avatars_read on storage.objects;
create policy avatars_read on storage.objects for select using (bucket_id = 'avatars');
drop policy if exists avatars_insert on storage.objects;
create policy avatars_insert on storage.objects for insert to authenticated
  with check (bucket_id = 'avatars' and (storage.foldername(name))[1] = auth.uid()::text);
drop policy if exists avatars_update on storage.objects;
create policy avatars_update on storage.objects for update to authenticated
  using (bucket_id = 'avatars' and (storage.foldername(name))[1] = auth.uid()::text);

-- ---------------------------------------------------------------------
-- CREATE YOUR FIRST ADMIN
-- 1) Supabase Dashboard > Authentication > Users > Add user (email + password, tick "Auto confirm").
-- 2) Run (replace the email):
--
-- insert into admins (id, full_name, email, role)
-- select id, 'Super Admin', email, 'super_admin' from auth.users where email = 'admin@example.com';
--
-- Manager / staff are tied to one location:
-- insert into admins (id, full_name, email, role, location_id)
-- select id, 'Manager', email, 'manager', (select id from parking_locations limit 1)
-- from auth.users where email = 'manager@example.com';
-- ---------------------------------------------------------------------
