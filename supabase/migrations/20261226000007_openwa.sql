-- Only the signed Twilio completion webhook can enqueue a welcome.
alter table public.call_registrations add column whatsapp_consent boolean not null default false;
alter table public.bookings add column whatsapp_request_id text unique;

create table public.whatsapp_events (
  event_key text primary key,
  session_id text not null,
  created_at timestamptz not null default now(),
  kind text not null check (kind in ('welcome','voice','text')),
  call_sid text,
  chat_id text,
  phone text,
  message_id text,
  input_text text,
  farmer_id uuid references public.farmers(id),
  request jsonb,
  reply text,
  audio_sent boolean not null default false,
  status text not null default 'pending'
    check(status in ('pending','processing','failed','sent','ignored','review')),
  attempts int not null default 0,
  next_attempt timestamptz not null default now(),
  last_error text,
  unique(session_id,chat_id,message_id),
  unique(call_sid)
);
alter table public.whatsapp_events enable row level security;
revoke all on public.whatsapp_events from public,anon,authenticated;
grant select,insert,update on public.whatsapp_events to service_role;
create index whatsapp_due on public.whatsapp_events(session_id,next_attempt) where status in ('pending','processing','failed');
-- Serialize conversation turns even when workers overlap. Recover expired leases.
create function public.claim_whatsapp_event(p_session text)
returns setof public.whatsapp_events language sql set search_path = pg_catalog as $$
  update public.whatsapp_events set status='processing',attempts=attempts+1,
    next_attempt=now()+interval '3 minutes'
  where event_key=(
    select e.event_key from public.whatsapp_events e
    where e.session_id=p_session and e.status in ('pending','processing','failed')
    and e.next_attempt<=now()
    and not exists (select 1 from public.whatsapp_events older
      where older.session_id=e.session_id and older.chat_id=e.chat_id
      and older.status in ('pending','processing','failed')
      and (older.created_at,older.event_key)<(e.created_at,e.event_key))
    order by e.created_at,e.event_key limit 1 for update skip locked
  ) returning *
$$;
revoke all on function public.claim_whatsapp_event(text) from public,anon,authenticated;
grant execute on function public.claim_whatsapp_event(text) to service_role;
