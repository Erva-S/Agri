-- Review only. Apply after the team's operator migrations, never before.
begin;
-- Refuse ambiguous legacy numbers. Resolve conflicts manually, retaining farmer IDs.
do $$ begin
 if exists(select 1 from public.farmers where phone !~ '^\+[1-9][0-9]{6,14}$') then
   raise exception 'Review non-E.164 farmer phones before migration';
 end if;
end $$;
create unique index dharti_farmer_phone on public.farmers(phone);
alter table public.farmers add constraint farmer_e164 check(phone ~ '^\+[1-9][0-9]{6,14}$'),
 add column preferred_language text check(preferred_language in ('hi-IN','en-IN','gu-IN','mr-IN')),
 add column registered_at timestamptz,
 add column registration_status text,
 add column whatsapp_consent boolean not null default false,
 add column consent_updated_at timestamptz;
alter table public.farmers enable row level security;

create table public.voice_completions(
 call_sid text primary key, farmer_id uuid references public.farmers(id),
 confirmed_at timestamptz not null
);
create table public.whatsapp_onboarding(
 farmer_id uuid primary key references public.farmers(id),
 event_id uuid unique not null default gen_random_uuid(),
 message_type text not null default 'voice',
 preferred_language text not null,
 status text not null default 'pending' check(status in ('pending','retrying','sent','failed','opted_out')),
 attempt_count int not null default 0, first_attempt_at timestamptz, last_attempt_at timestamptz,
 next_attempt_at timestamptz default now(), sent_at timestamptz, delivered_at timestamptz,
 error_code text, gateway_message_id text
);
alter table public.voice_completions enable row level security;
alter table public.whatsapp_onboarding enable row level security;
revoke all on public.voice_completions,public.whatsapp_onboarding from public,anon,authenticated;
grant select,insert,update on public.voice_completions,public.whatsapp_onboarding,public.farmers to service_role;

create function public.complete_voice(p_sid text,p_phone text,p_name text,p_village text,
 p_locale text,p_consent boolean,p_time timestamptz) returns void
language plpgsql security invoker set search_path='' as $$
declare fid uuid; fresh boolean;
begin
 if nullif(trim(p_name),'') is null or nullif(trim(p_village),'') is null or p_locale is null
    or nullif(p_sid,'') is null then raise exception 'Incomplete registration'; end if;
 insert into public.voice_completions(call_sid,confirmed_at) values(p_sid,p_time)
 on conflict do nothing;
 if not found then return; end if;
 perform pg_advisory_xact_lock(hashtextextended(p_phone,0));
 select id into fid from public.farmers where phone=p_phone for update;
 fresh := fid is null;
 if fresh then
  insert into public.farmers(full_name,phone,village,preferred_language,registered_at,registration_status,whatsapp_consent,consent_updated_at)
   values(p_name,p_phone,p_village,p_locale,p_time,'registered',p_consent,p_time) returning id into fid;
 else
  update public.farmers set full_name=p_name,village=p_village,preferred_language=p_locale,
   registered_at=coalesce(registered_at,p_time),registration_status='registered',
   whatsapp_consent=case when consent_updated_at>p_time then whatsapp_consent else p_consent end,
   consent_updated_at=greatest(consent_updated_at,p_time),updated_at=now()
   where id=fid and (registration_status is null or not exists(
    select 1 from public.voice_completions where farmer_id=fid and confirmed_at>p_time));
 end if;
 update public.voice_completions set farmer_id=fid where call_sid=p_sid;
 if fresh and p_consent then
  insert into public.whatsapp_onboarding(farmer_id,preferred_language) values(fid,p_locale);
 elsif not fresh then
  update public.whatsapp_onboarding w set preferred_language=f.preferred_language,
   status=case when f.whatsapp_consent then w.status else 'opted_out' end
   from public.farmers f where f.id=fid and w.farmer_id=fid and w.status in ('pending','retrying');
 end if;
end $$;

create function public.claim_welcome() returns setof public.whatsapp_onboarding
language sql security invoker set search_path='' as $$
 update public.whatsapp_onboarding set attempt_count=attempt_count+1,last_attempt_at=now(),first_attempt_at=coalesce(first_attempt_at,now()),
 status='retrying',next_attempt_at=now()+interval '3 minutes'
 where farmer_id=(select w.farmer_id from public.whatsapp_onboarding w
 join public.farmers f on w.farmer_id=f.id where f.whatsapp_consent
 and w.status in ('pending','retrying') and w.next_attempt_at<=now()
 order by w.next_attempt_at for update of w skip locked limit 1)
 returning *
$$;
revoke execute on function public.complete_voice(text,text,text,text,text,boolean,timestamptz),public.claim_welcome() from public,anon,authenticated;
grant execute on function public.complete_voice(text,text,text,text,text,boolean,timestamptz),public.claim_welcome() to service_role;
commit;
