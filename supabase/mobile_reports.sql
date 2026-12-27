grant select on job_fuel_logs,job_work_logs to service_role;
-- Restricted operational views. Calendar boundaries are supplied in IST by staff.
create or replace function mobile_report(lo timestamptz, hi timestamptz)
returns table(metric text,label text,value numeric)
language sql stable set search_path=public,pg_temp as $$
 with ledger as (
 select machine,kind,amount,booking,info,worker from dharti_events
 where created_at>=lo and created_at<hi
 ), costs as (
 select machine,amount from ledger where kind in ('repair','service','expense','diesel')
 union all select machine_id,cost_inr from job_fuel_logs where filled_at>=lo and filled_at<hi
 ), billed as (
 select machine,amount,worker,case when kind='return' then
 ((info->>'days')::numeric+(info->>'lateDays')::numeric)*24 else (info->>'hours')::numeric end as hours
 from ledger where kind in ('invoice','return')
 )
 select 'income INR',machine_code,coalesce(sum(amount),0) from machines m left join billed b on m.id=b.machine group by machine_code
 union all select 'running INR',machine_code,coalesce(sum(amount),0) from machines m left join costs c on c.machine=m.id group by machine_code
 union all select 'billed hours',machine_code,coalesce(sum(hours),0) from machines m left join billed b on m.id=b.machine group by machine_code
 union all select 'utilization percent',machine_code,round(100*coalesce(sum(hours),0)/nullif(extract(epoch from hi-lo)/3600,0),2)
 from machines m left join billed b on m.id=b.machine group by machine_code
 union all select 'dues INR',f.village,sum(dharti_due(b)) from bookings b join fields f on f.id=b.field_id
 where b.id in(select booking from ledger where kind in ('invoice','return')) group by f.village
 union all select 'operator hours',p.full_name,round(sum(w.operator_elapsed_seconds)/3600.0,2)
 from job_work_logs w join profiles p on p.id=w.operator_id join jobs j on j.id=w.job_id
 where j.status='completed' and w.ended_at>=lo and w.ended_at<hi group by p.id
$$;
revoke all on function mobile_report(timestamptz,timestamptz) from public,anon,authenticated;
grant execute on function mobile_report(timestamptz,timestamptz) to service_role;

create or replace view mobile_attention with(security_invoker=true) as
 select 'tool' as kind,b.booking_code as ref,m.machine_code as item,
 f.full_name as contact,case when (e.info->>'due')::timestamptz<now() then 'OVERDUE ' else '' end||(e.info->>'due') as detail
 from dharti_events e join bookings b on b.id=e.booking join farmers f on f.id=e.farmer join machines m on m.id=e.machine
 where e.kind='issue' and not exists(select from dharti_events r where r.kind='return' and r.booking=e.booking)
 union all select 'service',m.machine_code,m.name,null,coalesce(((s.info->>'meter')::numeric+(s.info->>'interval')::numeric-m.last_meter_reading)::text||' hours left','Set interval')
 from machines m left join lateral(select info from dharti_events where machine=m.id and kind='service' order by created_at desc limit 1)s on true where m.meter_unit='hours'
 union all select 'stock',part,info->>'quantity',null,case when (info->>'quantity')::numeric<=(info->>'minimum')::numeric then 'Reorder' else 'OK' end
 from (select distinct on(info->>'name') info->>'name' part,info from dharti_events where kind='part' order by info->>'name',created_at desc) parts
 union all select 'callback',id::text,info->>'reason',info->>'phone','Open' from dharti_events e where kind='missed'
 and not exists(select from dharti_events x where x.kind='followup' and x.info->>'original'=e.id::text)
 union all select 'subsidy',info->>'reference',m.machine_code,null,(round(e.amount*0.40,2))::text||' INR '||(info->>'status')
 from dharti_events e join machines m on m.id=e.machine where e.kind='subsidy';
revoke all on mobile_attention from public,anon,authenticated;
grant select on mobile_attention to service_role;
