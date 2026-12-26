-- Disposable local verification after WA_LOCAL_TEST=1. Simulates staff, not availability.
begin;
select set_config('request.jwt.claim.sub',id::text,true) from auth.users where email='operator1@dhartiagri.local';
insert into public.jobs(job_code,booking_id,farmer_id,field_id,service_id,operator_id,scheduled_start,scheduled_end,billing_unit)
select 'TEST-WA',b.id,b.farmer_id,b.field_id,b.service_id,auth.uid(),b.requested_slot_start,b.requested_slot_end,b.billing_unit
from public.bookings b join public.services s on s.id=b.service_id
where b.source_channel='whatsapp' and b.status='requested' and s.code='SEED_DRILL'
order by b.created_at desc limit 1;
insert into public.job_equipment(job_id,machine_id,is_primary,role_label)
select target.id,e.machine_id,e.is_primary,e.role_label from public.jobs target
cross join public.jobs seed join public.job_equipment e on e.job_id=seed.id
where seed.job_code='JOB-102' and target.job_code='TEST-WA';
set local role authenticated;
do $$
begin
  if (select count(*) from public.jobs j join public.job_equipment e on j.id=e.job_id
      where j.job_code='TEST-WA' and j.status='assigned' and j.billing_unit='per_acre')<>2
  then raise exception 'Incomplete operator handoff'; end if;
end $$;
reset role;
select set_config('request.jwt.claim.sub',id::text,true) from auth.users where email='operator2@dhartiagri.local';
set local role authenticated;
do $$
begin
  if exists(select from public.jobs where job_code='TEST-WA') then raise exception 'Foreign job visible'; end if;
end $$;
rollback;
