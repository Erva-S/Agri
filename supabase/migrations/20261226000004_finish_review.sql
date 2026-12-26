-- Keep the machine chosen by start_job. Older starts have only assignment data.
alter table public.job_work_logs add column meter_machine_id uuid references public.machines(id);
update public.job_work_logs w set meter_machine_id = (
  select m.id from public.job_equipment e join public.machines m on m.id=e.machine_id
  where e.job_id=w.job_id and m.meter_unit='hours'
  order by e.is_primary desc, m.id limit 1
);

alter table public.job_work_revisions
  add column meter_machine_id uuid references public.machines(id),
  add column started_at timestamptz,
  add column ended_at timestamptz,
  add column service_name text,
  add column service_name_hi text;

create unique index job_one_decision_per_revision on public.job_confirmations(revision_id);
create unique index job_one_confirmation on public.job_confirmations(job_id) where decision='confirmed';

-- The operator may only insert new objects. Never replace a reviewed image.
drop policy "field_photos_update_own" on storage.objects;
alter policy "field_photos_insert_own" on storage.objects with check (
  bucket_id='field-photos' and (storage.foldername(name))[1]=auth.uid()::text
  and exists (select 1 from public.jobs j where j.id::text=(storage.foldername(name))[2]
    and j.operator_id=auth.uid() and j.status in ('assigned','in_progress','awaiting_farmer_confirmation','paused'))
);
alter policy "field_photos_select_own" on storage.objects using (
  bucket_id='field-photos' and (storage.foldername(name))[1]=auth.uid()::text
  and exists (select 1 from public.jobs j where j.id::text=(storage.foldername(name))[2]
    and j.operator_id=auth.uid())
);

alter policy "revisions_select_own" on public.job_work_revisions using (
  operator_id=auth.uid() and exists (select 1 from public.jobs j where j.id=job_work_revisions.job_id and j.operator_id=auth.uid())
);
alter policy "confirmations_select_own" on public.job_confirmations using (
  operator_id=auth.uid() and exists (select 1 from public.jobs j where j.id=job_confirmations.job_id and j.operator_id=auth.uid())
);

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
    job_id, operator_id, start_meter_reading, started_at, billing_unit_snapshot, meter_machine_id
  )
  values (
    p_job_id, v_uid, p_start_meter, now(), v_job.billing_unit, v_primary_machine.id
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

drop function public.submit_job_for_confirmation(uuid,numeric,numeric,text,text,uuid);
create or replace function public.submit_job_for_confirmation(
  p_job_id uuid,
  p_end_meter numeric,
  p_actual_acres numeric,
  p_work_notes text,
  p_completion_photo_path text,
  p_client_request_id uuid,
  p_ended_at timestamptz,
  p_expected_version integer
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
  v_work public.job_work_logs%rowtype;
  v_total_downtime integer;
  v_meter_hours numeric(10, 2);
  v_next_version integer;
  v_revision_id uuid;
  v_response jsonb;
begin
  if v_uid is null or not public.is_active_operator() then
    raise exception 'Permission denied: active operator account required.' using errcode = '42501';
  end if;

  select * into v_job from public.jobs where id = p_job_id and operator_id = v_uid for update;
  if not found then
    raise exception 'Job not found or not assigned to you.' using errcode = '42501';
  end if;

  select response_payload into v_existing from public.operator_action_requests
    where client_request_id=p_client_request_id and operator_id=v_uid
      and job_id=p_job_id and action_type='submit_job_for_confirmation';
  if found then return v_existing; end if;
  if v_job.status <> 'in_progress' then
    raise exception 'Job cannot be submitted from status "%".', v_job.status using errcode = '22023';
  end if;

  select * into v_work from public.job_work_logs where job_id = p_job_id and operator_id=v_uid for update;
  if not found then
    raise exception 'Start work record is missing for this job.' using errcode = '22023';
  end if;

  if p_expected_version is distinct from v_work.current_revision_version then
    raise exception 'Work has changed. Reopen the job.' using errcode='22023';
  end if;
  if not exists (select from public.job_equipment where job_id=p_job_id
      and machine_id=v_work.meter_machine_id for share) then
    raise exception 'Original meter machine is no longer assigned.' using errcode='22023';
  end if;
  p_ended_at := coalesce(p_ended_at, v_work.ended_at, now());
  if not isfinite(p_ended_at) or p_ended_at < v_work.started_at or p_ended_at > now() + interval '1 minute' then
    raise exception 'End time must be between start and now.' using errcode='22023';
  end if;
  if p_end_meter >= 100000000 or p_end_meter <> round(p_end_meter,2)
      or p_actual_acres >= 100000000 or p_actual_acres <> round(p_actual_acres,2) then
    raise exception 'Use at most eight whole digits and two decimals.' using errcode='22023';
  end if;
  if p_end_meter is null or p_end_meter < v_work.start_meter_reading then
    raise exception 'End reading (%) cannot be less than start reading (%).',
      p_end_meter, v_work.start_meter_reading using errcode = '22023';
  end if;

  if p_actual_acres is null or p_actual_acres <= 0 then
    raise exception 'Actual acres covered must be greater than zero.' using errcode = '22023';
  end if;

  if split_part(p_completion_photo_path,'/',1) is distinct from v_uid::text
    or split_part(p_completion_photo_path,'/',2) is distinct from p_job_id::text
    or not exists (select from storage.objects where bucket_id='field-photos' and name=p_completion_photo_path) then
    raise exception 'A completed field photo is required before submission.' using errcode = '22023';
  end if;

  select coalesce(sum(duration_minutes), 0) into v_total_downtime
  from public.job_downtime_logs where job_id = p_job_id;

  v_meter_hours := round(p_end_meter - v_work.start_meter_reading, 2);
  v_next_version := v_work.current_revision_version + 1;

  insert into public.job_work_revisions (
    job_id, revision_version, operator_id, start_meter_reading, end_meter_reading,
    meter_hours, total_downtime_minutes, actual_acres, work_notes,
    completion_photo_path, billing_unit_snapshot, client_request_id,
    meter_machine_id, started_at, ended_at, service_name, service_name_hi
  )
  values (
    p_job_id, v_next_version, v_uid, v_work.start_meter_reading, round(p_end_meter, 2),
    v_meter_hours, v_total_downtime, round(p_actual_acres, 2),
    nullif(trim(coalesce(p_work_notes, '')), ''), trim(p_completion_photo_path),
    v_work.billing_unit_snapshot, p_client_request_id, v_work.meter_machine_id, v_work.started_at, p_ended_at,
    (select name from public.services where id=v_job.service_id),
    (select name_hi from public.services where id=v_job.service_id)
  )
  returning id into v_revision_id;

  update public.job_work_logs
  set end_meter_reading = round(p_end_meter, 2),
      ended_at = p_ended_at,
      actual_acres = round(p_actual_acres, 2),
      work_notes = nullif(trim(coalesce(p_work_notes, '')), ''),
      completion_photo_path = trim(p_completion_photo_path),
      meter_hours = v_meter_hours,
      total_downtime_minutes = v_total_downtime,
      current_revision_version = v_next_version
  where job_id = p_job_id;

  update public.jobs
  set status = 'awaiting_farmer_confirmation'
  where id = p_job_id;


  v_response := jsonb_build_object(
    'job_id', p_job_id,
    'status', 'awaiting_farmer_confirmation',
    'revision_id', v_revision_id,
    'revision_version', v_next_version,
    'meter_hours', v_meter_hours,
    'total_downtime_minutes', v_total_downtime,
    'actual_acres', round(p_actual_acres, 2)
  );

  insert into public.operator_action_requests (client_request_id, operator_id, action_type, job_id, response_payload)
  values (p_client_request_id, v_uid, 'submit_job_for_confirmation', p_job_id, v_response);

  return v_response;
end;
$$;

-- 7.5 Record Farmer Confirmation (preserves history across corrections)
create or replace function public.record_farmer_confirmation(
  p_job_id uuid,
  p_revision_id uuid,
  p_decision text,
  p_correction_note text,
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
  v_rev public.job_work_revisions%rowtype;
  v_new_status text;
  v_snapshot jsonb;
  v_confirmation_id uuid;
  v_response jsonb;
begin
  if v_uid is null or not public.is_active_operator() then
    raise exception 'Permission denied: active operator account required.' using errcode = '42501';
  end if;

  if p_decision is null or p_decision not in ('confirmed', 'correction_requested') then
    raise exception 'Invalid confirmation decision.' using errcode = '22023';
  end if;

  select * into v_job from public.jobs where id = p_job_id and operator_id = v_uid for update;
  if not found then
    raise exception 'Job not found or not assigned to you.' using errcode = '42501';
  end if;

  if p_decision='correction_requested' and coalesce(p_correction_note,'') !~ '[^[:space:]]' then
    raise exception 'Describe the correction.' using errcode='22023';
  end if;
  select jsonb_build_object('confirmation_id',id,'job_id',job_id,'revision_version',revision_version,
    'decision',decision,'status',v_job.status) into v_existing from public.job_confirmations
    where job_id=p_job_id and operator_id=v_uid and revision_id=p_revision_id and decision=p_decision
      and (client_request_id=p_client_request_id or decision='confirmed');
  if found then return v_existing; end if;

  if v_job.status <> 'awaiting_farmer_confirmation' then
    raise exception 'Job is not awaiting farmer confirmation.' using errcode = '22023';
  end if;

  select * into v_rev
  from public.job_work_revisions
  where id = p_revision_id and job_id = p_job_id and operator_id=v_uid
    and revision_version=(select current_revision_version from public.job_work_logs where job_id=p_job_id);
  if not found then
    raise exception 'Referenced work revision not found for this job.' using errcode = '22023';
  end if;

  v_snapshot := jsonb_build_object(
    'revision_id', v_rev.id,
    'meter_machine_id', v_rev.meter_machine_id,
    'service_name', v_rev.service_name, 'service_name_hi', v_rev.service_name_hi,
    'started_at', v_rev.started_at, 'ended_at', v_rev.ended_at, 'submitted_at', v_rev.submitted_at,
    'revision_version', v_rev.revision_version,
    'start_meter_reading', v_rev.start_meter_reading,
    'end_meter_reading', v_rev.end_meter_reading,
    'meter_hours', v_rev.meter_hours,
    'total_downtime_minutes', v_rev.total_downtime_minutes,
    'actual_acres', v_rev.actual_acres,
    'work_notes', v_rev.work_notes,
    'completion_photo_path', v_rev.completion_photo_path,
    'billing_unit', v_rev.billing_unit_snapshot
  );

  insert into public.job_confirmations (
    job_id, revision_id, revision_version, operator_id, decision,
    confirmed_by_channel, correction_note, confirmed_snapshot, client_request_id
  )
  values (
    p_job_id, v_rev.id, v_rev.revision_version, v_uid, p_decision,
    'operator_device', nullif(trim(coalesce(p_correction_note, '')), ''), v_snapshot, p_client_request_id
  )
  returning id into v_confirmation_id;

  if p_decision = 'confirmed' then
    v_new_status := 'completed';
    -- Corrections may reduce a mistyped end reading. Advance the trusted meter on approval.
    update public.machines set last_meter_reading=greatest(last_meter_reading,v_rev.end_meter_reading)
      where id=v_rev.meter_machine_id;
    update public.jobs set status = v_new_status where id = p_job_id;
    update public.machines m
    set status = 'available'
    from public.job_equipment je
    where je.job_id = p_job_id and je.machine_id = m.id and m.status = 'in_use';
  else
    v_new_status := 'in_progress';
    update public.jobs set status = v_new_status where id = p_job_id;
  end if;

  v_response := jsonb_build_object(
    'confirmation_id', v_confirmation_id,
    'job_id', p_job_id,
    'revision_version', v_rev.revision_version,
    'decision', p_decision,
    'status', v_new_status
  );

  insert into public.operator_action_requests (client_request_id, operator_id, action_type, job_id, response_payload)
  values (p_client_request_id, v_uid, 'record_farmer_confirmation', p_job_id, v_response);

  return v_response;
end;
$$;

revoke all on function public.submit_job_for_confirmation(uuid,numeric,numeric,text,text,uuid,timestamptz,integer) from public,anon;
grant execute on function public.submit_job_for_confirmation(uuid,numeric,numeric,text,text,uuid,timestamptz,integer) to authenticated;
