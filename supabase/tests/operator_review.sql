-- Development only, run as database owner after seed. Storage metadata is
-- transaction-local fixture data. No Storage API blobs are created or removed.
begin;
select set_config('request.jwt.claim.sub',id::text,true) from auth.users where email='operator1@dhartiagri.local';
insert into public.jobs(job_code,farmer_id,field_id,service_id,operator_id,scheduled_start,scheduled_end,billing_unit)
select 'TEST-REVIEW',farmer_id,field_id,service_id,operator_id,scheduled_start,scheduled_end,billing_unit
from public.jobs where job_code='JOB-102';
select set_config('test.job',id::text,true) from public.jobs where job_code='TEST-REVIEW';
insert into public.job_equipment(job_id,machine_id,is_primary)
select current_setting('test.job')::uuid,machine_id,is_primary from public.job_equipment
where job_id='66666666-6666-6666-6666-666666666602';
select set_config('test.photo',auth.uid()::text||'/'||current_setting('test.job')||'/test.jpg',true);
insert into storage.objects(bucket_id,name) values ('field-photos',current_setting('test.photo'));
set local role authenticated;
do $$
declare
  j uuid := current_setting('test.job')::uuid;
  meter numeric;
begin
  select last_meter_reading into strict meter from public.machines where machine_code='TRC-02';
  perform public.start_job(j,meter,null,gen_random_uuid());
end $$;
reset role;
-- Simulate four elapsed hours. Engine hours and downtime must remain independent.
update public.job_work_logs set started_at=now()-interval '4 hours' where job_id=current_setting('test.job')::uuid;
set local role authenticated;
do $$
declare
  j uuid := current_setting('test.job')::uuid;
  photo text := current_setting('test.photo');
  meter numeric;
  bad numeric;
  req uuid := gen_random_uuid();
  v1 uuid;
  v2 uuid;
begin
  select start_meter_reading into strict meter from public.job_work_logs where job_id=j;
  perform public.log_downtime(j,null,'Wet soil',60,now(),null,gen_random_uuid());
  foreach bad in array array[meter-1,'NaN'::numeric,'Infinity'::numeric,meter+0.001] loop
    begin
      perform public.submit_job_for_confirmation(j,bad,4,null,photo,req,now(),0);
      raise exception 'Invalid meter accepted';
    exception when invalid_parameter_value then null;
    end;
  end loop;
  foreach bad in array array[0,-1,0.001,'NaN'::numeric] loop
    begin
      perform public.submit_job_for_confirmation(j,meter+2,bad,null,photo,req,now(),0);
      raise exception 'Invalid acres accepted';
    exception when invalid_parameter_value then null;
    end;
  end loop;
  begin
    perform public.submit_job_for_confirmation(j,meter+2,4,null,photo||'missing',req,now(),0);
    raise exception 'Missing photo accepted';
  exception when invalid_parameter_value then null;
  end;
  v1 := (public.submit_job_for_confirmation(j,meter+2.25,4.5,'First',photo,req,now(),0)->>'revision_id')::uuid;
  perform public.submit_job_for_confirmation(j,meter+2.25,4.5,'First',photo,req,now(),0);
  begin
    perform public.submit_job_for_confirmation(j,meter+2,4,null,photo,gen_random_uuid(),now(),1);
    raise exception 'Pending details replaced';
  exception when invalid_parameter_value then null;
  end;
  perform public.record_farmer_confirmation(j,v1,'correction_requested','Correct acreage',gen_random_uuid());
  v2 := (public.submit_job_for_confirmation(j,meter+2.25,4.25,'Revised',photo,gen_random_uuid(),null,1)->>'revision_id')::uuid;
  perform set_config('test.revision',v2::text,true);
  begin
    perform public.record_farmer_confirmation(j,v1,'confirmed',null,gen_random_uuid());
    raise exception 'Stale approval accepted';
  exception when invalid_parameter_value then null;
  end;
end $$;
reset role;
select set_config('request.jwt.claim.sub',id::text,true) from auth.users where email='operator2@dhartiagri.local';
set local role authenticated;
do $$
declare j uuid := current_setting('test.job')::uuid;
begin
  begin
    perform public.submit_job_for_confirmation(j,999,4,null,current_setting('test.photo'),gen_random_uuid(),null,2);
    raise exception 'Foreign submission allowed';
  exception when insufficient_privilege then null;
  end;
  begin
    perform public.record_farmer_confirmation(j,current_setting('test.revision')::uuid,'confirmed',null,gen_random_uuid());
    raise exception 'Foreign confirmation allowed';
  exception when insufficient_privilege then null;
  end;
end $$;
reset role;
select set_config('request.jwt.claim.sub',id::text,true) from auth.users where email='operator1@dhartiagri.local';
set local role authenticated;
do $$
declare
  j uuid := current_setting('test.job')::uuid;
  rev uuid := current_setting('test.revision')::uuid;
begin
  for i in 1..2 loop
    perform public.record_farmer_confirmation(j,rev,'confirmed',null,gen_random_uuid());
  end loop;
  if (select count(*) from public.job_confirmations where job_id=j)<>2
    or (select count(*) from public.job_work_revisions where job_id=j)<>2
    or not exists(select from public.job_work_logs where job_id=j and operator_elapsed_seconds=14400
      and meter_hours=2.25 and total_downtime_minutes=60)
    or not exists(select from public.jobs where id=j and status='completed')
    or not exists(select from public.job_confirmations where job_id=j and revision_id=rev
      and confirmed_by_channel='operator_device' and decision='confirmed' and confirmed_at is not null
      and confirmed_snapshot->>'billing_unit'='per_acre'
      and (confirmed_snapshot->>'actual_acres')::numeric=4.25
      and (confirmed_snapshot->>'meter_hours')::numeric=2.25
      and (confirmed_snapshot->>'total_downtime_minutes')::integer=60)
    then raise exception 'Invalid confirmation history';
  end if;
  begin
    perform public.submit_job_for_confirmation(j,999,4,null,current_setting('test.photo'),gen_random_uuid(),null,2);
    raise exception 'Completed work changed';
  exception when invalid_parameter_value then null;
  end;
end $$;
rollback;
