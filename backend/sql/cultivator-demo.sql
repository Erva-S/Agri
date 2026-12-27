-- This one-day demo hold expires at midnight IST. Never creates farmer or job records.
create or replace function public.rental_slots(mid uuid, begins timestamptz, hours numeric, village_name text, skip_id uuid default null)
returns table(slot timestamptz,op uuid,price numeric,total numeric) language sql set search_path=public,pg_temp as $$
 select t,p.id,coalesce(r.tariff,r.hourly),round(coalesce(r.tariff,r.hourly)*hours,2)
 from rental_rates r join machines m on m.id=r.machine_id join services s on s.id=r.service_id
 cross join profiles p cross join generate_series(begins,begins+interval '7 days',interval '30 minutes') t
 cross join lateral (select t+hours*interval '1 hour' as finish, r.travel_minutes*interval '1 minute' as pad) d
 where m.id=mid and m.status='available' and (r.attachment is null or exists(select from machines where id=r.attachment and status='available')) and p.is_active and p.role='operator' and p.demo=r.demo
 and not (r.demo and m.machine_code='DEMO-cultivator' and (t at time zone 'Asia/Kolkata')::date=date '2026-12-28')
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

-- Keep crop validation for web requests. WhatsApp does not collect crop.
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
     and (d->>'area')::numeric between 0.01 and 999999 and (req.channel='whatsapp' or length(trim(d->>'crop'))>0) and length(trim(d->>'village'))>0,false)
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
    if rate_row.demo and d->>'date'='2026-12-28' and exists(select from machines where id=mid and machine_code='DEMO-cultivator') then
      -- One option per available day. Prefer the farmer's requested time.
      select coalesce(jsonb_agg(x.slot order by x.slot),'[]') into opts from (
        select distinct on ((s.slot at time zone 'Asia/Kolkata')::date) s.slot
        from rental_slots(mid,start_at,hrs,d->>'village') s
        order by (s.slot at time zone 'Asia/Kolkata')::date,
          abs(extract(epoch from (s.slot at time zone 'Asia/Kolkata')::time-(start_at at time zone 'Asia/Kolkata')::time)),s.slot
        limit 3
      ) x;
    else
      select coalesce(jsonb_agg(x.slot order by x.slot),'[]') into opts from
        (select distinct slot from rental_slots(mid,start_at,hrs,d->>'village') order by slot limit 3) x;
    end if;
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
  select id into field_key from fields where farmer_id=actor and village=d->>'village' and area_acres=ac and district=district_key and crop=coalesce(d->>'crop','') limit 1;
  if field_key is null then
   insert into fields(farmer_id,name,village,area_acres,crop,original_area,original_unit,district)
   values(actor,d->>'village',d->>'village',ac,coalesce(d->>'crop',''),(d->>'area')::numeric,d->>'unit',district_key) returning id into field_key;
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