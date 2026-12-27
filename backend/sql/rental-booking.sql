-- Run after the shared operator core. Do not replace existing farmer records.
alter table public.fields alter column area_acres drop not null,
 add column original_area numeric(10,2), add column original_unit text,
 add constraint field_size_known check(area_acres is not null or (original_area is not null and original_area>0 and original_unit is not null and original_unit in ('Bigha','Vigha','Hectare','Acre')));
create table public.rental_rates(
 machine_id uuid primary key references public.machines, service_id uuid not null references public.services,
 hourly numeric(10,2) not null check(hourly>0), opens time not null default '06:00', closes time not null default '20:00',
 villages text[] not null default '{}', travel_minutes int not null default 0 check(travel_minutes between 0 and 1440),
 demo boolean not null default false, check(closes>opens));
alter table public.profiles add column demo boolean not null default false;
alter table public.bookings add column machine_id uuid references public.machines,
 add column reserved_operator uuid references public.profiles,
 add column rate numeric(10,2), add column estimate numeric(12,2), add column if not exists payment_method text,
 add column decision_reason text, add column travel_minutes integer default 0;
create table public.booking_requests(
 id uuid primary key default gen_random_uuid(), farmer_id uuid not null references public.farmers,
 channel text not null check(channel in ('web','whatsapp')), details jsonb not null default '{}',
 transcript text not null default '', detected_language text, quote jsonb, alternatives jsonb,
 state text not null default 'draft', booking_id uuid unique references public.bookings,
 created_at timestamptz default now(), updated_at timestamptz default now());
create unique index booking_voice_active on public.booking_requests(farmer_id) where channel='whatsapp' and state in ('draft','options','review');
create table public.booking_notifications(
 id text primary key, farmer_id uuid not null references public.farmers, booking_id uuid references public.bookings,
 body text not null, created_at timestamptz not null default now(), next_try timestamptz default now(),
 attempts int default 0, written boolean default false, status text default 'pending', error text);
alter table public.rental_rates enable row level security;
alter table public.booking_requests enable row level security;
alter table public.booking_notifications enable row level security;
revoke all on public.rental_rates,public.booking_requests,public.booking_notifications from anon,authenticated;
grant select,insert,update on public.rental_rates,public.booking_requests,public.booking_notifications,public.fields,public.bookings,public.jobs,public.job_equipment,public.profiles,public.machines,public.services,public.machine_breakdowns to service_role;
create index booking_notifications_farmer on public.booking_notifications(farmer_id,created_at);
create index booking_times on public.bookings(machine_id,requested_slot_start);
create index booking_requests_farmer on public.booking_requests(farmer_id,created_at);

create function public.rental_slots(mid uuid, begins timestamptz, hours numeric, village_name text, skip_id uuid default null)
returns table(slot timestamptz,op uuid,price numeric,total numeric) language sql set search_path=public,pg_temp as $$
 select t,p.id,r.hourly,round(r.hourly*hours,2)
 from rental_rates r join machines m on m.id=r.machine_id join services s on s.id=r.service_id
 cross join profiles p cross join generate_series(begins,begins+interval '7 days',interval '30 minutes') t
 cross join lateral (select t+hours*interval '1 hour' as finish, r.travel_minutes*interval '1 minute' as pad) d
 where m.id=mid and m.status='available' and s.billing_unit='hourly' and p.is_active and p.role='operator' and p.demo=r.demo
 and (cardinality(r.villages)=0 or lower(village_name)=any(r.villages))
 and not exists(select from machine_breakdowns x where x.machine_id=mid and not x.can_continue and x.status<>'resolved')
 and t>now() and hours between 0.5 and 24 and mod(hours,0.5)=0
 and (t at time zone 'Asia/Kolkata')::time>=r.opens and (finish at time zone 'Asia/Kolkata')::time<=r.closes
 and (t at time zone 'Asia/Kolkata')::date=(finish at time zone 'Asia/Kolkata')::date
 and not exists(select from bookings b where b.id is distinct from skip_id and b.status in ('pending','approved','confirmed')
   and (b.machine_id=mid or b.reserved_operator=p.id)
   and b.requested_slot_start<finish+pad and b.requested_slot_end+coalesce(b.travel_minutes,0)*interval '1 minute'>t)
 and not exists(select from jobs j where (j.booking_id is distinct from skip_id or skip_id is null) and j.status not in ('completed','cancelled') and j.scheduled_start<finish+pad and j.scheduled_end+pad>t
   and (j.operator_id=p.id or exists(select from job_equipment je where je.job_id=j.id and je.machine_id=mid)))
 order by t,p.id
$$;

create function public.rental_action(action text,actor uuid,ref uuid,operator_choice uuid default null,reason text default null)
returns jsonb language plpgsql set search_path=public,pg_temp as $$
declare
 req booking_requests; b bookings; d jsonb; mid uuid; start_at timestamptz; hrs numeric; picked record;
 rate_row rental_rates; field_key uuid; opts jsonb; stamp timestamptz:=now();
begin
 -- Serialize the final recheck with all booking, assignment and inventory writes.
 lock table bookings,jobs,job_equipment in share row exclusive mode;
 lock table rental_rates,machines,profiles,machine_breakdowns in share mode;
 if action in ('quote','submit') then
  select * into strict req from booking_requests where id=ref and farmer_id=actor for update;
  if req.booking_id is not null then return jsonb_build_object('booked',req.booking_id); end if;
  if req.state not in ('draft','options','review') then raise exception 'Closed'; end if;
  d:=req.details; mid:=(d->>'machine')::uuid; hrs:=(d->>'hours')::numeric;
  start_at:=((d->>'date')||' '||(d->>'time'))::timestamp at time zone 'Asia/Kolkata';
  if start_at is null or start_at<=stamp or hrs is null or hrs not between 0.5 and 24 or mod(hrs,0.5)<>0 or
    not coalesce((d->>'unit') in ('Acre','Bigha','Vigha','Hectare') and (d->>'payment') in ('Cash','UPI')
     and (d->>'area')::numeric between 0.01 and 999999 and length(trim(d->>'crop'))>0 and length(trim(d->>'village'))>0,false)
    then raise exception 'Check request'; end if;
  select * into strict rate_row from rental_rates where machine_id=mid;
  select * into picked from rental_slots(mid,start_at,hrs,d->>'village') where slot=start_at limit 1;
  if not found then
    select coalesce(jsonb_agg(x.slot order by x.slot),'[]') into opts from
      (select distinct slot from rental_slots(mid,start_at,hrs,d->>'village') order by slot limit 3) x;
    update booking_requests set state='options',alternatives=opts,quote=null,updated_at=stamp where id=ref;
    return jsonb_build_object('alternatives',opts);
  end if;
  if action='quote' or req.state<>'review' or req.updated_at<stamp-interval '15 minutes'
    or (req.quote->>'price')::numeric is distinct from picked.price then
    update booking_requests set state='review',alternatives=null,quote=jsonb_build_object('price',picked.price,'total',picked.total),updated_at=stamp where id=ref;
    return jsonb_build_object('price',picked.price,'total',picked.total);
  end if;
  insert into fields(farmer_id,name,village,area_acres,crop,original_area,original_unit)
   values(actor,d->>'village',d->>'village',case when d->>'unit'='Acre' then (d->>'area')::numeric end,d->>'crop',(d->>'area')::numeric,d->>'unit') returning id into field_key;
  insert into bookings(booking_code,farmer_id,field_id,service_id,billing_unit,requested_slot_start,requested_slot_end,source_channel,status,machine_id,reserved_operator,rate,estimate,payment_method,travel_minutes)
   values('DR-'||left(ref::text,8)||right(ref::text,4),actor,field_key,rate_row.service_id,'hourly',start_at,start_at+hrs*interval '1 hour',req.channel,'pending',mid,picked.op,picked.price,picked.total,d->>'payment',rate_row.travel_minutes) returning * into b;
  update booking_requests set booking_id=b.id,state='submitted',updated_at=stamp where id=ref;
  return jsonb_build_object('booked',b.id);
 end if;
 select * into strict b from bookings where id=ref and machine_id is not null for update;
 if action='cancel' and b.farmer_id=actor and b.status in ('approved','pending') and b.requested_slot_start>stamp then
   if exists(select from jobs where booking_id=b.id and status<>'assigned') then raise exception 'Work started'; end if;
   update jobs set status='cancelled' where booking_id=b.id;
   update bookings set status='cancelled',updated_at=stamp where id=ref;
 elsif actor is null and b.status='pending' and action='reject' and length(trim(reason)) between 1 and 300 then
   update bookings set status='rejected',decision_reason=reason,updated_at=stamp where id=ref;
 elsif actor is null and action='approve' and b.status='pending' then
   if not exists(select from rental_slots(b.machine_id,b.requested_slot_start,extract(epoch from b.requested_slot_end-b.requested_slot_start)/3600,
     (select village from fields where id=b.field_id),ref) where slot=b.requested_slot_start and op=operator_choice) then raise exception 'Slot unavailable'; end if;
   insert into jobs(job_code,booking_id,farmer_id,field_id,service_id,operator_id,scheduled_start,scheduled_end,billing_unit)
    values('J-'||b.booking_code,ref,b.farmer_id,b.field_id,b.service_id,operator_choice,b.requested_slot_start,b.requested_slot_end,b.billing_unit) returning id into field_key;
   insert into job_equipment(job_id,machine_id) values(field_key,b.machine_id);
   update bookings set status='approved',reserved_operator=operator_choice,updated_at=stamp where id=ref;
 else raise exception 'Action unavailable'; end if;
 return jsonb_build_object('booked',ref);
end $$;
revoke execute on function public.rental_action(text,uuid,uuid,uuid,text),public.rental_slots(uuid,timestamptz,numeric,text,uuid) from public,anon,authenticated;
grant execute on function public.rental_action(text,uuid,uuid,uuid,text),public.rental_slots(uuid,timestamptz,numeric,text,uuid) to service_role;

create function public.rental_event() returns trigger language plpgsql set search_path=public,pg_temp as $$
begin
 if new.machine_id is not null and new.source_channel in ('web','whatsapp') then
  insert into booking_notifications(id,farmer_id,booking_id,body)
   values(new.id::text||':'||new.status,new.farmer_id,new.id,'') on conflict do nothing;
 end if;
 return new;
end $$;
create trigger rental_event after insert or update of status on public.bookings for each row execute function public.rental_event();
create function public.rental_finish() returns trigger language plpgsql security definer set search_path='' as $$
begin
 if new.status='completed' and old.status is distinct from new.status then
  update public.bookings set status='completed',updated_at=now() where id=new.booking_id and status='approved' and machine_id is not null;
 end if;
 return new;
end $$;
revoke execute on function public.rental_finish(),public.rental_event() from public,anon,authenticated;
create trigger rental_finish after update of status on public.jobs for each row execute function public.rental_finish();
