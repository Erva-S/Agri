-- Dharti web operations. Run once after rental-booking and booking-reply-language.
alter table bookings drop constraint bookings_billing_unit_check, add constraint bookings_billing_unit_check check(billing_unit in ('hourly','per_acre','per_day'));
alter table jobs drop constraint jobs_billing_unit_check, add constraint jobs_billing_unit_check check(billing_unit in ('hourly','per_acre','per_day'));
alter table rental_rates add column tariff numeric(12,2) check(tariff>0), add column basis text default 'hourly' not null check(basis in ('hourly','per_acre','per_day')),add column attachment uuid;
alter table bookings add column attachment uuid;
alter table fields add column district text, add column pin text;
alter table jobs add column work jsonb not null default '{}';
create table dharti_events(
 id uuid primary key default gen_random_uuid(),kind text not null,actor text not null,
 farmer uuid references farmers,booking uuid references bookings,machine uuid references machines,
 worker uuid references profiles,amount numeric(14,2) not null default 0,info jsonb not null default '{}',
 created_at timestamptz not null default clock_timestamp()
);
create index dharti_bills on dharti_events(booking,kind);
create index dharti_people on dharti_events(farmer,kind);
create unique index dharti_one on dharti_events(booking,kind) where kind in ('issue','return','invoice');
create table dharti_photos(id uuid primary key default gen_random_uuid(),job uuid references jobs not null,image text not null);
create table dharti_limits(farmer uuid primary key references farmers,credit numeric(12,2) not null check(credit>=0));
create table dharti_units(district text primary key,bigha numeric not null check(bigha>0),vigha numeric not null check(vigha>0));
insert into dharti_units values('demo',0.625,0.59);
alter table dharti_events enable row level security;
revoke all on dharti_events from public,anon,authenticated;
grant select,insert on dharti_events to service_role;
alter table dharti_limits enable row level security;
revoke all on dharti_limits from public,anon,authenticated;
grant select,insert,update on dharti_limits to service_role;
alter table dharti_units enable row level security;
revoke all on dharti_units from public,anon,authenticated;
grant select,insert,update on dharti_units to service_role;
alter table dharti_photos enable row level security;
revoke all on dharti_photos from public,anon,authenticated;
grant select,insert on dharti_photos to service_role;
-- Demo tariffs only. Existing bookings retain the rate they accepted.
update rental_rates r set tariff=case m.category when 'tractor' then 1000 when 'rotavator' then 1000 when 'seed_drill' then 900 when 'harvester' then 2000 else 300 end,
 basis=case when m.category in ('seed_drill','harvester') then 'per_acre' when m.category='other' then 'per_day' else 'hourly' end,
 attachment=case when m.category='tractor' then (select id from machines where machine_code='DEMO-rotavator') when m.category='rotavator' then (select id from machines where machine_code='DEMO-tractor') end
 from machines m where current_setting('dharti.mobile_setup',true) is distinct from 'on' and r.machine_id=m.id and r.demo and m.machine_code in ('DEMO-tractor','DEMO-rotavator','DEMO-seed_drill','DEMO-harvester','DEMO-sprayer');
do $$
declare x record; mid uuid; sid uuid;
begin
 if current_setting('dharti.mobile_setup',true)='on' then return; end if;
 for x in select * from (values ('pump','Water pump',300,'per_day'),('reaper','Straw reaper',900,'per_acre')) as a(code,label,price,basis) loop
 insert into machines(machine_code,name,category,make_model) values('DEMO-web-'||x.code,'Demo '||x.label,'other','Demo') returning id into mid;
 insert into services(code,name,name_hi,billing_unit) values('DEMO-web-'||x.code,x.label,x.label,'hourly') returning id into sid;
 insert into rental_rates(machine_id,service_id,hourly,tariff,basis,demo) values(mid,sid,x.price,x.price,x.basis,true);
 end loop;
end $$;
create function dharti_due(b bookings) returns numeric language sql stable set search_path=public,pg_temp as $$
 select case when b.status='completed' then b.estimate-coalesce((select sum(amount) from dharti_events where booking=b.id and kind in ('payment','correction')),0) else 0 end
$$;
revoke execute on function dharti_due(bookings) from public,anon,authenticated;
grant execute on function dharti_due(bookings) to service_role;

create or replace function public.rental_slots(mid uuid, begins timestamptz, hours numeric, village_name text, skip_id uuid default null)
returns table(slot timestamptz,op uuid,price numeric,total numeric) language sql set search_path=public,pg_temp as $$
 select t,p.id,coalesce(r.tariff,r.hourly),round(coalesce(r.tariff,r.hourly)*hours,2)
 from rental_rates r join machines m on m.id=r.machine_id join services s on s.id=r.service_id
 cross join profiles p cross join generate_series(begins,begins+interval '7 days',interval '30 minutes') t
 cross join lateral (select t+hours*interval '1 hour' as finish, r.travel_minutes*interval '1 minute' as pad) d
 where m.id=mid and m.status='available' and (r.attachment is null or exists(select from machines where id=r.attachment and status='available')) and p.is_active and p.role='operator' and p.demo=r.demo
 and (cardinality(r.villages)=0 or lower(village_name)=any(r.villages))
 and not exists(select from machine_breakdowns x where x.machine_id=mid and not x.can_continue and x.status<>'resolved')
 and t>now() and hours between 0.5 and 720 and mod(hours,0.5)=0
 and (t at time zone 'Asia/Kolkata')::time>=r.opens and (r.basis='per_day' or ((finish at time zone 'Asia/Kolkata')::time<=r.closes
 and (t at time zone 'Asia/Kolkata')::date=(finish at time zone 'Asia/Kolkata')::date))
 and not exists(select from dharti_events e where kind='leave' and worker=p.id and (e.info->>'start')::timestamptz<finish and (e.info->>'end')::timestamptz>t)
 and not exists(select from bookings b where b.id is distinct from skip_id and b.status in ('pending','approved','confirmed')
   and (b.machine_id in (mid,r.attachment) or b.attachment in (mid,r.attachment) or b.reserved_operator=p.id)
   and b.requested_slot_start<finish+pad and b.requested_slot_end+coalesce(b.travel_minutes,0)*interval '1 minute'>t)
 and not exists(select from jobs j where (j.booking_id is distinct from skip_id or skip_id is null) and j.status not in ('completed','cancelled') and j.scheduled_start<finish+pad and j.scheduled_end+pad>t
   and (j.operator_id=p.id or exists(select from job_equipment je where je.job_id=j.id and je.machine_id in (mid,r.attachment))))
 order by t,p.id
$$;

create or replace function public.rental_action(action text,actor uuid,ref uuid,operator_choice uuid default null,reason text default null)
returns jsonb language plpgsql set search_path=public,pg_temp as $$
declare
 ac numeric; qty numeric; district_key text; budget numeric; req booking_requests; b bookings; d jsonb; mid uuid; start_at timestamptz; hrs numeric; picked record;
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
    not coalesce((d->>'unit') in ('Acre','Bigha','Vigha','Hectare') and (d->>'payment') in ('Cash','UPI','Khata')
     and (d->>'area')::numeric between 0.01 and 999999 and length(trim(d->>'crop'))>0 and length(trim(d->>'village'))>0,false)
    then raise exception 'Check request'; end if;
  select * into strict rate_row from rental_rates where machine_id=mid;
  district_key:=lower(coalesce(nullif(trim(d->>'district'),''),'demo'));
  select round((d->>'area')::numeric * case d->>'unit' when 'Acre' then 1 when 'Hectare' then 2.47105 when 'Bigha' then u.bigha else u.vigha end,2) into ac from dharti_units u where district=district_key;
  if ac is null or ac<=0 then raise exception 'District or area invalid'; end if;
  qty:=case rate_row.basis when 'per_acre' then ac when 'per_day' then coalesce((d->>'days')::numeric,1) else hrs end;
  if rate_row.basis='per_day' then
   if qty not between 1 and 30 or trunc(qty)<>qty then raise exception 'Invalid days'; end if;
   hrs:=qty*24;
  end if;
  d:=d||jsonb_build_object('billingUnit',rate_row.basis,'acres',ac,'district',district_key);
  update booking_requests set details=d where id=ref;
  select * into picked from rental_slots(mid,start_at,hrs,d->>'village') where slot=start_at limit 1;
  if not found then
    select coalesce(jsonb_agg(x.slot order by x.slot),'[]') into opts from
      (select distinct slot from rental_slots(mid,start_at,hrs,d->>'village') order by slot limit 3) x;
    update booking_requests set state='options',alternatives=opts,quote=null,updated_at=stamp where id=ref;
    return jsonb_build_object('alternatives',opts);
  end if;
  picked.total:=round(qty*picked.price,2);
  if d->>'payment'='Khata' then
   select credit into budget from dharti_limits where farmer=actor for update;
   if coalesce(budget,0)<picked.total+(select coalesce(sum(case when x.status='completed' then dharti_due(x) else x.estimate end),0) from bookings x where x.farmer_id=actor and x.payment_method='Khata' and x.status not in ('cancelled','rejected')) then
    return jsonb_build_object('creditDenied',true);
   end if;
  end if;
  if exists(select from booking_requests x where x.id=(
    select q.id from booking_requests q where q.state='waiting' and q.details->>'machine'=mid::text
    and ((q.details->>'date')||' '||(q.details->>'time'))::timestamp at time zone 'Asia/Kolkata'=start_at
    and q.updated_at>now()-interval '7 days' order by q.created_at,q.id limit 1
  ) and x.farmer_id<>actor) then
   update booking_requests set state='options' where id=ref;
   return jsonb_build_object('alternatives','[]'::jsonb);
  end if;
  if action='quote' or req.state<>'review' or req.updated_at<stamp-interval '15 minutes'
    or (req.quote->>'price')::numeric is distinct from picked.price or (req.quote->>'total')::numeric is distinct from picked.total then
    update booking_requests set state='review',alternatives=null,quote=jsonb_build_object('price',picked.price,'total',picked.total,'unit',rate_row.basis,'acres',ac),updated_at=stamp where id=ref;
    return jsonb_build_object('price',picked.price,'total',picked.total,'unit',rate_row.basis,'acres',ac);
  end if;
  select id into field_key from fields where farmer_id=actor and village=d->>'village' and area_acres=ac and district=district_key and crop=d->>'crop' limit 1;
  if field_key is null then
   insert into fields(farmer_id,name,village,area_acres,crop,original_area,original_unit,district)
   values(actor,d->>'village',d->>'village',ac,d->>'crop',(d->>'area')::numeric,d->>'unit',district_key) returning id into field_key;
  end if;
  update booking_requests set state='fulfilled' where state='waiting' and farmer_id=actor and details->>'machine'=mid::text;
  insert into bookings(booking_code,farmer_id,field_id,service_id,billing_unit,requested_slot_start,requested_slot_end,source_channel,status,machine_id,reserved_operator,rate,estimate,payment_method,travel_minutes,attachment)
   values('DR-'||left(ref::text,8)||right(ref::text,4),actor,field_key,rate_row.service_id,rate_row.basis,start_at,start_at+hrs*interval '1 hour',req.channel,'pending',mid,picked.op,picked.price,picked.total,d->>'payment',rate_row.travel_minutes,rate_row.attachment) returning * into b;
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
   if b.attachment is not null then insert into job_equipment(job_id,machine_id,is_primary) values(field_key,b.attachment,false); end if;
   update bookings set status='approved',reserved_operator=operator_choice,updated_at=stamp where id=ref;
 else raise exception 'Action unavailable'; end if;
 return jsonb_build_object('booked',ref);
end $$;
revoke execute on function public.rental_action(text,uuid,uuid,uuid,text),public.rental_slots(uuid,timestamptz,numeric,text,uuid) from public,anon,authenticated;
grant execute on function public.rental_action(text,uuid,uuid,uuid,text),public.rental_slots(uuid,timestamptz,numeric,text,uuid) to service_role;



-- Process the workflow and its audit entry in one transaction.
create function dharti_record(k text, who text, payload jsonb, token uuid)
returns jsonb language plpgsql set search_path=public,pg_temp as $$
declare
 b bookings; j jobs; a numeric:=coalesce((payload->>'amount')::numeric,0);
 m uuid:=(payload->>'machine')::uuid; f uuid:=(payload->>'farmer')::uuid;
 w uuid:=(payload->>'worker')::uuid; ref uuid:=(payload->>'booking')::uuid;
 h numeric; idle numeric; acres numeric; start_m numeric; end_m numeric; charge numeric;
 late int; damage numeric; ret numeric; photo uuid; prev dharti_events; original dharti_events;
begin
 if k in ('reschedule','leave','start','return','invoice','issue') then lock table bookings,jobs in share row exclusive mode; end if;
 perform pg_advisory_xact_lock(hashtext(token::text));
 if exists(select from dharti_events where id=token) then return '{"duplicate":true}'; end if;
 if ref is not null then
  select * into strict b from bookings where id=ref for update;
  m:=b.machine_id; f:=b.farmer_id; w:=b.reserved_operator;
 end if;
 if k in ('start','pause','resume','invoice','issue','return') then
  select * into strict j from jobs where booking_id=ref and status not in ('completed','cancelled') for update;
  if b.status<>'approved' then raise exception 'Invalid booking'; end if;
  if (k in ('issue','return'))<>(b.billing_unit='per_day') then raise exception 'Wrong workflow'; end if;
 end if;
 if k='credit' then
  insert into dharti_limits values(f,a) on conflict(farmer) do update set credit=excluded.credit;
 elsif k='units' then
  insert into dharti_units values(lower(trim(payload->>'district')),(payload->>'bigha')::numeric,(payload->>'vigha')::numeric)
  on conflict(district) do update set bigha=excluded.bigha,vigha=excluded.vigha;
 elsif k='payment' or k='correction' then
  if b.status is distinct from 'completed' then raise exception 'Unbilled'; end if;
  if k='correction' then
   select * into strict original from dharti_events where id=(payload->>'original')::uuid and booking=ref and kind='payment';
   if exists(select from dharti_events where kind=k and info->>'original'=original.id::text) then raise exception 'Already reversed'; end if;
   a:=-original.amount;
  elsif a<=0 or a>dharti_due(b) or payload->>'method' not in ('Cash','UPI') then raise exception 'Invalid payment'; end if;
 elsif k='issue' then
  if j.status<>'assigned' or exists(select from dharti_events x where x.machine=m and x.kind='issue' and not exists(select from dharti_events y where y.booking=x.booking and y.kind='return')) then raise exception 'Already issued'; end if;
  a:=1000;
  payload:=payload||jsonb_build_object('due',now()+(b.requested_slot_end-b.requested_slot_start));
  update jobs set status='in_progress' where id=j.id;
  update machines set status='in_use' where id=m;
 elsif k='return' then
  select * into strict prev from dharti_events where booking=ref and kind='issue';
  late:=greatest(0,ceil(extract(epoch from now()-(prev.info->>'due')::timestamptz)/86400));
  damage:=(payload->>'damage')::numeric;
  if damage is null or damage<0 or damage>1000 then raise exception 'Invalid damage'; end if;
  ret:=1000-damage;
  payload:=payload||jsonb_build_object('lateDays',late,'lateFee',late*b.rate,'refund',ret,'days',extract(epoch from b.requested_slot_end-b.requested_slot_start)/86400);
  a:=b.estimate+late*b.rate;
  update machines set status=case when damage>0 then 'maintenance' else 'available' end where id=m;
 elsif k='start' then
  start_m:=(payload->>'meter')::numeric;
  if j.status<>'assigned' or start_m is null or start_m<0 or exists(select from jobs x join bookings y on y.id=x.booking_id where x.status in ('paused','in_progress') and (y.machine_id=m or y.reserved_operator=w)) then raise exception 'Invalid start'; end if;
  payload:=jsonb_build_object('startMeter',start_m,'startedAt',now(),'idle',0);
  update jobs set status='in_progress',staff_note=payload::text,work=payload where id=j.id;
 elsif k='pause' then
  if j.status<>'in_progress' then raise exception 'Not running'; end if;
  update jobs set status='paused',paused_reason=payload->>'reason',work=work||jsonb_build_object('pausedAt',now()) where id=j.id;
 elsif k='resume' then
  if j.status<>'paused' or exists(select from machine_breakdowns where job_id=j.id and status<>'resolved') then raise exception 'Cannot resume'; end if;
  idle:=coalesce((j.work->>'idle')::numeric,0)+coalesce(extract(epoch from now()-(j.work->>'pausedAt')::timestamptz)/3600,0);
  update jobs set status='in_progress',paused_reason=null,work=(work-'pausedAt')||jsonb_build_object('idle',idle) where id=j.id;
 elsif k='invoice' then
  start_m:=coalesce((j.work->>'startMeter')::numeric,(j.staff_note::jsonb->>'startMeter')::numeric);
  end_m:=(payload->>'endMeter')::numeric; acres:=(payload->>'actualAcres')::numeric;
  idle:=coalesce((payload->>'idle')::numeric,round((j.work->>'idle')::numeric,2),0);
  h:=round(end_m-start_m-idle,2);
  if j.status<>'in_progress' or h is null or h<=0 or idle<0 or acres is null or acres<=0 or payload->>'farmerConfirmed' is distinct from 'true' or payload->>'photo' is null then raise exception 'Invalid completion'; end if;
  insert into dharti_photos(job,image) values(j.id,payload->>'photo') returning id into photo;
  payload:=(payload-'photo')||jsonb_build_object('photoId',photo,'hours',h,'idle',idle,'startMeter',start_m);
  a:=round(b.rate*case when b.billing_unit='per_acre' then acres else h end,2);
  update machines set last_meter_reading=greatest(last_meter_reading,end_m) where id=m;
 elsif k='diesel' then
  a:=round((payload->>'litres')::numeric*(payload->>'price')::numeric,2);
 elsif k='leave' then
  if (payload->>'end')::timestamptz<=(payload->>'start')::timestamptz or exists(select from bookings where reserved_operator=w and status in ('approved','pending') and requested_slot_start<(payload->>'end')::timestamptz and requested_slot_end>(payload->>'start')::timestamptz) then raise exception 'Schedule conflict'; end if;
 elsif k='service' then
  update machines set last_meter_reading=greatest(last_meter_reading,(payload->>'meter')::numeric) where id=m;
 elsif k='reschedule' then
  if b.status not in ('approved','pending') or exists(select from jobs where booking_id=ref and status<>'assigned') then raise exception 'Work started'; end if;
  if not exists(select from rental_slots(m,(payload->>'start')::timestamptz,extract(epoch from b.requested_slot_end-b.requested_slot_start)/3600,(select village from fields where id=b.field_id),ref) where op=w and slot=(payload->>'start')::timestamptz) then raise exception 'No slot'; end if;
  update bookings set requested_slot_start=(payload->>'start')::timestamptz,requested_slot_end=(payload->>'start')::timestamptz+(b.requested_slot_end-b.requested_slot_start),updated_at=now() where id=ref returning * into b;
  update jobs set scheduled_start=b.requested_slot_start,scheduled_end=b.requested_slot_end where booking_id=ref;
  insert into booking_notifications(id,farmer_id,booking_id,body) values(token::text,f,ref,b.booking_code||' • नया समय / Revised time: '||to_char(b.requested_slot_start at time zone 'Asia/Kolkata','DD Mon YYYY HH24:MI')||' IST');
 elsif k='wait' then
  update booking_requests set state='waiting',updated_at=now() where id=(payload->>'request')::uuid and farmer_id=f and state='options' and booking_id is null;
  if not found then raise exception 'Invalid request'; end if;
 elsif k='withdraw' then
  update booking_requests set state='withdrawn',updated_at=now() where id=(payload->>'request')::uuid and farmer_id=f and state='waiting';
  if not found then raise exception 'Invalid request'; end if;
 elsif k='rate' then
  update rental_rates set tariff=a,travel_minutes=(payload->>'travel')::int where machine_id=m;
  if not found then raise exception 'No machine'; end if;
 elsif k='operator' then
  if payload->>'active'='false' and exists(select from bookings where reserved_operator=w and status in ('pending','approved')) then raise exception 'Reassign first'; end if;
  update profiles set full_name=payload->>'name',phone=payload->>'phone',is_active=(payload->>'active')::boolean where id=w and role='operator';
  if not found then raise exception 'No operator'; end if;
 elsif k='farm' then
  insert into fields(farmer_id,name,village,crop,district,original_area,original_unit,pin,area_acres)
  select f,payload->>'name',payload->>'village',payload->>'crop',district,(payload->>'area')::numeric,payload->>'unit',payload->>'pin',
  round((payload->>'area')::numeric*case payload->>'unit' when 'Acre' then 1 when 'Hectare' then 2.47105 when 'Bigha' then bigha else vigha end,2)
  from dharti_units where district=payload->>'district';
  if not found then raise exception 'No district'; end if;
 end if;
 if k in ('return','invoice') then
  payload:=payload||jsonb_build_object('gst',0,'finalAmount',a,'completedAt',now());
  update bookings set estimate=a,updated_at=now() where id=ref;
  update jobs set work=payload,status='completed',staff_note=payload::text,updated_at=now() where id=j.id;
 end if;
 insert into dharti_events(id,kind,actor,booking,farmer,machine,worker,amount,info) values(token,k,who,ref,f,m,w,a,payload);
 return jsonb_build_object('amount',a,'info',payload);
end $$;
revoke execute on function dharti_record(text,text,jsonb,uuid) from public,anon,authenticated;
grant execute on function dharti_record(text,text,jsonb,uuid) to service_role;


-- A scoped queue view: callers never receive another farmer's details.
create view dharti_queue with (security_invoker=true) as
 select id,farmer_id,created_at,state,details->>'machine' machine,
 row_number() over(partition by details->>'machine',details->>'date',details->>'time' order by created_at,id) position
 from booking_requests where state='waiting' and updated_at>now()-interval '7 days' and ((details->>'date')||' '||(details->>'time'))::timestamp at time zone 'Asia/Kolkata'>now();
revoke all on dharti_queue from public,anon,authenticated;
grant select on dharti_queue to service_role;
create unique index dharti_upi on dharti_events(lower(info->>'reference')) where kind='payment' and info->>'method'='UPI';
create function dharti_add_machine(payload jsonb) returns uuid language plpgsql set search_path=public,pg_temp as $$
declare mid uuid; sid uuid;
begin
 insert into services(code,name,name_hi,billing_unit) values('WEB-'||(payload->>'code'),payload->>'name',payload->>'name','hourly') returning id into sid;
 insert into machines(machine_code,name,category,make_model) values(payload->>'code',payload->>'name',payload->>'category',payload->>'model') returning id into mid;
 insert into rental_rates(machine_id,service_id,hourly,tariff,basis,travel_minutes,demo) values(mid,sid,(payload->>'amount')::numeric,(payload->>'amount')::numeric,payload->>'basis',(payload->>'travel')::int,true);
 return mid;
end $$;
revoke execute on function dharti_add_machine(jsonb) from public,anon,authenticated;
grant execute on function dharti_add_machine(jsonb) to service_role;

-- Only new workflows qualify for reminder delivery. The gateway still checks consent.
create function dharti_reminders() returns void language plpgsql set search_path=public,pg_temp as $$
begin
 insert into booking_notifications(id,farmer_id,booking_id,body)
 select 'due-'||b.id||'-'||floor(extract(epoch from now()-e.created_at)/604800),b.farmer_id,b.id,
 b.booking_code||' • ₹'||dharti_due(b)||' '||case f.preferred_language when 'hi-IN' then 'बकाया है। कृपया भुगतान करें।' when 'gu-IN' then 'બાકી છે. કૃપા કરીને ચૂકવણી કરો.' when 'mr-IN' then 'बाकी आहेत. कृपया पैसे भरा.' else 'outstanding. Please arrange payment.' end
 from dharti_events e join bookings b on b.id=e.booking join farmers f on f.id=b.farmer_id where e.kind in ('invoice','return') and e.created_at<now()-interval '1 day' and dharti_due(b)>0 and f.whatsapp_consent on conflict do nothing;
 insert into booking_notifications(id,farmer_id,booking_id,body)
 select 'overdue-'||e.id||'-'||current_date,e.farmer,e.booking,b.booking_code||' • कृपया उपकरण वापस करें। Your tool is overdue. Please return it.'
 from dharti_events e join bookings b on b.id=e.booking where e.kind='issue' and (e.info->>'due')::timestamptz<now() and not exists(select from dharti_events x where x.booking=e.booking and x.kind='return') on conflict do nothing;
 insert into booking_notifications(id,farmer_id,body)
 select 'wait-'||q.id,q.farmer_id,'मशीन उपलब्ध है। Please reopen the booking page to confirm your available slot.'
 from dharti_queue q join booking_requests r on r.id=q.id where q.position=1 and exists(
 select from rental_slots(q.machine::uuid,((r.details->>'date')||' '||(r.details->>'time'))::timestamp at time zone 'Asia/Kolkata',coalesce((r.details->>'days')::numeric*24,(r.details->>'hours')::numeric),r.details->>'village')
 where slot=((r.details->>'date')||' '||(r.details->>'time'))::timestamp at time zone 'Asia/Kolkata') on conflict do nothing;
end $$;
revoke execute on function dharti_reminders() from public,anon,authenticated;
grant execute on function dharti_reminders() to service_role;
