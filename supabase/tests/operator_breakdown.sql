-- Development DB owner only. All fixtures and simulated role changes roll back.
begin;
select set_config('request.jwt.claim.sub',id::text,true) from auth.users where email='operator1@dhartiagri.local';
insert into public.machines(machine_code,name,category,make_model,last_meter_reading)
 values('TEST-HRV','Test Harvester','harvester','Test',410.25);
select set_config('test.machine',id::text,true) from public.machines where machine_code='TEST-HRV';
insert into public.jobs(job_code,booking_id,farmer_id,field_id,service_id,operator_id,scheduled_start,scheduled_end,billing_unit)
select code,booking_id,farmer_id,field_id,service_id,operator_id,now()+interval '1 day',now()+interval '2 days',billing_unit
from public.jobs cross join (values ('TEST-BD'),('TEST-FUTURE')) t(code) where job_code='JOB-103';
insert into public.job_equipment(job_id,machine_id,is_primary)
select id,current_setting('test.machine')::uuid,true from public.jobs where job_code in ('TEST-BD','TEST-FUTURE');
insert into public.job_equipment(job_id,machine_id)
select id,'44444444-4444-4444-4444-444444444404' from public.jobs where job_code='TEST-BD';
select set_config('test.job',id::text,true) from public.jobs where job_code='TEST-BD';
select set_config('test.future',id::text,true) from public.jobs where job_code='TEST-FUTURE';
select set_config('test.request',gen_random_uuid()::text,true);
set local role authenticated;
do $$
declare
 j uuid:=current_setting('test.job')::uuid;
 m uuid:=current_setting('test.machine')::uuid;
 req uuid:=current_setting('test.request')::uuid;
 stop jsonb;
begin
 begin
  perform public.report_breakdown(j,m,411,'Before start',null,false,req);
  raise exception 'Unstarted report accepted';
 exception when invalid_parameter_value then null; end;
 perform public.start_job(j,410.25,null,gen_random_uuid());
 perform public.log_fuel_fill(j,m,12.5,now(),null,null,gen_random_uuid());
 perform public.log_downtime(j,m,'Rain',25,now(),null,gen_random_uuid());
 begin
  perform public.report_breakdown(j,'44444444-4444-4444-4444-444444444401',1500,'Foreign',null,false,req);
  raise exception 'Unrelated machine accepted';
 exception when invalid_parameter_value then null; end;
 begin
  perform public.report_breakdown(j,m,null,'Meter missing',null,false,req);
  raise exception 'Missing meter accepted';
 exception when invalid_parameter_value then null; end;
 begin
  perform public.report_breakdown(j,m,411,'Photo','wrong/path',false,req);
  raise exception 'Foreign photo accepted';
 exception when invalid_parameter_value then null; end;
 perform public.report_breakdown(j,'44444444-4444-4444-4444-444444444404',null,'Loose cover',null,true,gen_random_uuid());
 if not exists(select from public.jobs where id=j and status='in_progress') then raise exception 'Minor issue paused job'; end if;
 stop:=public.report_breakdown(j,m,412.5,'Belt snapped',null,false,req,'North strip',1.25);
 perform set_config('test.report',stop->>'breakdown_id',true);
 if public.report_breakdown(j,m,413,'Changed',null,false,req) is distinct from stop then raise exception 'Replay changed'; end if;
 if (select count(*) from public.machine_breakdowns where job_id=j)<>2
   or not exists(select from public.mechanic_alerts where breakdown_id=current_setting('test.report')::uuid and delivery_status='pending')
   or not exists(select from public.jobs where id=j and status='paused')
   or not exists(select from public.machines where id=m and status='unavailable')
   or not exists(select from public.job_work_logs where job_id=j and start_meter_reading=410.25 and started_at=now()
     and end_meter_reading is null and actual_acres is null and total_downtime_minutes=25)
   or not exists(select from public.job_fuel_logs where job_id=j and litres=12.5)
   or not exists(select from public.machine_breakdowns where job_id=j and meter_reading=412.5 and acres_completed=1.25)
 then raise exception 'Invalid pause or progress'; end if;
 begin
  perform public.start_job(current_setting('test.future')::uuid,420,null,gen_random_uuid());
  raise exception 'Unavailable machine started';
 exception when invalid_parameter_value then null; end;
 begin
  perform public.clear_breakdown(current_setting('test.report')::uuid,'Unauthorized');
  raise exception 'Operator cleared job';
 exception when insufficient_privilege then null; end;
 begin
  perform public.dispatch_breakdowns();
  raise exception 'Operator has staff access';
 exception when insufficient_privilege then null; end;
end $$;
reset role;
do $$
begin
 if (select count(*) from public.mechanic_alerts where payload->>'job_id'=current_setting('test.job'))<>2 or
    not exists(select from public.mechanic_alerts where breakdown_id=current_setting('test.report')::uuid
      and payload->>'issue'='Belt snapped' and payload->>'work_stopped'='true'
      and payload->'location'->>'village' is not null and payload->>'machine' like 'TEST-HRV%')
 then raise exception 'Missing or duplicate alert'; end if;
 begin
   insert into public.job_equipment(job_id,machine_id) select id,current_setting('test.machine')::uuid from public.jobs where job_code='JOB-101';
   raise exception 'Unavailable assignment accepted';
 exception when invalid_parameter_value then null; end;
end $$;
select set_config('request.jwt.claim.sub',id::text,true) from auth.users where email='operator2@dhartiagri.local';
set local role authenticated;
do $$
begin
 begin
   perform public.report_breakdown(current_setting('test.job')::uuid,current_setting('test.machine')::uuid,413,'Foreign',null,false,current_setting('test.request')::uuid);
   raise exception 'Foreign report allowed';
 exception when insufficient_privilege then null; end;
 if exists(select from public.mechanic_alerts where breakdown_id=current_setting('test.report')::uuid) then raise exception 'Foreign alert visible'; end if;
end $$;
reset role;
update public.profiles set role='staff' where id=auth.uid();
set local role authenticated;
do $$
begin
 if not exists(select from public.dispatch_breakdowns() d where d->>'id'=current_setting('test.report')
     and d->'affected_assignments'->0->>'job_code'='TEST-FUTURE' and d->'affected_assignments'->0->>'booking_id' is not null)
 then raise exception 'Missing dispatch details'; end if;
 perform public.clear_breakdown(current_setting('test.report')::uuid,'Belt replaced');
end $$;
reset role;
update public.profiles set role='operator' where id=auth.uid();
update public.jobs set operator_id=auth.uid(),scheduled_start=now()+interval '3 days',scheduled_end=now()+interval '4 days'
 where id=current_setting('test.future')::uuid;
set local role authenticated;
do $$ begin
 if not exists(select from public.jobs where id=current_setting('test.future')::uuid and scheduled_start=now()+interval '3 days')
 then raise exception 'Reassignment missing'; end if;
end $$;
reset role;
select set_config('request.jwt.claim.sub',id::text,true) from auth.users where email='operator1@dhartiagri.local';
do $$ begin
 if not exists(select from public.jobs where id=current_setting('test.job')::uuid and status='in_progress')
 then raise exception 'Clearance failed'; end if;
end $$;
update public.jobs set status='completed' where id=current_setting('test.job')::uuid;
set local role authenticated;
do $$
declare j uuid:=current_setting('test.job')::uuid; m uuid:=current_setting('test.machine')::uuid;
begin
 perform public.report_breakdown(j,m,412.5,'Belt snapped',null,false,current_setting('test.request')::uuid);
 begin
  perform public.report_breakdown(j,m,413,'Stale',null,false,gen_random_uuid());
  raise exception 'Completed job changed';
 exception when invalid_parameter_value then null; end;
 if not exists(select from public.jobs where id=j and status='completed')
    or exists(select from public.jobs where id=current_setting('test.future')::uuid)
 then raise exception 'Unexpected assignment state'; end if;
end $$;
rollback;
