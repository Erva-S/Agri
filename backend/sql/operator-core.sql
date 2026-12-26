-- Shared subset from 20261226000001_operator_module.sql for registration-only installations.
-- Backend-only access until the operator module policies are installed.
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
alter table public.profiles enable row level security;
alter table public.fields enable row level security;
alter table public.services enable row level security;
alter table public.machines enable row level security;
alter table public.bookings enable row level security;
alter table public.jobs enable row level security;
alter table public.job_equipment enable row level security;
alter table public.machine_breakdowns enable row level security;
