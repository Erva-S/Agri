begin;
do $$
declare
 farm fields; b bookings; j jobs; st timestamptz:=((current_date+14)+time '08:00') at time zone 'Asia/Kolkata';
 code_name text; v numeric; photo text; revision uuid; result jsonb;
begin
 select * into strict farm from fields where area_acres>0 limit 1;
 perform dharti_record('missed','admin:test','{"phone":"9999999999","reason":"callback"}',gen_random_uuid());
 assert exists(select from mobile_attention where kind='callback' and contact='9999999999');
 perform dharti_record('part','mechanic:test','{"name":"belt","quantity":0,"minimum":2,"amount":0}',gen_random_uuid());
 assert exists(select from mobile_attention where kind='stock' and ref='belt' and detail='Reorder');
 perform dharti_group(jsonb_build_object('machine',(select machine_id from rental_rates r join services s on s.id=r.service_id where code='SEED_DRILL' limit 1),
 'village',farm.village,'crop','Soybean','amount',800,'families',jsonb_build_array(jsonb_build_object('phone',(select phone from farmers where id=farm.farmer_id),'area',3,'date',current_date+30,'time','10:00','hours',2))),gen_random_uuid(),'admin:test');
 assert exists(select from bookings where farmer_id=farm.farmer_id and rate=800 and estimate=2400);
 foreach code_name in array array['SEED_DRILL','BATTERY','ROTAVATOR','HARVESTER'] loop
 insert into bookings(booking_code,farmer_id,field_id,service_id,billing_unit,requested_slot_start,requested_slot_end,source_channel,status)
 select 'QA-'||code,farm.farmer_id,farm.id,id,billing_unit,st,st+case when code='BATTERY' then interval '24 hours' else interval '4 hours' end,'app','requested'
 from services where code=code_name returning * into strict b;
 assert b.status='pending';
 perform rental_action('approve',null,b.id,b.reserved_operator);
 select * into strict j from jobs where booking_id=b.id;
 if code_name='SEED_DRILL' then
  assert (select count(*) from job_equipment where job_id=j.id)=2;
  assert not exists(select from rental_slots(b.attachment,st,4,farm.village) where slot=st);
  assert b.estimate=900*farm.area_acres;
  assert not exists(select from rental_slots(b.attachment,st+interval '4 hours',1,farm.village) where slot=st+interval '4 hours');
  perform dharti_record('reschedule','admin:test',jsonb_build_object('booking',b.id,'start',st+interval '1 day','reason','rain'),gen_random_uuid());
  assert exists(select from jobs where id=j.id and scheduled_start=st+interval '1 day');
  perform dharti_record('leave','admin:test',jsonb_build_object('worker',b.reserved_operator,'start',st,'end',st+interval '6 hours'),gen_random_uuid());
  assert not exists(select from rental_slots(b.attachment,st,1,farm.village) where slot=st and op=b.reserved_operator);
 elsif code_name='BATTERY' then
  perform dharti_record('issue','operator:test',jsonb_build_object('booking',b.id,'condition','good'),gen_random_uuid());
  update dharti_events set info=info||jsonb_build_object('due',now()-interval '3 days') where booking=b.id and kind='issue';
  assert exists(select from mobile_attention where kind='tool' and detail like 'OVERDUE%');
  result:=dharti_record('return','operator:test',jsonb_build_object('booking',b.id,'condition','cracked','damage',250),gen_random_uuid());
  assert result#>>'{info,refund}'='750' and (result#>>'{info,lateFee}')::numeric=900;
  perform dharti_record('payment','operator:test',jsonb_build_object('booking',b.id,'method','Cash','amount',100),gen_random_uuid());
  perform dharti_record('payment','operator:test',jsonb_build_object('booking',b.id,'method','UPI','amount',200),gen_random_uuid());
  assert (select dharti_due(x) from bookings x where id=b.id)=900;
 elsif code_name='ROTAVATOR' then
  perform set_config('request.jwt.claim.sub',j.operator_id::text,true);
  select last_meter_reading into strict v from machines where id=b.attachment;
  perform start_job(j.id,v,null,gen_random_uuid());
  update job_work_logs set started_at=now()-interval '4 hours' where job_id=j.id;
  perform log_fuel_fill(j.id,b.attachment,15,now(),1450,null,gen_random_uuid());
  assert exists(select from job_fuel_logs where job_id=j.id and machine_id=b.attachment and litres=15);
  perform log_downtime(j.id,null,'wet soil',60,now(),null,gen_random_uuid());
  photo:=j.operator_id||'/'||j.id||'/test.jpg';
  insert into storage.objects(bucket_id,name) values ('field-photos',photo);
  perform submit_job_for_confirmation(j.id,v+3,4,null,photo,gen_random_uuid(),now(),0);
  select id into strict revision from job_work_revisions where job_id=j.id;
  perform record_farmer_confirmation(j.id,revision,'confirmed',null,gen_random_uuid());
  assert (select estimate from bookings where id=b.id)=2000;
  assert exists(select from mobile_report(now()-interval '1 day',now()+interval '1 day') where metric='income INR' and value>=2000);
 elsif code_name='HARVESTER' then
  perform dharti_record('service','mechanic:test',jsonb_build_object('machine',b.machine_id,'meter',1000,'interval',100,'amount',2300),gen_random_uuid());
  update machines set last_meter_reading=1180 where id=b.machine_id;
  assert exists(select from mobile_attention where kind='service' and detail like '-80.%');
  perform dharti_record('subsidy','admin:test',jsonb_build_object('machine',b.machine_id,'amount',100000,'status','filed','reference','QA'),gen_random_uuid());
  assert exists(select from mobile_attention where kind='subsidy' and detail like '40000.%');
  update jobs set status='completed' where id=j.id;
  select * into strict b from bookings where booking_code='SR-'||b.id and field_id=farm.id;
  assert b.status='pending';
  perform rental_action('approve',null,b.id,b.reserved_operator);
  select * into strict j from jobs where booking_id=b.id;
  perform set_config('request.jwt.claim.sub',j.operator_id::text,true);
  select last_meter_reading into strict v from machines where id=b.machine_id;
  perform start_job(j.id,v,null,gen_random_uuid());
  assert exists(select from job_work_logs where job_id=j.id and meter_machine_id=b.machine_id);

 end if;
 raise notice '% passed',code_name;
 st:=st+interval '2 days';
 end loop;
 for i in 1..7 loop
  insert into bookings(booking_code,farmer_id,field_id,service_id,billing_unit,requested_slot_start,requested_slot_end,source_channel,status)
  select 'QA-SD-'||i,farm.farmer_id,farm.id,id,billing_unit,st,st+interval '2 hours','app','requested' from services where code='SEED_DRILL';
 end loop;
 assert (select count(distinct attachment) from bookings where booking_code like 'QA-SD-%' and status='pending')=5;
 assert (select count(distinct reserved_operator) from bookings where booking_code like 'QA-SD-%' and status='pending')=5;
 assert (select count(*) from mobile_waitlist where booking_code like 'QA-SD-%')=2;
 assert (select position from mobile_waitlist where booking_code='QA-SD-6')=1;
 update bookings set status='cancelled' where booking_code='QA-SD-1';
 update bookings set requested_slot_start=requested_slot_start where booking_code='QA-SD-7';
 assert (select status from bookings where booking_code='QA-SD-7')='requested';
 update bookings set requested_slot_start=requested_slot_start where booking_code='QA-SD-6';
 assert (select status from bookings where booking_code='QA-SD-6')='pending';
 perform dharti_reminders();
end $$;
rollback;
