# Breakdown handoff

## Development setup

Run from the project root in PowerShell with a development Supabase project.

```powershell
flutter pub get
supabase login
supabase link --project-ref YOUR_DEV_PROJECT_REF
supabase db push
```

Use confirmed Auth users `operator1@dhartiagri.local` and `operator2@dhartiagri.local` with passwords set in Studio. Set the owner connection URI in your terminal only. The seed adds JOB-106 and HRV-02 without restarting existing jobs.

```powershell
$env:DEV_DATABASE_URL = 'YOUR_POSTGRES_URI'
psql "$env:DEV_DATABASE_URL" -v ON_ERROR_STOP=1 -f supabase/seed.sql
psql "$env:DEV_DATABASE_URL" -v ON_ERROR_STOP=1 -f supabase/tests/operator_breakdown.sql
psql "$env:DEV_DATABASE_URL" -v ON_ERROR_STOP=1 -f supabase/tests/operator_review.sql
flutter devices
flutter run -d DEVICE_ID --dart-define=SUPABASE_URL=https://YOUR_DEV_PROJECT_REF.supabase.co --dart-define=SUPABASE_PUBLISHABLE_KEY=YOUR_PUBLISHABLE_KEY
```

The first and fourth migrations configure private storage in `field-photos`. Each upload must use the signed-in operator UUID and job UUID as the first two path segments. No public photo URL goes to the webhook.

## Device check

1. As operator 1, start JOB-106 at 410.50. Record a 12.50 L fill and 25 min of downtime.
2. Report a snapped belt at 412.50, 1.25 acres, North strip. Leave Can the job continue off. Double-tap Submit. After a cold restart, sign in and verify the report, paused status, unavailable machine, initial meter and original logs.
3. For an optional photo retry, interrupt connectivity during live upload. Restore connectivity, then retry the same attachment. Remove photo explicitly to send without it.
4. On active JOB-103, report a minor problem with Can the job continue on. The job stays active. A second genuine incident needs a new form.
5. Demo mode stores reports locally and never calls a mechanic. Simulate Staff Clearance resumes a paused demo job. Live operators must wait for staff and refresh. Pull down My Jobs after dispatch changes.

## Check pending delivery

Run in the development SQL Editor. A successful report creates its alert before the transaction commits. Each breakdown ID is the primary key of its alert. Older reports from before this feature have no recorded delivery.

```sql
select j.job_code, b.id, b.description, b.status, b.job_paused,
       m.machine_code, m.status as machine_status, a.delivery_status,
       a.attempts, a.accepted_at, a.payload
from public.machine_breakdowns b
join public.jobs j on j.id=b.job_id
join public.machines m on m.id=b.machine_id
left join public.mechanic_alerts a on a.breakdown_id=b.id
order by b.reported_at desc;
```

## Configure mechanic delivery

The repo has no assigned mechanic directory or push provider. Use a trusted HTTPS endpoint that routes alerts to the workshop. The server must accept JSON POST with `Authorization: Bearer <MECHANIC_WEBHOOK_TOKEN>` and deduplicate `Idempotency-Key` by breakdown UUID, including after timeouts. The payload contains breakdown_id, job_id, job_code, booking_id, machine_id, machine, location (field, village, landmark), issue, work_stopped and reported_at.

Run the worker with Node.js 20+ on a trusted server. Use the project's legacy service_role JWT for the server API key. Never put either secret in Flutter, source control or a public endpoint. Use an isolated development receiver for tests. Running the worker sends queued incidents including old pending ones.

```powershell
$env:SUPABASE_URL = 'https://YOUR_DEV_PROJECT_REF.supabase.co'
$env:SUPABASE_SERVICE_ROLE_KEY = 'SERVER_ONLY_SERVICE_ROLE_JWT'
$env:MECHANIC_WEBHOOK_URL = 'https://YOUR_WORKSHOP_HOST/dharti/breakdowns'
$env:MECHANIC_WEBHOOK_TOKEN = 'SHARED_RECEIVER_TOKEN'
node supabase/mechanic-worker.mjs --once
```

Check the receiver for the breakdown UUID, verify the mechanic's channel and refresh Job Details. A 2xx response records `accepted` at the endpoint. It does not establish that a person read the alert. Run `node supabase/mechanic-worker.mjs` under a service supervisor for continuous polling every five seconds. The worker claims at most 20 rows per batch with a 60-second lease. Failed requests retry after 10 seconds with exponential backoff capped at one hour. Without a worker the queue stays pending. Run `node --test supabase/tests/mechanic-worker.test.mjs` to exercise a local HTTP receiver with a simulated database and no external delivery.

## Dispatch and clearance

Active staff/admin sessions call `dispatch_breakdowns()` via Supabase RPC. Each row includes the report, current machine status, location, delivery state and future affected assignments with booking IDs. Only existing scheduled jobs have equipment links. Pending bookings without assignments cannot be matched. Existing affected slots remain visible until dispatch replaces equipment or repairs clear the stop. Database triggers block linking unavailable equipment and starting a job with it.

To test staff access, create a separate confirmed Auth account `dispatch@dhartiagri.local` in Studio. In the development SQL Editor run the following as database owner. This creates a staff profile only for that new account.

```sql
insert into public.profiles(id,role,full_name,is_active)
select id,'staff','Development Dispatch',true from auth.users
where email='dispatch@dhartiagri.local' on conflict(id) do nothing;

begin;
select set_config('request.jwt.claim.sub',id::text,true)
from auth.users where email='dispatch@dhartiagri.local';
set local role authenticated;
select * from public.dispatch_breakdowns();
-- After repair, replace the UUID and uncomment this line to clear the issue.
-- select public.clear_breakdown('REPORT_UUID'::uuid,'Belt replaced and checked');
commit;
```

Clearance records the staff note and resumes a paused job after all stopping reports are resolved. It does not clear another open stop or reopen completed work. Operators can pull to refresh details. For replacement of an already started primary meter machine, preserve its original meter record and dispatch a separate linked job for the replacement. The current contract cannot combine two meters into one work log.

## Time and billing

`job_work_logs.operator_elapsed_seconds` is null until an end is recorded, then the difference between `ended_at` and `started_at`. It includes pauses. `meter_hours`, `total_downtime_minutes` and `billing_unit_snapshot` are independent. Report-time meter and partial acres are observations only. Staff still need to define wages, paid breaks, treatment of paused intervals and billing deductions.
