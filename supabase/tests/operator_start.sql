-- Run as the development database owner after seed.sql. No changes persist.
begin;
select set_config('request.jwt.claim.sub', id::text, true)
from auth.users where email = 'operator1@dhartiagri.local';

-- A fresh assignment makes this repeatable even after a manual start.
insert into public.jobs(job_code, farmer_id, field_id, service_id, operator_id,
                        scheduled_start, scheduled_end, billing_unit)
select 'TEST-START', farmer_id, field_id, service_id, operator_id,
       scheduled_start, scheduled_end, billing_unit from public.jobs where job_code = 'JOB-101';
insert into public.job_equipment(job_id, machine_id, is_primary)
select j.id, e.machine_id, e.is_primary from public.jobs j
cross join public.job_equipment e
where j.job_code = 'TEST-START' and e.job_id = '66666666-6666-6666-6666-666666666601';
update public.machines set last_meter_reading = 1245.50 where machine_code = 'TRC-01';

set local role authenticated;
do $$
declare
  target uuid;
  request_id uuid := gen_random_uuid();
  bad numeric;
  original jsonb;
begin
  select id into strict target from public.jobs where job_code = 'TEST-START';
  if exists (select from public.jobs where job_code = 'JOB-999') then
    raise exception 'Foreign assignment visible';
  end if;
  foreach bad in array array[null, -1, 1245.49, 1246.123, 100000000, 'NaN'::numeric, 'Infinity'::numeric] loop
    begin
      perform public.start_job(target, bad, null, request_id);
      raise exception 'Accepted invalid meter %', bad;
    exception when invalid_parameter_value then null;
    end;
  end loop;
  original := public.start_job(target, 1246.75, '2000-01-01', request_id);
  if public.start_job(target, 1300, null, request_id) is distinct from original
     or public.start_job(target, 1400, null, gen_random_uuid()) is distinct from original
     or (select count(*) from public.job_work_logs w join public.jobs j on j.id = w.job_id
         where j.id = target and j.status = 'in_progress' and w.start_meter_reading = 1246.75
           and w.started_at = now()) <> 1 then
    raise exception 'Start or retry failed';
  end if;
  begin
    perform public.start_job('66666666-6666-6666-6666-666666666699', 1500, null, request_id);
    raise exception 'Foreign start accepted';
  exception when insufficient_privilege then null;
  end;
end $$;
reset role;
select set_config('request.jwt.claim.sub', id::text, true)
from auth.users where email = 'operator2@dhartiagri.local';
set local role authenticated;
do $$
begin
  if not exists (select from public.jobs where job_code = 'JOB-999')
     or exists (select from public.jobs where job_code in ('JOB-101','TEST-START')) then
    raise exception 'Second operator visibility incorrect';
  end if;
  begin
    perform public.start_job('66666666-6666-6666-6666-666666666601', 1500, null, gen_random_uuid());
    raise exception 'Second operator started JOB-101';
  exception when insufficient_privilege then null;
  end;
end $$;
rollback;
