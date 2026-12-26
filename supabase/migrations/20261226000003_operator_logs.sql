-- Keep the existing RPC signatures and unique client_request_id constraints.
-- A collision outside the authorized job/action rolls back the entire transaction.
alter policy "fuel_logs_select_own" on public.job_fuel_logs
  using (operator_id = (select auth.uid()) and exists (
    select 1 from public.jobs j where j.id = job_fuel_logs.job_id
      and j.operator_id = (select auth.uid())
  ));
alter policy "downtime_logs_select_own" on public.job_downtime_logs
  using (operator_id = (select auth.uid()) and exists (
    select 1 from public.jobs j where j.id = job_downtime_logs.job_id
      and j.operator_id = (select auth.uid())
  ));

-- 7.2 Log Downtime
create or replace function public.log_downtime(
  p_job_id uuid,
  p_machine_id uuid,
  p_reason text,
  p_duration_minutes integer,
  p_started_at timestamptz,
  p_notes text,
  p_client_request_id uuid
)
returns jsonb
language plpgsql
security definer
set search_path = pg_catalog
as $$
declare
  v_uid uuid := auth.uid();
  v_existing jsonb;
  v_job public.jobs%rowtype;
  v_id uuid;
  v_total integer;
  v_response jsonb;
begin
  if v_uid is null or not public.is_active_operator() then
    raise exception 'Permission denied: active operator account required.' using errcode = '42501';
  end if;

  -- Serialize status changes, request replays and downtime totals per assignment.
  select * into v_job from public.jobs
  where id = p_job_id and operator_id = v_uid for update;
  if not found then
    raise exception 'Job not found or not assigned to you.' using errcode = '42501';
  end if;

  if v_job.status <> 'in_progress' then
    raise exception 'Only In Progress jobs accept logs.' using errcode = '22023';
  end if;
  if p_client_request_id is null then
    raise exception 'A submission ID is required.' using errcode = '22023';
  end if;
  if p_reason is null or p_reason !~ '[^[:space:]]' then
    raise exception 'Enter a downtime reason.' using errcode = '22023';
  end if;

  if p_duration_minutes is null or p_duration_minutes <= 0 then
    raise exception 'Downtime duration must be greater than zero minutes.' using errcode = '22023';
  end if;

  if p_machine_id is not null and not exists (
    select 1 from public.job_equipment je where je.job_id = p_job_id and je.machine_id = p_machine_id for share
  ) then
    raise exception 'Selected machine is not assigned to this job.' using errcode = '22023';
  end if;

  select response_payload into v_existing
  from public.operator_action_requests
  where client_request_id = p_client_request_id and operator_id = v_uid
    and job_id = p_job_id and action_type = 'log_downtime';
  if found then
    return v_existing;
  end if;

  insert into public.job_downtime_logs (
    job_id, machine_id, operator_id, reason, duration_minutes, started_at, notes, client_request_id
  )
  values (
    p_job_id, p_machine_id, v_uid, trim(p_reason), p_duration_minutes,
    coalesce(p_started_at, now()), nullif(trim(coalesce(p_notes, '')), ''), p_client_request_id
  )
  returning id into v_id;

  select coalesce(sum(duration_minutes), 0) into v_total
  from public.job_downtime_logs where job_id = p_job_id;

  update public.job_work_logs set total_downtime_minutes = v_total where job_id = p_job_id;

  v_response := jsonb_build_object(
    'id', v_id,
    'job_id', p_job_id,
    'total_downtime_minutes', v_total
  );

  insert into public.operator_action_requests (client_request_id, operator_id, action_type, job_id, response_payload)
  values (p_client_request_id, v_uid, 'log_downtime', p_job_id, v_response);

  return v_response;
end;
$$;

-- 7.3 Log Fuel Fill
create or replace function public.log_fuel_fill(
  p_job_id uuid,
  p_machine_id uuid,
  p_litres numeric,
  p_filled_at timestamptz,
  p_cost_inr numeric,
  p_note text,
  p_client_request_id uuid
)
returns jsonb
language plpgsql
security definer
set search_path = pg_catalog
as $$
declare
  v_uid uuid := auth.uid();
  v_existing jsonb;
  v_job public.jobs%rowtype;
  v_id uuid;
  v_response jsonb;
begin
  if v_uid is null or not public.is_active_operator() then
    raise exception 'Permission denied: active operator account required.' using errcode = '42501';
  end if;

  -- Serialize status changes, request replays and downtime totals per assignment.
  select * into v_job from public.jobs
  where id = p_job_id and operator_id = v_uid for update;
  if not found then
    raise exception 'Job not found or not assigned to you.' using errcode = '42501';
  end if;

  if v_job.status <> 'in_progress' then
    raise exception 'Only In Progress jobs accept logs.' using errcode = '22023';
  end if;
  if p_client_request_id is null then
    raise exception 'A submission ID is required.' using errcode = '22023';
  end if;
  if p_filled_at is null or not isfinite(p_filled_at) then
    raise exception 'Enter the refuelling time.' using errcode = '22023';
  end if;

  if p_litres is null or p_litres <= 0 or p_litres >= 100000000
     or p_litres <> round(p_litres, 2) then
    raise exception 'Enter 0.01 to 99999999.99 litres with up to two decimal places.' using errcode = '22023';
  end if;

  if p_cost_inr is not null and (p_cost_inr < 0 or p_cost_inr >= 10000000000) then
    raise exception 'Invalid fuel cost.' using errcode = '22023';
  end if;

  if not exists (
    select 1 from public.job_equipment je
    join public.machines m on m.id = je.machine_id
    where je.job_id = p_job_id and je.machine_id = p_machine_id
      and m.category in ('tractor', 'harvester')
    for share
  ) then
    raise exception 'Select an assigned tractor or harvester for diesel.' using errcode = '22023';
  end if;

  select response_payload into v_existing
  from public.operator_action_requests
  where client_request_id = p_client_request_id and operator_id = v_uid
    and job_id = p_job_id and action_type = 'log_fuel_fill';
  if found then
    return v_existing;
  end if;

  insert into public.job_fuel_logs (
    job_id, machine_id, operator_id, litres, filled_at, cost_inr, note, client_request_id
  )
  values (
    p_job_id, p_machine_id, v_uid, round(p_litres, 2), p_filled_at,
    case when p_cost_inr is not null then round(p_cost_inr, 2) else null end,
    nullif(trim(coalesce(p_note, '')), ''), p_client_request_id
  )
  returning id into v_id;

  v_response := jsonb_build_object(
    'id', v_id,
    'job_id', p_job_id,
    'machine_id', p_machine_id,
    'litres', round(p_litres, 2)
  );

  insert into public.operator_action_requests (client_request_id, operator_id, action_type, job_id, response_payload)
  values (p_client_request_id, v_uid, 'log_fuel_fill', p_job_id, v_response);

  return v_response;
end;
$$;

