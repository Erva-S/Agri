-- Dharti Agri Rentals - Operator Module Initial Schema & Security
-- Migration: 20261226000001_operator_module.sql
--
-- REVIEW NOTE FOR TEAM:
-- Tables marked [SHARED CONTRACT] are minimal definitions required by the
-- Operator Module. Align column names/IDs with Farmer/Admin/Billing modules
-- before applying to a shared team database.

create extension if not exists pgcrypto;

-- ============================================================================
-- 1. PROFILES & ROLES
-- ============================================================================
-- NOTE: Authorization always checks public.profiles (never user_metadata).
create table if not exists public.profiles (
  id uuid primary key references auth.users (id) on delete cascade,
  role text not null check (role in ('operator', 'farmer', 'staff', 'admin')),
  full_name text not null,
  phone text,
  preferred_language text not null default 'en' check (preferred_language in ('en', 'hi')),
  is_active boolean not null default true,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

-- ============================================================================
-- 2. [SHARED CONTRACT] CORE DOMAIN TABLES
-- ============================================================================
create table if not exists public.farmers (
  id uuid primary key default gen_random_uuid(),
  full_name text not null,
  phone text not null,
  village text not null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table if not exists public.fields (
  id uuid primary key default gen_random_uuid(),
  farmer_id uuid not null references public.farmers (id) on delete restrict,
  name text not null,
  village text not null,
  area_acres numeric(10, 2) not null check (area_acres > 0),
  crop text not null,
  landmark text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table if not exists public.services (
  id uuid primary key default gen_random_uuid(),
  code text not null unique,
  name text not null,
  name_hi text not null,
  billing_unit text not null check (billing_unit in ('hourly', 'per_acre')),
  description text,
  created_at timestamptz not null default now()
);

create table if not exists public.machines (
  id uuid primary key default gen_random_uuid(),
  machine_code text not null unique,
  name text not null,
  category text not null check (category in ('tractor', 'rotavator', 'seed_drill', 'harvester', 'other')),
  make_model text not null,
  registration_no text,
  last_meter_reading numeric(10, 2) not null default 0 check (last_meter_reading >= 0),
  meter_unit text not null default 'hours' check (meter_unit in ('hours', 'none')),
  status text not null default 'available' check (status in ('available', 'in_use', 'unavailable', 'maintenance')),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table if not exists public.bookings (
  id uuid primary key default gen_random_uuid(),
  booking_code text not null unique,
  farmer_id uuid not null references public.farmers (id) on delete restrict,
  field_id uuid not null references public.fields (id) on delete restrict,
  service_id uuid not null references public.services (id) on delete restrict,
  billing_unit text not null check (billing_unit in ('hourly', 'per_acre')),
  requested_slot_start timestamptz not null,
  requested_slot_end timestamptz not null,
  source_channel text not null default 'staff',
  status text not null default 'confirmed',
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table if not exists public.jobs (
  id uuid primary key default gen_random_uuid(),
  job_code text not null unique,
  booking_id uuid references public.bookings (id) on delete set null,
  farmer_id uuid not null references public.farmers (id) on delete restrict,
  field_id uuid not null references public.fields (id) on delete restrict,
  service_id uuid not null references public.services (id) on delete restrict,
  operator_id uuid not null references public.profiles (id) on delete restrict,
  scheduled_start timestamptz not null,
  scheduled_end timestamptz not null,
  billing_unit text not null check (billing_unit in ('hourly', 'per_acre')),
  status text not null default 'assigned' check (
    status in (
      'assigned',
      'in_progress',
      'awaiting_farmer_confirmation',
      'completed',
      'paused',
      'cancelled'
    )
  ),
  paused_reason text,
  staff_note text,
  reassigned_from_job_id uuid references public.jobs (id) on delete set null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  check (scheduled_end > scheduled_start)
);

create table if not exists public.job_equipment (
  id uuid primary key default gen_random_uuid(),
  job_id uuid not null references public.jobs (id) on delete cascade,
  machine_id uuid not null references public.machines (id) on delete restrict,
  role_label text not null default 'primary',
  is_primary boolean not null default false,
  created_at timestamptz not null default now(),
  unique (job_id, machine_id)
);

-- ============================================================================
-- 3. OPERATOR MODULE OUTPUT TABLES
-- ============================================================================
create table if not exists public.job_work_logs (
  id uuid primary key default gen_random_uuid(),
  job_id uuid not null unique references public.jobs (id) on delete cascade,
  operator_id uuid not null references public.profiles (id) on delete restrict,
  start_meter_reading numeric(10, 2) not null check (start_meter_reading >= 0),
  started_at timestamptz not null,
  end_meter_reading numeric(10, 2) check (end_meter_reading is null or end_meter_reading >= start_meter_reading),
  ended_at timestamptz,
  actual_acres numeric(10, 2) check (actual_acres is null or actual_acres > 0),
  work_notes text,
  completion_photo_path text,
  meter_hours numeric(10, 2) check (meter_hours is null or meter_hours >= 0),
  total_downtime_minutes integer not null default 0 check (total_downtime_minutes >= 0),
  billing_unit_snapshot text not null check (billing_unit_snapshot in ('hourly', 'per_acre')),
  current_revision_version integer not null default 0,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table if not exists public.job_downtime_logs (
  id uuid primary key default gen_random_uuid(),
  job_id uuid not null references public.jobs (id) on delete cascade,
  machine_id uuid references public.machines (id) on delete restrict,
  operator_id uuid not null references public.profiles (id) on delete restrict,
  reason text not null,
  duration_minutes integer not null check (duration_minutes > 0),
  started_at timestamptz not null default now(),
  notes text,
  client_request_id uuid not null unique,
  created_at timestamptz not null default now()
);

create table if not exists public.job_fuel_logs (
  id uuid primary key default gen_random_uuid(),
  job_id uuid not null references public.jobs (id) on delete cascade,
  machine_id uuid not null references public.machines (id) on delete restrict,
  operator_id uuid not null references public.profiles (id) on delete restrict,
  litres numeric(10, 2) not null check (litres > 0),
  filled_at timestamptz not null default now(),
  cost_inr numeric(12, 2) check (cost_inr is null or cost_inr >= 0),
  note text,
  client_request_id uuid not null unique,
  created_at timestamptz not null default now()
);

create table if not exists public.job_work_revisions (
  id uuid primary key default gen_random_uuid(),
  job_id uuid not null references public.jobs (id) on delete cascade,
  revision_version integer not null check (revision_version > 0),
  operator_id uuid not null references public.profiles (id) on delete restrict,
  start_meter_reading numeric(10, 2) not null check (start_meter_reading >= 0),
  end_meter_reading numeric(10, 2) not null check (end_meter_reading >= start_meter_reading),
  meter_hours numeric(10, 2) not null check (meter_hours >= 0),
  total_downtime_minutes integer not null default 0 check (total_downtime_minutes >= 0),
  actual_acres numeric(10, 2) not null check (actual_acres > 0),
  work_notes text,
  completion_photo_path text not null,
  billing_unit_snapshot text not null check (billing_unit_snapshot in ('hourly', 'per_acre')),
  submitted_at timestamptz not null default now(),
  client_request_id uuid not null unique,
  unique (job_id, revision_version)
);

create table if not exists public.job_confirmations (
  id uuid primary key default gen_random_uuid(),
  job_id uuid not null references public.jobs (id) on delete cascade,
  revision_id uuid not null references public.job_work_revisions (id) on delete restrict,
  revision_version integer not null check (revision_version > 0),
  operator_id uuid not null references public.profiles (id) on delete restrict,
  decision text not null check (decision in ('confirmed', 'correction_requested')),
  confirmed_by_channel text not null default 'operator_device',
  correction_note text,
  confirmed_snapshot jsonb not null,
  confirmed_at timestamptz not null default now(),
  client_request_id uuid not null unique
);

create table if not exists public.machine_breakdowns (
  id uuid primary key default gen_random_uuid(),
  job_id uuid not null references public.jobs (id) on delete cascade,
  machine_id uuid not null references public.machines (id) on delete restrict,
  operator_id uuid not null references public.profiles (id) on delete restrict,
  meter_reading numeric(10, 2) not null check (meter_reading >= 0),
  description text not null,
  photo_path text,
  can_continue boolean not null default false,
  job_paused boolean not null default false,
  status text not null default 'reported' check (status in ('reported', 'acknowledged', 'in_repair', 'resolved')),
  staff_resolution_note text,
  client_request_id uuid not null unique,
  reported_at timestamptz not null default now()
);

create table if not exists public.operator_action_requests (
  client_request_id uuid primary key,
  operator_id uuid not null references public.profiles (id) on delete cascade,
  action_type text not null,
  job_id uuid references public.jobs (id) on delete cascade,
  response_payload jsonb not null default '{}'::jsonb,
  created_at timestamptz not null default now()
);

-- ============================================================================
-- 4. INDEXES
-- ============================================================================
create index if not exists idx_fields_farmer_id on public.fields (farmer_id);
create index if not exists idx_bookings_farmer_id on public.bookings (farmer_id);
create index if not exists idx_jobs_operator_schedule on public.jobs (operator_id, scheduled_start desc);
create index if not exists idx_jobs_operator_status on public.jobs (operator_id, status);
create index if not exists idx_job_equipment_job_id on public.job_equipment (job_id);
create index if not exists idx_job_equipment_machine_id on public.job_equipment (machine_id);
create index if not exists idx_downtime_job_id on public.job_downtime_logs (job_id);
create index if not exists idx_fuel_job_id on public.job_fuel_logs (job_id);
create index if not exists idx_fuel_machine_id on public.job_fuel_logs (machine_id);
create index if not exists idx_revisions_job_id on public.job_work_revisions (job_id, revision_version desc);
create index if not exists idx_confirmations_job_id on public.job_confirmations (job_id, confirmed_at desc);
create index if not exists idx_breakdowns_job_id on public.machine_breakdowns (job_id);
create index if not exists idx_breakdowns_machine_id on public.machine_breakdowns (machine_id);

-- ============================================================================
-- 5. UPDATED_AT TRIGGER
-- ============================================================================
create or replace function public.set_updated_at()
returns trigger
language plpgsql
as $$
begin
  new.updated_at = now();
  return new;
end;
$$;

drop trigger if exists trg_profiles_updated_at on public.profiles;
create trigger trg_profiles_updated_at before update on public.profiles
  for each row execute function public.set_updated_at();

drop trigger if exists trg_jobs_updated_at on public.jobs;
create trigger trg_jobs_updated_at before update on public.jobs
  for each row execute function public.set_updated_at();

drop trigger if exists trg_work_logs_updated_at on public.job_work_logs;
create trigger trg_work_logs_updated_at before update on public.job_work_logs
  for each row execute function public.set_updated_at();

drop trigger if exists trg_machines_updated_at on public.machines;
create trigger trg_machines_updated_at before update on public.machines
  for each row execute function public.set_updated_at();

-- ============================================================================
-- 6. ROW LEVEL SECURITY (RLS)
-- ============================================================================
alter table public.profiles enable row level security;
alter table public.farmers enable row level security;
alter table public.fields enable row level security;
alter table public.services enable row level security;
alter table public.machines enable row level security;
alter table public.bookings enable row level security;
alter table public.jobs enable row level security;
alter table public.job_equipment enable row level security;
alter table public.job_work_logs enable row level security;
alter table public.job_downtime_logs enable row level security;
alter table public.job_fuel_logs enable row level security;
alter table public.job_work_revisions enable row level security;
alter table public.job_confirmations enable row level security;
alter table public.machine_breakdowns enable row level security;
alter table public.operator_action_requests enable row level security;

-- Helper: returns true only when caller is an active operator in public.profiles.
create or replace function public.is_active_operator()
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select exists (
    select 1
    from public.profiles p
    where p.id = (select auth.uid())
      and p.role = 'operator'
      and p.is_active = true
  );
$$;

revoke all on function public.is_active_operator() from public, anon;
grant execute on function public.is_active_operator() to authenticated;

-- Profiles: operator can read and update language preference on their own row.
create policy "profiles_select_own" on public.profiles
  for select to authenticated
  using (id = (select auth.uid()));

create policy "profiles_update_own_language" on public.profiles
  for update to authenticated
  using (id = (select auth.uid()))
  with check (id = (select auth.uid()) and role = (select p.role from public.profiles p where p.id = (select auth.uid())));

-- Services catalog: authenticated users can read.
create policy "services_select_authenticated" on public.services
  for select to authenticated
  using (true);

-- Jobs: operator can read ONLY their assigned jobs.
-- State transitions happen through validated RPCs below (no unrestricted direct update).
create policy "jobs_select_assigned_operator" on public.jobs
  for select to authenticated
  using (public.is_active_operator() and operator_id = (select auth.uid()));

-- Related farmers, fields, bookings, job_equipment, machines: readable ONLY when linked to operator's jobs.
create policy "farmers_select_for_operator_jobs" on public.farmers
  for select to authenticated
  using (
    public.is_active_operator() and exists (
      select 1 from public.jobs j
      where j.farmer_id = farmers.id and j.operator_id = (select auth.uid())
    )
  );

create policy "fields_select_for_operator_jobs" on public.fields
  for select to authenticated
  using (
    public.is_active_operator() and exists (
      select 1 from public.jobs j
      where j.field_id = fields.id and j.operator_id = (select auth.uid())
    )
  );

create policy "bookings_select_for_operator_jobs" on public.bookings
  for select to authenticated
  using (
    public.is_active_operator() and exists (
      select 1 from public.jobs j
      where j.booking_id = bookings.id and j.operator_id = (select auth.uid())
    )
  );

create policy "job_equipment_select_for_operator_jobs" on public.job_equipment
  for select to authenticated
  using (
    public.is_active_operator() and exists (
      select 1 from public.jobs j
      where j.id = job_equipment.job_id and j.operator_id = (select auth.uid())
    )
  );

create policy "machines_select_for_operator_jobs" on public.machines
  for select to authenticated
  using (
    public.is_active_operator() and exists (
      select 1
      from public.job_equipment je
      join public.jobs j on j.id = je.job_id
      where je.machine_id = machines.id and j.operator_id = (select auth.uid())
    )
  );

-- Operator output tables: SELECT scoped to operator_id = auth.uid().
-- Mutations are performed via validated, idempotent RPC functions.
create policy "work_logs_select_own" on public.job_work_logs
  for select to authenticated
  using (public.is_active_operator() and operator_id = (select auth.uid()));

create policy "downtime_logs_select_own" on public.job_downtime_logs
  for select to authenticated
  using (public.is_active_operator() and operator_id = (select auth.uid()));

create policy "fuel_logs_select_own" on public.job_fuel_logs
  for select to authenticated
  using (public.is_active_operator() and operator_id = (select auth.uid()));

create policy "revisions_select_own" on public.job_work_revisions
  for select to authenticated
  using (public.is_active_operator() and operator_id = (select auth.uid()));

create policy "confirmations_select_own" on public.job_confirmations
  for select to authenticated
  using (public.is_active_operator() and operator_id = (select auth.uid()));

create policy "breakdowns_select_own" on public.machine_breakdowns
  for select to authenticated
  using (public.is_active_operator() and operator_id = (select auth.uid()));

create policy "action_requests_select_own" on public.operator_action_requests
  for select to authenticated
  using (public.is_active_operator() and operator_id = (select auth.uid()));

-- Explicit grants for Data API exposure (RLS governs row access).
grant usage on schema public to authenticated;
grant select on public.profiles, public.farmers, public.fields, public.services,
  public.machines, public.bookings, public.jobs, public.job_equipment,
  public.job_work_logs, public.job_downtime_logs, public.job_fuel_logs,
  public.job_work_revisions, public.job_confirmations, public.machine_breakdowns,
  public.operator_action_requests to authenticated;
grant update (preferred_language) on public.profiles to authenticated;

-- ============================================================================
-- 7. ATOMIC, IDEMPOTENT OPERATOR RPC FUNCTIONS
-- ============================================================================

-- 7.1 Start Job
create or replace function public.start_job(
  p_job_id uuid,
  p_start_meter numeric,
  p_started_at timestamptz,
  p_client_request_id uuid
)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
  v_existing jsonb;
  v_job public.jobs%rowtype;
  v_primary_machine public.machines%rowtype;
  v_response jsonb;
begin
  if v_uid is null or not public.is_active_operator() then
    raise exception 'Permission denied: active operator account required.' using errcode = '42501';
  end if;

  select response_payload into v_existing
  from public.operator_action_requests
  where client_request_id = p_client_request_id and operator_id = v_uid;
  if found then
    return v_existing;
  end if;

  select * into v_job
  from public.jobs
  where id = p_job_id and operator_id = v_uid
  for update;

  if not found then
    raise exception 'Job not found or not assigned to you.' using errcode = '42501';
  end if;

  if v_job.status <> 'assigned' then
    raise exception 'Job cannot be started from status "%".', v_job.status using errcode = '22023';
  end if;

  if p_start_meter is null or p_start_meter < 0 then
    raise exception 'Start hour-meter reading must be zero or greater.' using errcode = '22023';
  end if;

  select m.* into v_primary_machine
  from public.job_equipment je
  join public.machines m on m.id = je.machine_id
  where je.job_id = p_job_id
  order by je.is_primary desc, je.created_at asc
  limit 1
  for update;

  if found and v_primary_machine.meter_unit = 'hours' and p_start_meter < v_primary_machine.last_meter_reading then
    raise exception 'Start reading (%) cannot be less than machine latest reading (%).',
      p_start_meter, v_primary_machine.last_meter_reading using errcode = '22023';
  end if;

  insert into public.job_work_logs (
    job_id, operator_id, start_meter_reading, started_at, billing_unit_snapshot
  )
  values (
    p_job_id, v_uid, round(p_start_meter, 2), coalesce(p_started_at, now()), v_job.billing_unit
  )
  on conflict (job_id) do nothing;

  update public.jobs
  set status = 'in_progress', paused_reason = null
  where id = p_job_id;

  update public.machines
  set status = 'in_use',
      last_meter_reading = greatest(last_meter_reading, round(p_start_meter, 2))
  where id = v_primary_machine.id;

  v_response := jsonb_build_object(
    'job_id', p_job_id,
    'status', 'in_progress',
    'start_meter_reading', round(p_start_meter, 2),
    'started_at', coalesce(p_started_at, now())
  );

  insert into public.operator_action_requests (client_request_id, operator_id, action_type, job_id, response_payload)
  values (p_client_request_id, v_uid, 'start_job', p_job_id, v_response)
  on conflict (client_request_id) do nothing;

  return v_response;
end;
$$;

-- 7.2 Log Downtime
create or replace function public.log_downtime(
  p_job_id uuid,
  p_machine_id uuid,
  p_reason text,
  p_duration_minutes integer,
  p_started_at timestamptz,
  p_notes text,
  p_client_request_id uuid
)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
  v_existing jsonb;
  v_job public.jobs%rowtype;
  v_id uuid;
  v_total integer;
  v_response jsonb;
begin
  if v_uid is null or not public.is_active_operator() then
    raise exception 'Permission denied: active operator account required.' using errcode = '42501';
  end if;

  select response_payload into v_existing
  from public.operator_action_requests
  where client_request_id = p_client_request_id and operator_id = v_uid;
  if found then
    return v_existing;
  end if;

  select * into v_job from public.jobs where id = p_job_id and operator_id = v_uid;
  if not found then
    raise exception 'Job not found or not assigned to you.' using errcode = '42501';
  end if;

  if v_job.status not in ('in_progress', 'paused') then
    raise exception 'Downtime can only be logged on active or paused jobs.' using errcode = '22023';
  end if;

  if p_duration_minutes is null or p_duration_minutes <= 0 then
    raise exception 'Downtime duration must be greater than zero minutes.' using errcode = '22023';
  end if;

  if p_machine_id is not null and not exists (
    select 1 from public.job_equipment je where je.job_id = p_job_id and je.machine_id = p_machine_id
  ) then
    raise exception 'Selected machine is not assigned to this job.' using errcode = '22023';
  end if;

  insert into public.job_downtime_logs (
    job_id, machine_id, operator_id, reason, duration_minutes, started_at, notes, client_request_id
  )
  values (
    p_job_id, p_machine_id, v_uid, trim(p_reason), p_duration_minutes,
    coalesce(p_started_at, now()), nullif(trim(coalesce(p_notes, '')), ''), p_client_request_id
  )
  on conflict (client_request_id) do update set reason = excluded.reason
  returning id into v_id;

  select coalesce(sum(duration_minutes), 0) into v_total
  from public.job_downtime_logs where job_id = p_job_id;

  update public.job_work_logs set total_downtime_minutes = v_total where job_id = p_job_id;

  v_response := jsonb_build_object(
    'id', v_id,
    'job_id', p_job_id,
    'total_downtime_minutes', v_total
  );

  insert into public.operator_action_requests (client_request_id, operator_id, action_type, job_id, response_payload)
  values (p_client_request_id, v_uid, 'log_downtime', p_job_id, v_response)
  on conflict (client_request_id) do nothing;

  return v_response;
end;
$$;

-- 7.3 Log Fuel Fill
create or replace function public.log_fuel_fill(
  p_job_id uuid,
  p_machine_id uuid,
  p_litres numeric,
  p_filled_at timestamptz,
  p_cost_inr numeric,
  p_note text,
  p_client_request_id uuid
)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
  v_existing jsonb;
  v_job public.jobs%rowtype;
  v_id uuid;
  v_response jsonb;
begin
  if v_uid is null or not public.is_active_operator() then
    raise exception 'Permission denied: active operator account required.' using errcode = '42501';
  end if;

  select response_payload into v_existing
  from public.operator_action_requests
  where client_request_id = p_client_request_id and operator_id = v_uid;
  if found then
    return v_existing;
  end if;

  select * into v_job from public.jobs where id = p_job_id and operator_id = v_uid;
  if not found then
    raise exception 'Job not found or not assigned to you.' using errcode = '42501';
  end if;

  if v_job.status not in ('in_progress', 'paused', 'awaiting_farmer_confirmation') then
    raise exception 'Fuel fills can only be logged on active jobs.' using errcode = '22023';
  end if;

  if p_litres is null or p_litres <= 0 then
    raise exception 'Fuel quantity must be greater than zero litres.' using errcode = '22023';
  end if;

  if p_cost_inr is not null and p_cost_inr < 0 then
    raise exception 'Fuel cost cannot be negative.' using errcode = '22023';
  end if;

  if not exists (
    select 1 from public.job_equipment je where je.job_id = p_job_id and je.machine_id = p_machine_id
  ) then
    raise exception 'Selected machine is not assigned to this job.' using errcode = '22023';
  end if;

  insert into public.job_fuel_logs (
    job_id, machine_id, operator_id, litres, filled_at, cost_inr, note, client_request_id
  )
  values (
    p_job_id, p_machine_id, v_uid, round(p_litres, 2), coalesce(p_filled_at, now()),
    case when p_cost_inr is not null then round(p_cost_inr, 2) else null end,
    nullif(trim(coalesce(p_note, '')), ''), p_client_request_id
  )
  on conflict (client_request_id) do update set litres = excluded.litres
  returning id into v_id;

  v_response := jsonb_build_object(
    'id', v_id,
    'job_id', p_job_id,
    'machine_id', p_machine_id,
    'litres', round(p_litres, 2)
  );

  insert into public.operator_action_requests (client_request_id, operator_id, action_type, job_id, response_payload)
  values (p_client_request_id, v_uid, 'log_fuel_fill', p_job_id, v_response)
  on conflict (client_request_id) do nothing;

  return v_response;
end;
$$;

-- 7.4 Submit Job Work Details for Farmer Confirmation (creates immutable revision)
create or replace function public.submit_job_for_confirmation(
  p_job_id uuid,
  p_end_meter numeric,
  p_actual_acres numeric,
  p_work_notes text,
  p_completion_photo_path text,
  p_client_request_id uuid
)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
  v_existing jsonb;
  v_job public.jobs%rowtype;
  v_work public.job_work_logs%rowtype;
  v_total_downtime integer;
  v_meter_hours numeric(10, 2);
  v_next_version integer;
  v_revision_id uuid;
  v_response jsonb;
begin
  if v_uid is null or not public.is_active_operator() then
    raise exception 'Permission denied: active operator account required.' using errcode = '42501';
  end if;

  select response_payload into v_existing
  from public.operator_action_requests
  where client_request_id = p_client_request_id and operator_id = v_uid;
  if found then
    return v_existing;
  end if;

  select * into v_job from public.jobs where id = p_job_id and operator_id = v_uid for update;
  if not found then
    raise exception 'Job not found or not assigned to you.' using errcode = '42501';
  end if;

  if v_job.status not in ('in_progress', 'awaiting_farmer_confirmation') then
    raise exception 'Job cannot be submitted from status "%".', v_job.status using errcode = '22023';
  end if;

  select * into v_work from public.job_work_logs where job_id = p_job_id for update;
  if not found then
    raise exception 'Start work record is missing for this job.' using errcode = '22023';
  end if;

  if p_end_meter is null or p_end_meter < v_work.start_meter_reading then
    raise exception 'End reading (%) cannot be less than start reading (%).',
      p_end_meter, v_work.start_meter_reading using errcode = '22023';
  end if;

  if p_actual_acres is null or p_actual_acres <= 0 then
    raise exception 'Actual acres covered must be greater than zero.' using errcode = '22023';
  end if;

  if p_completion_photo_path is null or length(trim(p_completion_photo_path)) = 0 then
    raise exception 'A completed field photo is required before submission.' using errcode = '22023';
  end if;

  select coalesce(sum(duration_minutes), 0) into v_total_downtime
  from public.job_downtime_logs where job_id = p_job_id;

  v_meter_hours := round(p_end_meter - v_work.start_meter_reading, 2);
  v_next_version := v_work.current_revision_version + 1;

  insert into public.job_work_revisions (
    job_id, revision_version, operator_id, start_meter_reading, end_meter_reading,
    meter_hours, total_downtime_minutes, actual_acres, work_notes,
    completion_photo_path, billing_unit_snapshot, client_request_id
  )
  values (
    p_job_id, v_next_version, v_uid, v_work.start_meter_reading, round(p_end_meter, 2),
    v_meter_hours, v_total_downtime, round(p_actual_acres, 2),
    nullif(trim(coalesce(p_work_notes, '')), ''), trim(p_completion_photo_path),
    v_job.billing_unit, p_client_request_id
  )
  returning id into v_revision_id;

  update public.job_work_logs
  set end_meter_reading = round(p_end_meter, 2),
      ended_at = coalesce(ended_at, now()),
      actual_acres = round(p_actual_acres, 2),
      work_notes = nullif(trim(coalesce(p_work_notes, '')), ''),
      completion_photo_path = trim(p_completion_photo_path),
      meter_hours = v_meter_hours,
      total_downtime_minutes = v_total_downtime,
      current_revision_version = v_next_version
  where job_id = p_job_id;

  update public.jobs
  set status = 'awaiting_farmer_confirmation'
  where id = p_job_id;

  update public.machines m
  set last_meter_reading = greatest(m.last_meter_reading, round(p_end_meter, 2))
  from public.job_equipment je
  where je.job_id = p_job_id and je.machine_id = m.id and je.is_primary = true;

  v_response := jsonb_build_object(
    'job_id', p_job_id,
    'status', 'awaiting_farmer_confirmation',
    'revision_id', v_revision_id,
    'revision_version', v_next_version,
    'meter_hours', v_meter_hours,
    'total_downtime_minutes', v_total_downtime,
    'actual_acres', round(p_actual_acres, 2)
  );

  insert into public.operator_action_requests (client_request_id, operator_id, action_type, job_id, response_payload)
  values (p_client_request_id, v_uid, 'submit_job_for_confirmation', p_job_id, v_response)
  on conflict (client_request_id) do nothing;

  return v_response;
end;
$$;

-- 7.5 Record Farmer Confirmation (preserves history across corrections)
create or replace function public.record_farmer_confirmation(
  p_job_id uuid,
  p_revision_id uuid,
  p_decision text,
  p_correction_note text,
  p_client_request_id uuid
)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
  v_existing jsonb;
  v_job public.jobs%rowtype;
  v_rev public.job_work_revisions%rowtype;
  v_new_status text;
  v_snapshot jsonb;
  v_confirmation_id uuid;
  v_response jsonb;
begin
  if v_uid is null or not public.is_active_operator() then
    raise exception 'Permission denied: active operator account required.' using errcode = '42501';
  end if;

  select response_payload into v_existing
  from public.operator_action_requests
  where client_request_id = p_client_request_id and operator_id = v_uid;
  if found then
    return v_existing;
  end if;

  if p_decision not in ('confirmed', 'correction_requested') then
    raise exception 'Invalid confirmation decision.' using errcode = '22023';
  end if;

  select * into v_job from public.jobs where id = p_job_id and operator_id = v_uid for update;
  if not found then
    raise exception 'Job not found or not assigned to you.' using errcode = '42501';
  end if;

  if v_job.status <> 'awaiting_farmer_confirmation' then
    raise exception 'Job is not awaiting farmer confirmation.' using errcode = '22023';
  end if;

  select * into v_rev
  from public.job_work_revisions
  where id = p_revision_id and job_id = p_job_id;
  if not found then
    raise exception 'Referenced work revision not found for this job.' using errcode = '22023';
  end if;

  v_snapshot := jsonb_build_object(
    'revision_version', v_rev.revision_version,
    'start_meter_reading', v_rev.start_meter_reading,
    'end_meter_reading', v_rev.end_meter_reading,
    'meter_hours', v_rev.meter_hours,
    'total_downtime_minutes', v_rev.total_downtime_minutes,
    'actual_acres', v_rev.actual_acres,
    'work_notes', v_rev.work_notes,
    'completion_photo_path', v_rev.completion_photo_path,
    'billing_unit', v_rev.billing_unit_snapshot
  );

  insert into public.job_confirmations (
    job_id, revision_id, revision_version, operator_id, decision,
    confirmed_by_channel, correction_note, confirmed_snapshot, client_request_id
  )
  values (
    p_job_id, v_rev.id, v_rev.revision_version, v_uid, p_decision,
    'operator_device', nullif(trim(coalesce(p_correction_note, '')), ''), v_snapshot, p_client_request_id
  )
  returning id into v_confirmation_id;

  if p_decision = 'confirmed' then
    v_new_status := 'completed';
    update public.jobs set status = v_new_status where id = p_job_id;
    update public.machines m
    set status = 'available'
    from public.job_equipment je
    where je.job_id = p_job_id and je.machine_id = m.id and m.status = 'in_use';
  else
    v_new_status := 'in_progress';
    update public.jobs set status = v_new_status where id = p_job_id;
  end if;

  v_response := jsonb_build_object(
    'confirmation_id', v_confirmation_id,
    'job_id', p_job_id,
    'revision_version', v_rev.revision_version,
    'decision', p_decision,
    'status', v_new_status
  );

  insert into public.operator_action_requests (client_request_id, operator_id, action_type, job_id, response_payload)
  values (p_client_request_id, v_uid, 'record_farmer_confirmation', p_job_id, v_response)
  on conflict (client_request_id) do nothing;

  return v_response;
end;
$$;

-- 7.6 Report Breakdown (atomic: saves report + marks machine unavailable + pauses job)
create or replace function public.report_breakdown(
  p_job_id uuid,
  p_machine_id uuid,
  p_meter_reading numeric,
  p_description text,
  p_photo_path text,
  p_can_continue boolean,
  p_client_request_id uuid
)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
  v_existing jsonb;
  v_job public.jobs%rowtype;
  v_breakdown_id uuid;
  v_job_paused boolean := not coalesce(p_can_continue, false);
  v_new_job_status text;
  v_new_machine_status text;
  v_response jsonb;
begin
  if v_uid is null or not public.is_active_operator() then
    raise exception 'Permission denied: active operator account required.' using errcode = '42501';
  end if;

  select response_payload into v_existing
  from public.operator_action_requests
  where client_request_id = p_client_request_id and operator_id = v_uid;
  if found then
    return v_existing;
  end if;

  select * into v_job from public.jobs where id = p_job_id and operator_id = v_uid for update;
  if not found then
    raise exception 'Job not found or not assigned to you.' using errcode = '42501';
  end if;

  if v_job.status not in ('assigned', 'in_progress', 'awaiting_farmer_confirmation', 'paused') then
    raise exception 'Breakdown cannot be reported on job with status "%".', v_job.status using errcode = '22023';
  end if;

  if not exists (
    select 1 from public.job_equipment je where je.job_id = p_job_id and je.machine_id = p_machine_id
  ) then
    raise exception 'Selected machine is not assigned to this job.' using errcode = '22023';
  end if;

  if p_meter_reading is null or p_meter_reading < 0 then
    raise exception 'Current meter reading must be zero or greater.' using errcode = '22023';
  end if;

  if p_description is null or length(trim(p_description)) = 0 then
    raise exception 'Issue description is required.' using errcode = '22023';
  end if;

  insert into public.machine_breakdowns (
    job_id, machine_id, operator_id, meter_reading, description,
    photo_path, can_continue, job_paused, status, client_request_id
  )
  values (
    p_job_id, p_machine_id, v_uid, round(p_meter_reading, 2), trim(p_description),
    nullif(trim(coalesce(p_photo_path, '')), ''), coalesce(p_can_continue, false),
    v_job_paused, 'reported', p_client_request_id
  )
  returning id into v_breakdown_id;

  if v_job_paused then
    v_new_job_status := 'paused';
    v_new_machine_status := 'unavailable';

    update public.machines
    set status = v_new_machine_status,
        last_meter_reading = greatest(last_meter_reading, round(p_meter_reading, 2))
    where id = p_machine_id;

    update public.jobs
    set status = v_new_job_status,
        paused_reason = trim(p_description)
    where id = p_job_id;
  else
    v_new_job_status := v_job.status;
    select status into v_new_machine_status from public.machines where id = p_machine_id;

    update public.machines
    set last_meter_reading = greatest(last_meter_reading, round(p_meter_reading, 2))
    where id = p_machine_id;
  end if;

  v_response := jsonb_build_object(
    'breakdown_id', v_breakdown_id,
    'job_id', p_job_id,
    'machine_id', p_machine_id,
    'job_paused', v_job_paused,
    'job_status', v_new_job_status,
    'machine_status', v_new_machine_status
  );

  insert into public.operator_action_requests (client_request_id, operator_id, action_type, job_id, response_payload)
  values (p_client_request_id, v_uid, 'report_breakdown', p_job_id, v_response)
  on conflict (client_request_id) do nothing;

  return v_response;
end;
$$;

-- Restrict RPC execute permissions strictly to authenticated users.
revoke all on function public.start_job(uuid, numeric, timestamptz, uuid) from public, anon;
revoke all on function public.log_downtime(uuid, uuid, text, integer, timestamptz, text, uuid) from public, anon;
revoke all on function public.log_fuel_fill(uuid, uuid, numeric, timestamptz, numeric, text, uuid) from public, anon;
revoke all on function public.submit_job_for_confirmation(uuid, numeric, numeric, text, text, uuid) from public, anon;
revoke all on function public.record_farmer_confirmation(uuid, uuid, text, text, uuid) from public, anon;
revoke all on function public.report_breakdown(uuid, uuid, numeric, text, text, boolean, uuid) from public, anon;

grant execute on function public.start_job(uuid, numeric, timestamptz, uuid) to authenticated;
grant execute on function public.log_downtime(uuid, uuid, text, integer, timestamptz, text, uuid) to authenticated;
grant execute on function public.log_fuel_fill(uuid, uuid, numeric, timestamptz, numeric, text, uuid) to authenticated;
grant execute on function public.submit_job_for_confirmation(uuid, numeric, numeric, text, text, uuid) to authenticated;
grant execute on function public.record_farmer_confirmation(uuid, uuid, text, text, uuid) to authenticated;
grant execute on function public.report_breakdown(uuid, uuid, numeric, text, text, boolean, uuid) to authenticated;

-- ============================================================================
-- 8. PRIVATE STORAGE BUCKET & SCOPED RLS FOR FIELD PHOTOS
-- ============================================================================
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values (
  'field-photos',
  'field-photos',
  false,
  10485760,
  array['image/jpeg', 'image/png', 'image/webp']
)
on conflict (id) do update set public = false;

-- Storage path format: <operator_uid>/<job_id>/<filename>
-- Upsert requires INSERT + SELECT + UPDATE policies.
create policy "field_photos_insert_own" on storage.objects
  for insert to authenticated
  with check (
    bucket_id = 'field-photos'
    and (storage.foldername(name))[1] = (select auth.uid())::text
  );

create policy "field_photos_select_own" on storage.objects
  for select to authenticated
  using (
    bucket_id = 'field-photos'
    and (storage.foldername(name))[1] = (select auth.uid())::text
  );

create policy "field_photos_update_own" on storage.objects
  for update to authenticated
  using (
    bucket_id = 'field-photos'
    and (storage.foldername(name))[1] = (select auth.uid())::text
  )
  with check (
    bucket_id = 'field-photos'
    and (storage.foldername(name))[1] = (select auth.uid())::text
  );
