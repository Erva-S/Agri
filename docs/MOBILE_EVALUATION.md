# Dharti mobile evaluation

Audited all five pages of Agri Equipment Rental Management System. No web UI, web routing mode, authentication guard or existing assignment was replaced. Mobile and web use separate databases. Run the commands from the repo root in Windows PowerShell. Use only the mobile development project here.

## Setup

Docker Desktop, Supabase CLI, PostgreSQL client, Node with npm, Flutter and Android SDK are required. This workspace already has the original eight operator and farmer migrations and seed. On a new development instance run `supabase.cmd start` and `supabase.cmd migration up --local` first. If you need the original operator QA fixtures, first create confirmed local Auth accounts operator1@dhartiagri.local and operator2@dhartiagri.local with private passwords in Supabase Studio and run `psql $db -v ON_ERROR_STOP=1 -f supabase/seed.sql` once before the mobile setup below. Skip the original seed on existing data as it updates the two profiles. Never reset the shared DB.

```powershell
$local = supabase.cmd status -o json | ConvertFrom-Json
if ($local.API_URL -ne 'http://127.0.0.1:54321') { throw 'Check local Supabase' }
$db = $local.DB_URL
psql $db -X -v ON_ERROR_STOP=1 -f supabase/mobile_setup.sql
if ($LASTEXITCODE) { throw 'Setup failed' }
psql $db -X -v ON_ERROR_STOP=1 -f supabase/demo_eval_seed.sql
psql $db -X -c "select mobile_fleet(); select category,count(distinct id) from machines group by category;"
$env:REGISTRATION_STORE = 'mobile'
$env:SUPABASE_URL = $local.API_URL
$env:SUPABASE_SERVICE_ROLE_KEY = $local.SERVICE_ROLE_KEY
$env:PORT='3000'
$env:WEBHOOK_PORT='3001'
$env:MOBILE_STAFF_ENABLED='true'
$env:STAFF_ADMIN_ID='admin'
$env:STAFF_ADMIN_PASSWORD=[guid]::NewGuid().ToString()
$env:STAFF_MECHANIC_PASSWORD=[guid]::NewGuid().ToString()
$env:STAFF_OPERATOR_PASSWORD=[guid]::NewGuid().ToString()
$env:ACRES_PER_BIGHA='0.625'
$env:OPENWA_QUEUE_ONLY='false'
$env:OPENWA_ENABLED='false'
$env:OPENWA_URL=''
Push-Location backend
npm.cmd install
$server=Start-Process node -ArgumentList server.js -WindowStyle Hidden -PassThru
Pop-Location
```

Use a free port pair if another project is listening. Keep the service key on the server. Check existing backend .env and .env.local for gateway settings before starting. This setup intentionally leaves delivery disabled. The value 0.625 comes from the existing demo settings. Replace it with the local agreed acres per bigha. Without a factor enter acres. The mobile app uses one factor per deployment. Staff can use district-specific dharti_units via the units action. Area is saved to two decimal places. The base mobile setup imports the existing staff SQL only if its objects are missing, then installs the mobile functions atomically. The demo seed selects the incremental path when mobile_seed_fleet exists. On this path it does not add the old 40-farmer sample and synthetic job history. Existing historic rows remain. Existing excess inventory is never removed. Top-ups are development fixtures, including random-password Auth accounts that need activation credentials for hands-on use.

## Phone and build

```powershell
$adb="$env:LOCALAPPDATA\Android\Sdk\platform-tools\adb.exe"
& $adb devices
& $adb reverse tcp:3000 tcp:3000
& $adb reverse tcp:54321 tcp:54321
Push-Location mobile
flutter pub get
flutter build apk --debug --dart-define=BACKEND_URL=http://127.0.0.1:3000 --dart-define=SUPABASE_URL=http://127.0.0.1:54321 --dart-define=SUPABASE_ANON_KEY=$($local.ANON_KEY)
& $adb install -r build/app/outputs/flutter-apk/app-debug.apk
Pop-Location
```

Use an authorized device. Keep USB connected and both ports reversed. Enroll using an existing staff-issued mobile farmer session token for a verified development farmer. The mobile app requires native biometrics and checks the server session. A web cookie cannot enroll a mobile device. Operators need a Supabase Auth account linked to their active profile. No credentials are packaged with the seed. Use an enrolled operator with a known password for approval during the demo.

## Role-controlled staff handoff

No admin or mechanic screen was present in Flutter. The new endpoints run only with MOBILE_STAFF_ENABLED on the dedicated mobile backend. Use the same PowerShell session as above. The session cookie is separate from the farmer token.

```powershell
$api='http://127.0.0.1:3000/api'
$login=@{role='admin';id='admin';password=$env:STAFF_ADMIN_PASSWORD}
Invoke-RestMethod "$api/staff/login" -Method Post -ContentType application/json -SessionVariable staff -Body ($login|ConvertTo-Json)
function Invoke-DhartiDesk([string]$Action,[hashtable]$Data) {
  if (!$Data.token) { $Data.token=[guid]::NewGuid().ToString() }
  Invoke-RestMethod "$api/mobile-desk/$Action" -WebSession $staff -Method Post -ContentType application/json -Body ($Data|ConvertTo-Json -Depth 6)
}
$desk=Invoke-RestMethod "$api/mobile-desk" -WebSession $staff
$desk.orders | Format-Table booking_code,id,status,requested_slot_start,estimate
$desk.workers
$desk.queue
$desk.attention
$desk.machines
```

Use the booking code shown on the phone. Replace the sample value with your own and run only the intended action.

```powershell
$b=$desk.orders | Where-Object booking_code -eq 'DR-102C6E'
Invoke-DhartiDesk availability @{machine=$b.machine_id;start=$b.requested_slot_start;hours=4;village=$b.fields.village}
Invoke-DhartiDesk approve @{booking=$b.id;worker=$b.reserved_operator}
```

Choose an available worker ID from the availability response if another test operator should receive the job. For an unallocated request, run `Invoke-DhartiDesk retry @{booking=$b.id}` in queue order once capacity opens. Refresh the desk after each change. A pending slot is held until approved or rejected. The retry check uses FIFO per identical service and time window. This does not enforce global priority across changing dates, staff groups and other channels. A drill or rotavator uses a fixed tractor pairing. A 30 minute travel allowance is seeded. Change travel and tariff with the rate action. The scheduler reserves an operator even for daily tool handoff. Rotavator diesel and operator are included. One idle hour is deducted from three meter hours for a two-hour bill. Wage time uses elapsed work-log time. Reaper requests default to four hours one day after the later of original start and completion, subject to availability and staff approval. Evaluation reapers have their own hour meters. Reapers use ₹900/acre from the existing demo. Tractor-only uses ₹450/hour outside the brief.

| Action | Body keys for Invoke-DhartiDesk |
|---|---|
| missed, followup | phone and reason, then original event UUID and reason |
| group | name, village, phone, machine UUID, crop, agreed unit amount, members as newline-separated phone acres YYYY-MM-DD HH:mm hours for up to 20 registered families |
| leave, reschedule | worker UUID, start, end or booking UUID, start, reason. Include the IST offset |
| rate, units | machine, amount, travel minutes or district, bigha, vigha |
| issue, return | approved daily booking UUID, condition, verified=$true. Add damage on return |
| payment | completed booking UUID, amount, method Cash or UPI, reference, verified=$true |
| service, part, repair | machine, meter, interval, amount, reason or name, quantity, minimum, amount or machine, reason, amount |
| subsidy | machine UUID, amount as full cost, status, reference. Claim is 40% |
| wage, payroll | worker, amount and a reference for payroll |
| reminders | empty hashtable. Processes eligible consented dues and overdue tools |

Only admin may approve, change schedules, issue tools or record payments here. Mechanics can access equipment, service and stock. Reuse the same token on retries of event actions. Late days round up at the daily rate. An issue records ₹1,000. Refund equals deposit less damage capped at the deposit, independent of rent and late charges. Cash/UPI entries and refunds record staff-confirmed transactions. They do not initiate money transfers.

## Reports and tests

```powershell
$day=(Get-Date).Date
$week=$day.AddDays(-(([int]$day.DayOfWeek+6)%7))
$season=Get-Date -Year 2026 -Month 6 -Day 1 -Hour 0 -Minute 0 -Second 0
foreach($p in @(@('daily',$day,$day.AddDays(1)),@('weekly',$week,$week.AddDays(7)),@('season',$season,$season.AddMonths(10)))) {
  $lo=$p[1].ToString('yyyy-MM-dd')+'T00:00:00%2B05:30'
  $hi=$p[2].ToString('yyyy-MM-dd')+'T00:00:00%2B05:30'
  Invoke-RestMethod "$api/mobile-desk/report?lo=$lo&hi=$hi" -WebSession $staff | ForEach-Object { $_ } | Export-Csv "dharti-$($p[0]).csv" -Encoding UTF8 -NoTypeInformation
}
psql $db -X -v ON_ERROR_STOP=1 -f supabase/tests/mobile_flow.sql -f supabase/tests/operator_start.sql -f supabase/tests/operator_logs.sql -f supabase/tests/operator_review.sql -f supabase/tests/operator_breakdown.sql
node --test supabase/tests/mechanic-worker.test.mjs
Push-Location backend
npm.cmd install --no-save --package-lock=false --ignore-scripts @electric-sql/pglite
$env:TEST_RENTAL_DB='1'
$env:TEST_MOBILE_DESK='1'
npm.cmd test
Pop-Location
$fixture=psql $db -Atc "select json_build_object('FLEET_JSON',mobile_fleet()::text)"
[IO.File]::WriteAllText("$env:TEMP/dharti-fixture.json",$fixture)
Push-Location mobile
flutter analyze --no-pub
flutter test --no-pub --dart-define-from-file="$env:TEMP/dharti-fixture.json"
Pop-Location
```

Report windows are half-open. Adjust season dates for the crop. Income is billed revenue on the primary service asset, costs include recorded diesel, repair, service and machine expenses. Utilization uses billed hours divided by calendar hours in the window, attributed at billing. It does not allocate linked tractor hours or prorate across boundaries. Village dues are the current balance on invoices issued in the selected period. Historical jobs without structured ledger events are excluded. Exports are for review before sharing.

External delivery needs a consented provider. Mobile WhatsApp intake uses OPENWA_URL, OPENWA_API_KEY, OPENWA_SESSION_ID, OPENWA_WEBHOOK_SECRET, DHARTI_BOOKING_PHONE, SARVAM_API_KEY and the signed /api/openwa webhook on the webhook port. It expects a verified farmer and saved field. Sign-in and in-app voice navigation remain independent. For mechanic delivery set MECHANIC_WEBHOOK_URL and MECHANIC_WEBHOOK_TOKEN in the server shell and run `node supabase/mechanic-worker.mjs --once` against an authorized test receiver. Omit --once for polling. Mobile booking_notifications has no connected outbound sender in this deployment. Staff must handle external follow-ups. No call agent was added.

## Requirement trace and outstanding work

Working means verified locally through the indicated path. Staff-side dependency means the action needs an authorized staff session or provider. Partial means some expected behavior is still unverified or incomplete. Missing marks an absent integration.

| PDF | Status | Starting point, changes and evidence |
|---|---|---|
| pp. 1–2 farmer base | Working for development | 12 farmer rows and 4 villages before, 13 and 5 after the Mobile QA sign-in. The business serves about 1,200 in 40 villages near Indore. No load test or production-scale seeding. Soybean and wheat are field crops. |
| pp. 1–2 physical fleet | Working | 2 tractors, 1 drill, 2 combines, 0 reapers, 2 operators and 1 rotavator before. mobile_seed_fleet topped up to 8, 5, 2, 2, 10 and 1 plus two pumps and two sprayers. Counted 22 distinct machine IDs and codes after repeat seeding. The service row adds no tractor. |
| pp. 1–2 rates | Working | Generic ₹450/₹3500 and ₹500 fee gave way to fleet tariff and basis, ₹1000/hour inclusive, ₹900/acre drill, ₹2000/acre combine and ₹300/day tools. Verified mobile_fleet and a home-to-drill Flutter test with a captured DB result. |
| p. 3 personal requests | Working locally | Farmer sign-in, fields and bookings already existed. Active sessions now get real inventory, date and duration, saved field reuse, acres or deployment-specific bigha conversion, crop and Hindi status. Backend registration adapter wrote and reread DR-102C6E for 3 acres and ₹2700. Manual sessions remain scoped to that session. |
| p. 3 calls and groups | Staff-side dependency | Existing mobile/openwa.js requires a verified phone and saved field. Desk missed and followup events retain callbacks. Group RPC uses one machine, up to 20 registered members and an agreed price. SQL exercised a callback and a one-member group at ₹800. Full 20-family execution untested. |
| p. 3 missed-call ingestion | Missing | No automatic missed-call carrier feed. Staff must log these. WhatsApp voice credentials and delivery were not tested against a live provider. |
| p. 3 rain queue | Partial | No rainfall lock, timing is chosen by staff or farmer. mobile_waitlist enforces FIFO on matching slots only. Seven drill requests fill five tractor/drill/operator sets and queue two. QA checks travel, leave, revised times and priority retry. No global cross-channel priority or automatic waitlist promotion. |
| p. 4 work | Working locally | Operator start, downtime, fuel, photo and confirmation RPCs already existed. The confirmation trigger invoices the approved revision. QA uses storage metadata, not a physical camera. Three hours less one idle hour gives ₹2000, with 15 L logged on tractor and job. Existing review test includes corrections. |
| p. 4 tools | Staff-side dependency | No checkout UI in Flutter. Desk issue and return use dharti_record and mobile_attention. Test covers condition, overdue, ₹1000 deposit, three late days ₹900, damage ₹250 and refund ₹750. Actual custody, collection and refund require staff. |
| p. 5 maintenance | Staff-side dependency | Desk service and part entries drive meter and stock warnings. QA simulated 80 hours overdue and a missing belt. Existing breakdown RPC, mechanic outbox and worker test passed locally. Real webhook acceptance unverified. |
| p. 5 delays and reaper | Partial | Group SQL creates delay notices for affected reservations. Farmer booking history reads them. Harvest completion now creates a follow-up on the same field. QA approved and started that reaper. No device or third-party notification delivery test. |
| p. 5 bills | Partial | Booking history shows per-job units, approved work, GST zero per brief, receipts and outstanding balance. QA applied ₹100 cash plus ₹200 UPI against ₹1200, leaving ₹900. After harvest is a preference, not a dated collection plan. Separate bills are not consolidated into a downloadable statement. |
| p. 5 reminders | Partial | In-app payment prompt persists while a balance remains. dharti_reminders can queue consented reminders. There is no live sender paired with this mobile database. |
| p. 5 wages, finance | Staff-side dependency | Operator hours derive from job_work_logs. Admin actions record wage, payroll, loan EMI and 40% subsidy. Tested a ₹100000 claim basis producing ₹40000. Payroll transfer and government submission remain external. |
| p. 5 owner reports | Partial | mobile_report and the admin endpoint expose machine and village data for any selected window. Validated DB totals and the HTTP role checks. PowerShell exports above are provided for sharing. Cost attribution and calendar limitations are described above. No owner screen existed on mobile. |

All SQL test fixtures roll back. The development booking DR-102C6E remains pending for Jan 3, 2027, 08:00 IST. At that instant the sampled options were 7 tractors, 4 drills, 1 combine, 2 reapers, 2 pumps, 2 sprayers and 9 operators. Options for different services can share resources. These figures are time-sensitive.

```sql
select s.code, mobile_capacity(s.code,b.requested_slot_start,
  case when s.billing_unit='per_day' then 24 else 4 end,'Indore')
from services s cross join bookings b where b.booking_code='DR-102C6E'
and exists(select from rental_rates r where r.service_id=s.id);
```
