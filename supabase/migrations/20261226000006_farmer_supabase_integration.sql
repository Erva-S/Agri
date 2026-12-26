-- Farmer AI-call & manual sign-in, session hashes, services pricing, and app bookings.
-- Additive only (never drops or resets existing tables).

-- 1. Extend farmers for AI-call & manual sign-in
alter table public.farmers
  add column if not exists language text not null default 'en-IN',
  add column if not exists aadhaar_last4 text check (aadhaar_last4 is null or aadhaar_last4 ~ '^[0-9]{4}$'),
  add column if not exists signup_method text not null default 'staff'
    check (signup_method in ('ai_call', 'manual', 'staff')),
  add column if not exists phone_verified boolean not null default false;

create unique index if not exists farmers_verified_phone_unique
  on public.farmers (phone)
  where phone_verified = true;

-- 2. Extend services with pricing & category for Farmer app
alter table public.services
  add column if not exists category text not null default 'other',
  add column if not exists hourly_rate_inr numeric(10, 2) not null default 450,
  add column if not exists daily_rate_inr numeric(10, 2) not null default 3500,
  add column if not exists delivery_fee_inr numeric(10, 2) not null default 500;

-- 3. Scope unverified manual sessions on fields & bookings
alter table public.fields
  add column if not exists created_by_session_id uuid;

alter table public.bookings
  add column if not exists created_by_session_id uuid,
  add column if not exists payment_method text not null default 'Cash on Delivery',
  add column if not exists total_payable_inr numeric(12, 2),
  add column if not exists notes text;

create index if not exists idx_fields_created_by_session on public.fields (created_by_session_id);
create index if not exists idx_bookings_created_by_session on public.bookings (created_by_session_id);

-- 4. AI Call registrations keyed by Twilio CallSid (idempotent)
create table if not exists public.call_registrations (
  call_sid text primary key,
  phone text not null,
  name text not null,
  village text not null,
  language text not null,
  aadhaar_last4 text check (aadhaar_last4 is null or aadhaar_last4 ~ '^[0-9]{4}$'),
  farmer_id uuid references public.farmers (id) on delete set null,
  registered_utc timestamptz not null default now()
);

-- 5. Farmer sessions storing only SHA-256 token hashes with expiry
create table if not exists public.farmer_sessions (
  id uuid primary key default gen_random_uuid(),
  token_hash text not null unique,
  farmer_id uuid not null references public.farmers (id) on delete cascade,
  verified boolean not null default false,
  expires_at timestamptz not null,
  created_at timestamptz not null default now()
);

create index if not exists idx_farmer_sessions_farmer_id on public.farmer_sessions (farmer_id);
create index if not exists idx_farmer_sessions_expires_at on public.farmer_sessions (expires_at);

-- 6. Strict RLS: no anon access to any farmer data
alter table public.call_registrations enable row level security;
alter table public.farmer_sessions enable row level security;

revoke all on public.call_registrations from public, anon, authenticated;
revoke all on public.farmer_sessions from public, anon, authenticated;
revoke all on public.farmers, public.fields, public.bookings from anon;
