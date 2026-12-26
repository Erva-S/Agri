-- Supabase default table grants may otherwise permit self-reactivation.
revoke update on public.profiles from public, anon, authenticated;
grant update (preferred_language) on public.profiles to authenticated;

alter policy "work_logs_select_own" on public.job_work_logs
  using (operator_id = (select auth.uid()) and exists (
    select 1 from public.jobs j where j.id = job_work_logs.job_id
      and j.operator_id = (select auth.uid())
  ));

-- Keep p_started_at for existing clients. The server owns the actual start time.
create or replace function public.start_job(
  p_job_id uuid,
  p_start_meter numeric,
  p_started_at timestamptz,
  p_client_request_id uuid
)
returns jsonb
language plpgsql
security definer
set search_path = pg_catalog
as $$
declare
  v_uid uuid := auth.uid();
  v_work public.job_work_logs%rowtype;
  v_job public.jobs%rowtype;
  v_primary_machine public.machines%rowtype;
  v_response jsonb;
begin
  if v_uid is null or not public.is_active_operator() then
    raise exception 'Permission denied: active operator account required.' using errcode = '42501';
  end if;

  select * into v_job
  from public.jobs
  where id = p_job_id and operator_id = v_uid
  for update;

  if not found then
    raise exception 'Job not found or not assigned to you.' using errcode = '42501';
  end if;

  -- Serialize retries on the job, including retries with a fresh request ID.
  select * into v_work from public.job_work_logs where job_id = p_job_id;
  if found then
    if v_work.operator_id <> v_uid then
      raise exception 'Start belongs to another operator.' using errcode = '42501';
    end if;
    return jsonb_build_object('job_id', p_job_id, 'status', v_job.status,
      'start_meter_reading', v_work.start_meter_reading, 'started_at', v_work.started_at);
  end if;

  if v_job.status <> 'assigned' then
    raise exception 'Job cannot be started from status "%".', v_job.status using errcode = '22023';
  end if;

  if p_start_meter is null or p_start_meter < 0 or p_start_meter >= 100000000
     or p_start_meter <> round(p_start_meter, 2) or p_client_request_id is null then
    raise exception 'Enter 0 to 99999999.99 with at most two decimal places and supply a request ID.' using errcode = '22023';
  end if;

  select m.* into v_primary_machine
  from public.job_equipment je
  join public.machines m on m.id = je.machine_id
  where je.job_id = p_job_id and m.meter_unit = 'hours'
  order by je.is_primary desc, m.id
  limit 1
  for update;

  if not found then
    raise exception 'No hour meter assigned. Contact dispatch.' using errcode = '22023';
  end if;
  if p_start_meter < v_primary_machine.last_meter_reading then
    raise exception 'Start reading (%) cannot be less than machine latest reading (%).',
      p_start_meter, v_primary_machine.last_meter_reading using errcode = '22023';
  end if;

  insert into public.job_work_logs (
    job_id, operator_id, start_meter_reading, started_at, billing_unit_snapshot
  )
  values (
    p_job_id, v_uid, p_start_meter, now(), v_job.billing_unit
  );

  update public.jobs
  set status = 'in_progress', paused_reason = null
  where id = p_job_id;

  update public.machines
  set status = 'in_use',
      last_meter_reading = greatest(last_meter_reading, p_start_meter)
  where id = v_primary_machine.id;

  v_response := jsonb_build_object(
    'job_id', p_job_id,
    'status', 'in_progress',
    'start_meter_reading', p_start_meter,
    'started_at', now()
  );

  insert into public.operator_action_requests (client_request_id, operator_id, action_type, job_id, response_payload)
  values (p_client_request_id, v_uid, 'start_job', p_job_id, v_response);

  return v_response;
end;
$$;
