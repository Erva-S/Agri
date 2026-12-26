-- Gross clock time on the assignment. No deductions or wage policy.
alter table public.job_work_logs add column operator_elapsed_seconds bigint
  generated always as (floor(extract(epoch from (ended_at - started_at)))::bigint) stored;

-- Breakdown progress is an observation, never a final acreage or billing edit.
alter table public.machine_breakdowns
  alter column meter_reading drop not null,
  add column progress_notes text,
  add column acres_completed numeric(10,2) check (acres_completed >= 0),
  add column machine_label text;

alter policy "breakdowns_select_own" on public.machine_breakdowns using (
  operator_id = auth.uid() and exists (
    select from public.jobs j where j.id = machine_breakdowns.job_id and j.operator_id = auth.uid()
  )
);

-- One immutable notification payload per submission. Only a server worker
-- may claim the row or record whether the mechanic endpoint accepted it.
create table public.mechanic_alerts (
  breakdown_id uuid primary key references public.machine_breakdowns(id) on delete restrict,
  payload jsonb not null,
  delivery_status text not null default 'pending'
    check (delivery_status in ('pending','sending','failed','accepted')),
  attempts integer not null default 0,
  next_attempt_at timestamptz not null default now(),
  accepted_at timestamptz,
  created_at timestamptz not null default now()
);
create index mechanic_alerts_queue on public.mechanic_alerts(next_attempt_at)
  where delivery_status <> 'accepted';
alter table public.mechanic_alerts enable row level security;
revoke all on public.mechanic_alerts from public,anon,authenticated;
grant select (breakdown_id,delivery_status,accepted_at) on public.mechanic_alerts to authenticated;
grant select,update on public.mechanic_alerts to service_role;
create policy alert_owner on public.mechanic_alerts for select to authenticated
  using (exists (select from public.machine_breakdowns b where b.id = breakdown_id));

-- Lock the machine when linking new equipment. Existing assignments remain
-- visible to dispatch but cannot start until repaired or replaced.
create function public.check_equipment_available() returns trigger
language plpgsql security definer set search_path = pg_catalog as $$
declare
  m record;
  target uuid;
begin
  if tg_table_name='jobs' then target:=new.id; else target:=new.job_id; end if;
  for m in
    select a.machine_code,a.status from public.machines a
    join public.job_equipment e on e.machine_id=a.id
    where e.job_id=target
    order by a.id for share of a
  loop
    if m.status in ('unavailable','maintenance') then
      raise exception 'Machine % is unavailable. Contact dispatch.',m.machine_code using errcode='22023';
    end if;
  end loop;
  return new;
end $$;

create trigger block_unavailable_assignment after insert or update of job_id,machine_id
  on public.job_equipment for each row execute function public.check_equipment_available();
create trigger block_unavailable_start before update of status on public.jobs
  for each row when (new.status='in_progress' and old.status in ('assigned','paused'))
  execute function public.check_equipment_available();

drop function public.report_breakdown(uuid,uuid,numeric,text,text,boolean,uuid);
create function public.report_breakdown(
  p_job_id uuid,p_machine_id uuid,p_meter_reading numeric,p_description text,
  p_photo_path text,p_can_continue boolean,p_client_request_id uuid,
  p_progress_notes text default null,p_acres_completed numeric default null
) returns jsonb language plpgsql security definer set search_path=pg_catalog as $$
declare
  uid uuid := auth.uid();
  job public.jobs%rowtype;
  machine public.machines%rowtype;
  report public.machine_breakdowns%rowtype;
  result jsonb;
  location jsonb;
begin
  if uid is null or not public.is_active_operator() then
    raise exception 'An active operator is required.' using errcode='42501';
  end if;
  select * into job from public.jobs where id=p_job_id and operator_id=uid for update;
  if not found then
    raise exception 'This job is not assigned to you.' using errcode='42501';
  end if;
  -- Serialize with finish, clearance and other reports. A replay is read-only.
  select response_payload into result from public.operator_action_requests
    where client_request_id=p_client_request_id and operator_id=uid
      and job_id=p_job_id and action_type='report_breakdown';
  if found then return result; end if;
  if job.status <> 'in_progress' or not exists (
    select from public.job_work_logs w where w.job_id=job.id and w.operator_id=uid
  ) then
    raise exception 'Only In Progress jobs accept reports.' using errcode='22023';
  end if;
  select m.* into machine from public.machines m
    join public.job_equipment e on e.machine_id=m.id
    where e.job_id=job.id and m.id=p_machine_id for update of m,e;
  if not found then
    raise exception 'Select an assigned machine.' using errcode='22023';
  end if;
  if p_client_request_id is null or p_can_continue is null or coalesce(p_description,'') !~ '[^[:space:]]' then
    raise exception 'Supply an issue, whether work can continue, and a request ID.' using errcode='22023';
  end if;
  if (machine.meter_unit='hours') <> (p_meter_reading is not null)
    or p_meter_reading < machine.last_meter_reading or p_meter_reading >= 100000000
    or p_meter_reading <> round(p_meter_reading,2) then
    raise exception 'Check the affected machine meter and previous reading.' using errcode='22023';
  end if;
  if p_acres_completed < 0 or p_acres_completed >= 100000000 or p_acres_completed <> round(p_acres_completed,2) then
    raise exception 'Enter non-negative acres with up to two decimals.' using errcode='22023';
  end if;
  if p_photo_path is not null and (
    split_part(p_photo_path,'/',1) <> uid::text or split_part(p_photo_path,'/',2) <> job.id::text
    or not exists(select from storage.objects where bucket_id='field-photos' and name=p_photo_path)
  ) then
    raise exception 'Upload a photo for this job or remove the attachment.' using errcode='22023';
  end if;
  insert into public.machine_breakdowns(
    job_id,machine_id,machine_label,operator_id,meter_reading,description,photo_path,can_continue,
    job_paused,client_request_id,progress_notes,acres_completed)
  values(job.id,machine.id,machine.machine_code||' · '||machine.name,uid,p_meter_reading,
    trim(p_description),p_photo_path,p_can_continue,not p_can_continue,p_client_request_id,
    nullif(trim(p_progress_notes),''),p_acres_completed)
  returning * into report;

  if report.job_paused then
    update public.jobs set status='paused',paused_reason=report.description where id=job.id returning * into job;
    update public.machines set status='unavailable' where id=machine.id returning * into machine;
  end if;
  select jsonb_build_object('field',f.name,'village',f.village,'landmark',f.landmark)
    into location from public.fields f where f.id=job.field_id;
  insert into public.mechanic_alerts(breakdown_id,payload) values(report.id,jsonb_build_object(
    'breakdown_id',report.id,'job_id',job.id,'job_code',job.job_code,'booking_id',job.booking_id,
    'machine_id',machine.id,'machine',report.machine_label,'location',location,
    'issue',report.description,'work_stopped',report.job_paused,'reported_at',report.reported_at));
  result := jsonb_build_object('breakdown_id',report.id,'job_id',job.id,'machine_id',machine.id,
    'job_paused',report.job_paused,'job_status',job.status,'machine_status',machine.status);
  insert into public.operator_action_requests(client_request_id,operator_id,action_type,job_id,response_payload)
    values(p_client_request_id,uid,'report_breakdown',job.id,result);
  return result;
end $$;
revoke all on function public.report_breakdown(uuid,uuid,numeric,text,text,boolean,uuid,text,numeric) from public,anon;
grant execute on function public.report_breakdown(uuid,uuid,numeric,text,text,boolean,uuid,text,numeric) to authenticated;

-- Dispatch uses the same jobs and booking IDs as the mobile client. Recompute
-- affected slots on every read so equipment swaps and reschedules take effect.
create function public.dispatch_breakdowns() returns setof jsonb
language plpgsql stable security definer set search_path=pg_catalog as $$
begin
  if not exists(select from public.profiles where id=auth.uid() and is_active and role in ('staff','admin')) then
    raise exception 'Staff access required.' using errcode='42501';
  end if;
  return query select to_jsonb(b) || jsonb_build_object(
    'job_code',j.job_code,'booking_id',j.booking_id,'machine_status',m.status,
    'machine_code',m.machine_code,'delivery_status',a.delivery_status,
    'location',a.payload->'location','affected_assignments',coalesce((
      select jsonb_agg(jsonb_build_object('job_id',other.id,'job_code',other.job_code,
        'booking_id',other.booking_id,'scheduled_start',other.scheduled_start,
        'scheduled_end',other.scheduled_end) order by other.scheduled_start)
      from public.job_equipment e join public.jobs other on other.id=e.job_id
      where e.machine_id=b.machine_id and other.id<>b.job_id
        and other.status='assigned' and other.scheduled_end>now()
        and b.job_paused and b.status<>'resolved'
    ),'[]'::jsonb))
    from public.machine_breakdowns b join public.jobs j on j.id=b.job_id
    join public.machines m on m.id=b.machine_id
    left join public.mechanic_alerts a on a.breakdown_id=b.id
    order by b.reported_at desc;
end $$;

create function public.clear_breakdown(p_breakdown_id uuid,p_note text) returns void
language plpgsql security definer set search_path=pg_catalog as $$
declare
  job public.jobs%rowtype;
  report public.machine_breakdowns%rowtype;
begin
  if not exists(select from public.profiles where id=auth.uid() and is_active and role in ('staff','admin')) then
    raise exception 'Staff access required.' using errcode='42501';
  end if;
  select * into job from public.jobs where id=(
    select job_id from public.machine_breakdowns where id=p_breakdown_id) for update;
  select * into strict report from public.machine_breakdowns where id=p_breakdown_id for update;
  if report.status='resolved' then return; end if;
  update public.machine_breakdowns set status='resolved',staff_resolution_note=nullif(trim(p_note),'')
    where id=report.id;
  if not report.job_paused then return; end if;
  perform 1 from public.machines where id=report.machine_id for update;
  if not exists(select from public.machine_breakdowns where machine_id=report.machine_id
      and job_paused and status<>'resolved') then
    update public.machines set status=case when job.status='paused' and exists(
      select from public.job_equipment where job_id=job.id and machine_id=report.machine_id
    ) then 'in_use' else 'available' end where id=report.machine_id and status='unavailable';
  end if;
  if job.status='paused' and not exists(select from public.machine_breakdowns where job_id=job.id
      and job_paused and status<>'resolved') then
    update public.jobs set status='in_progress',paused_reason=null where id=job.id;
  end if;
end $$;
revoke all on function public.dispatch_breakdowns(),public.clear_breakdown(uuid,text) from public,anon;
grant execute on function public.dispatch_breakdowns(),public.clear_breakdown(uuid,text) to authenticated;
