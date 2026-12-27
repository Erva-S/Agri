
-- Install only on the operator/mobile database.
create or replace function mobile_fleet() returns jsonb language sql stable set search_path=public,pg_temp as $$
 select jsonb_build_object('operators',(select count(*) from profiles where role='operator' and is_active),
 'items',(select jsonb_agg(jsonb_build_object('code',s.code,'count',n,'ready',ready,'rate',price,'unit',basis))
 from (select service_id,count(*) n,count(*) filter(where m.status='available' and (a.id is null or a.status='available') and not exists(select from machine_breakdowns x where x.machine_id in (m.id,a.id) and not x.can_continue and x.status<>'resolved')) ready,
 min(coalesce(tariff,hourly)) price,basis from rental_rates r join machines m on m.id=r.machine_id
 left join machines a on a.id=r.attachment group by service_id,basis) f join services s on s.id=f.service_id))
$$;
revoke all on function mobile_fleet() from public,anon,authenticated;
grant execute on function mobile_fleet() to service_role;

create or replace function mobile_allocate() returns trigger language plpgsql set search_path=public,pg_temp as $$
declare pick record; duration numeric; farm fields; svc services;
begin
 if new.status<>'requested' or new.source_channel not in ('app','whatsapp') or new.machine_id is not null then return new; end if;
 select * into strict farm from fields where id=new.field_id and farmer_id=new.farmer_id;
 select * into strict svc from services where id=new.service_id;
 duration:=extract(epoch from new.requested_slot_end-new.requested_slot_start)/3600;
 if duration<=0 or new.requested_slot_start<=now() or duration>720 then raise exception 'Invalid slot'; end if;
 perform pg_advisory_xact_lock(473890);
 if tg_op='INSERT' then new.created_at:=clock_timestamp(); end if;
 new.total_payable_inr:=null;
 if exists(select from bookings q where q.status='requested' and q.service_id=new.service_id
   and q.requested_slot_start=new.requested_slot_start and q.requested_slot_end=new.requested_slot_end
   and (q.created_at,q.id)<(new.created_at,new.id)) then return new; end if;
 select r.*,t.op,t.price into pick from rental_rates r
 cross join lateral rental_slots(r.machine_id,new.requested_slot_start,duration,farm.village) t
 where r.service_id=new.service_id and t.slot=new.requested_slot_start
 and not exists(select from machine_breakdowns x where x.machine_id=r.attachment and not x.can_continue and x.status<>'resolved')
 and (svc.code not in ('SEED_DRILL','ROTAVATOR') or exists(select from machines where id=r.attachment and category='tractor'))
 order by t.price,r.machine_id,t.op limit 1;
 if found then
  new.machine_id:=pick.machine_id; new.attachment:=pick.attachment; new.reserved_operator:=pick.op;
  new.travel_minutes:=pick.travel_minutes; new.rate:=pick.price; new.billing_unit:=pick.basis;
  new.estimate:=round(new.rate*case pick.basis when 'per_acre' then farm.area_acres when 'per_day' then ceil(duration/24) else duration end,2);
  new.total_payable_inr:=new.estimate; new.status:='pending';
 end if;
 return new;
end $$;
drop trigger if exists mobile_allocate on bookings;
create trigger mobile_allocate before insert or update of requested_slot_start on bookings for each row execute function mobile_allocate();

create or replace function mobile_primary() returns trigger language plpgsql set search_path=public,pg_temp as $$
begin
 if exists(select from jobs j join bookings b on b.id=j.booking_id where j.id=new.job_id and b.machine_id is not null and b.status='pending') then
  new.is_primary:=(select meter_unit='hours' from machines where id=new.machine_id);
 end if;
 return new;
end $$;
drop trigger if exists mobile_primary on job_equipment;
create trigger mobile_primary before insert on job_equipment for each row execute function mobile_primary();

create or replace function mobile_invoice() returns trigger language plpgsql security definer set search_path=public,pg_temp as $$
declare b bookings; rev job_work_revisions; h numeric; amount_due numeric; detail jsonb;
begin
 if new.decision<>'confirmed' then return new; end if;
 select x.* into b from bookings x join jobs j on j.booking_id=x.id where j.id=new.job_id for update of x;
 if b.rate is null then return new; end if;
 select * into strict rev from job_work_revisions where id=new.revision_id and job_id=new.job_id;
 h:=greatest(0,rev.meter_hours-rev.total_downtime_minutes/60.0);
 amount_due:=round(b.rate*case when b.billing_unit='per_acre' then rev.actual_acres else h end,2);
 detail:=jsonb_build_object('hours',round(h,3),'idle',rev.total_downtime_minutes/60.0,'actualAcres',rev.actual_acres,
 'startMeter',rev.start_meter_reading,'endMeter',rev.end_meter_reading,'gst',0,'finalAmount',amount_due,'completedAt',now(),'farmerConfirmed',true);
 update bookings set estimate=amount_due,total_payable_inr=amount_due where id=b.id;
 update jobs set work=detail where id=new.job_id;
 insert into dharti_events(kind,actor,booking,farmer,machine,worker,amount,info)
 values('invoice','operator:'||new.operator_id,b.id,b.farmer_id,b.machine_id,new.operator_id,amount_due,detail);
 return new;
end $$;
revoke all on function mobile_invoice() from public,anon,authenticated;
drop trigger if exists mobile_invoice on job_confirmations;
create trigger mobile_invoice after insert on job_confirmations for each row execute function mobile_invoice();

alter table farmers add column if not exists preferred_language text default 'hi-IN',
 add column if not exists whatsapp_consent boolean not null default false;

create or replace view mobile_waitlist with(security_invoker=true) as
 select id,booking_code,service_id,requested_slot_start,requested_slot_end,
 row_number() over(partition by service_id,requested_slot_start,requested_slot_end order by created_at,id) as position
 from bookings where status='requested';
revoke all on mobile_waitlist from public,anon,authenticated;
grant select on mobile_waitlist to service_role;

create or replace function mobile_notice() returns trigger language plpgsql security definer set search_path=public,pg_temp as $$
begin
 if new.source_channel='app' and new.status in ('pending','approved','requested','completed') then
  insert into booking_notifications(id,farmer_id,booking_id,body,reply_language)
  values('mobile-'||new.id||new.status,new.farmer_id,new.id,new.booking_code||' '||
   case new.status when 'pending' then 'अनुरोध मिला, मंज़ूरी बाकी है।' when 'approved' then 'बुकिंग पक्की है।'
   when 'requested' then 'प्रतीक्षा सूची में है।' else 'काम पूरा हुआ। बिल देखें।' end,'hi-IN') on conflict do nothing;
 end if;
 if new.status='completed' and old.status is distinct from 'completed' and exists(select from services where id=new.service_id and code='HARVESTER') then
  insert into bookings(booking_code,farmer_id,field_id,service_id,billing_unit,requested_slot_start,requested_slot_end,
    source_channel,status,created_by_session_id,notes)
  select 'SR-'||new.id,new.farmer_id,new.field_id,id,'per_acre',greatest(new.requested_slot_start,now())+interval '1 day',
    greatest(new.requested_slot_start,now())+interval '1 day 4 hours','app','requested',new.created_by_session_id,'Follow-up '||new.booking_code
  from services where code='REAPER' on conflict(booking_code) do nothing;
 end if;
 return new;
end $$;
revoke all on function mobile_notice() from public,anon,authenticated;
drop trigger if exists mobile_notice on bookings;
create trigger mobile_notice after insert or update of status on bookings for each row execute function mobile_notice();

-- Counts for a specific request, with the same schedule checks used on insert.
create or replace function mobile_capacity(service_code text,begin_at timestamptz,duration_hours numeric,place text)
returns integer language sql stable set search_path=public,pg_temp as $$
 select least(count(distinct r.machine_id),count(distinct t.op))::integer
 from rental_rates r join services s on s.id=r.service_id
 cross join lateral rental_slots(r.machine_id,begin_at,duration_hours,place) t
 where s.code=service_code and t.slot=begin_at
 and not exists(select from machine_breakdowns x where x.machine_id=r.attachment and not x.can_continue and x.status<>'resolved')
 and (s.code not in ('SEED_DRILL','ROTAVATOR') or exists(select from machines where id=r.attachment and category='tractor'))
 and not exists(select from bookings q where q.status='requested' and q.service_id=s.id and q.requested_slot_start=begin_at
 and q.requested_slot_end=begin_at+duration_hours*interval '1 hour')
$$;
revoke all on function mobile_capacity(text,timestamptz,numeric,text) from public,anon,authenticated;
grant execute on function mobile_capacity(text,timestamptz,numeric,text) to service_role;
