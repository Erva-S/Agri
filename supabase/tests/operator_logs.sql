-- Run as development DB owner after seed.sql. All fixtures roll back.
begin;
select set_config('request.jwt.claim.sub', id::text, true)
from auth.users where email = 'operator1@dhartiagri.local';

insert into public.jobs(job_code, farmer_id, field_id, service_id, operator_id,
                        scheduled_start, scheduled_end, billing_unit)
select 'TEST-LOG', farmer_id, field_id, service_id, operator_id,
       scheduled_start, scheduled_end, billing_unit from public.jobs where job_code = 'JOB-102';
insert into public.job_equipment(job_id, machine_id, is_primary)
select j.id, e.machine_id, e.is_primary from public.jobs j
cross join public.job_equipment e
where j.job_code = 'TEST-LOG' and e.job_id = '66666666-6666-6666-6666-666666666602';
select set_config('test.target', id::text, true) from public.jobs where job_code = 'TEST-LOG';

set local role authenticated;
do $$
declare
  target uuid := current_setting('test.target')::uuid;
  tractor uuid := '44444444-4444-4444-4444-444444444403';
  drill uuid := '44444444-4444-4444-4444-444444444404';
  unrelated uuid := '44444444-4444-4444-4444-444444444401';
  fuel uuid := gen_random_uuid();
  delay uuid := gen_random_uuid();
  bad numeric;
  machine uuid;
  meter numeric;
begin
  begin
    perform public.log_fuel_fill(target,tractor,12.5,now(),null,null,fuel);
    raise exception 'Accepted fill before start';
  exception when invalid_parameter_value then null;
  end;
  begin
    perform public.log_downtime(target,null,'Delay',60,now(),null,delay);
    raise exception 'Accepted downtime before start';
  exception when invalid_parameter_value then null;
  end;
  select last_meter_reading into strict meter from public.machines where id = tractor;
  perform public.start_job(target,meter,null,gen_random_uuid());
  foreach machine in array array[unrelated,drill,null] loop
    begin
      perform public.log_fuel_fill(target,machine,12.5,now(),null,null,fuel);
      raise exception 'Accepted invalid machine %', machine;
    exception when invalid_parameter_value then null;
    end;
  end loop;
  foreach bad in array array[null,0,-1,0.001,100000000,'NaN'::numeric,'Infinity'::numeric] loop
    begin
      perform public.log_fuel_fill(target,tractor,bad,now(),null,null,fuel);
      raise exception 'Accepted quantity %', bad;
    exception when invalid_parameter_value then null;
    end;
  end loop;
  begin
    perform public.log_downtime(target,unrelated,'Delay',60,now(),null,delay);
    raise exception 'Accepted unrelated downtime machine';
  exception when invalid_parameter_value then null;
  end;
  begin
    perform public.log_downtime(target,tractor,'   ',60,now(),null,delay);
    raise exception 'Accepted empty reason';
  exception when invalid_parameter_value then null;
  end;
  begin
    perform public.log_downtime(target,tractor,'Delay',0,now(),null,delay);
    raise exception 'Accepted zero minutes';
  exception when invalid_parameter_value then null;
  end;
  for attempt in 1..2 loop
    perform public.log_fuel_fill(target,tractor,12.5,now(),null,'Field fill',fuel);
    perform public.log_downtime(target,tractor,'Tractor stuck in wet soil',60,now(),null,delay);
  end loop;
  perform public.log_fuel_fill(target,tractor,12.5,now(),null,'Field fill',gen_random_uuid());
  if (select count(*) from public.job_fuel_logs where job_id=target) <> 2
    or (select count(*) from public.job_fuel_logs where job_id=target and machine_id=tractor
        and litres=12.5 and filled_at=now() and note='Field fill') <> 2
    or (select count(*) from public.job_downtime_logs where job_id=target) <> 1
    or not exists (select from public.job_work_logs where job_id=target and total_downtime_minutes=60
        and start_meter_reading=meter and meter_hours is null and end_meter_reading is null)
    then raise exception 'Incorrect entries, totals or meter mutation';
  end if;
end $$;
reset role;
select set_config('request.jwt.claim.sub', id::text, true)
from auth.users where email = 'operator2@dhartiagri.local';
set local role authenticated;
do $$
declare
  target uuid := current_setting('test.target')::uuid;
begin
  if exists (select from public.job_fuel_logs where job_id=target)
    or exists (select from public.job_downtime_logs where job_id=target)
    then raise exception 'Foreign logs visible';
  end if;
  begin
    perform public.log_fuel_fill(target,'44444444-4444-4444-4444-444444444403',12.5,now(),null,null,gen_random_uuid());
    raise exception 'Foreign diesel accepted';
  exception when insufficient_privilege then null;
  end;
  begin
    perform public.log_downtime(target,null,'Delay',60,now(),null,gen_random_uuid());
    raise exception 'Foreign downtime accepted';
  exception when insufficient_privilege then null;
  end;
end $$;
rollback;
