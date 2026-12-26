# Operator QA on Android and local Supabase

Use a fresh development stack with Docker Desktop, Supabase CLI, PostgreSQL client, Flutter, Android SDK and Node 20+. Run in PowerShell at the repository root. These commands create two local test accounts with a known test password. Keep the stack on an isolated development machine. Skip account creation if the accounts exist. Seeding is manual because the fixtures look up Auth users. Use a fresh instance for repeat runs. Existing jobs and work may survive re-seeding.

```powershell
flutter pub get
supabase.cmd start -x realtime,studio,inbucket,edge-runtime,logflare,vector,supavisor,imgproxy,postgres-meta
$vars=@{}
supabase.cmd status -o env 2>$null | ForEach-Object {
  if ($_ -match '^([A-Z_]+)="(.*)"$') { $vars[$Matches[1]]=$Matches[2] }
}
$api='http://127.0.0.1:54321'
if ($vars.API_URL -ne $api) { throw 'Check local project URL' }
$auth=@{apikey=$vars.SERVICE_ROLE_KEY; Authorization="Bearer $($vars.SERVICE_ROLE_KEY)"}
1,2 | ForEach-Object {
  $body=@{email="operator$_@dhartiagri.local";password='DemoTest54321';email_confirm=$true}
  (Invoke-RestMethod -Method Post -Uri "$api/auth/v1/admin/users" -Headers $auth -ContentType application/json -Body ($body|ConvertTo-Json)).email
}
$env:PGCLIENTENCODING='UTF8'
psql $vars.DB_URL -X -v ON_ERROR_STOP=1 -f supabase/seed.sql
Get-ChildItem supabase/tests/*.sql | ForEach-Object {
  psql $vars.DB_URL -X -v ON_ERROR_STOP=1 -f $_.FullName
  if ($LASTEXITCODE) { throw $_.Name }
}
node --test supabase/tests/mechanic-worker.test.mjs
$adb="$env:LOCALAPPDATA\Android\sdk\platform-tools\adb.exe"
& $adb devices
$device=Read-Host 'Enter Android serial'
& $adb -s $device reverse tcp:54321 tcp:54321
flutter run -d $device "--dart-define=SUPABASE_URL=$api" "--dart-define=SUPABASE_PUBLISHABLE_KEY=$($vars.ANON_KEY)"
```

First start applies the five migrations including the private field-photos bucket and policies. For an existing local stack use `supabase.cmd migration up --local`. No public bucket or additional storage credentials are needed. Use JPEG, PNG or WebP up to 10 MiB. Repeat adb reverse after reconnecting USB. Confirm the Supabase Live badge. Without the two Dart defines the app uses isolated on-device fixtures. Only the public client key belongs in Flutter.

## Mechanic test endpoint

After a stopped report, check the queue before starting the worker. Use an isolated test receiver that accepts authenticated JSON POSTs, deduplicates Idempotency-Key, and returns 2xx. The worker processes all due alerts on this stack. Use only test data.

```powershell
psql $vars.DB_URL -c 'select breakdown_id,delivery_status,attempts,accepted_at from public.mechanic_alerts'
$env:SUPABASE_URL=$api
$env:SUPABASE_SERVICE_ROLE_KEY=$vars.SERVICE_ROLE_KEY
$env:MECHANIC_WEBHOOK_URL=Read-Host 'Test HTTPS webhook URL'
$env:MECHANIC_WEBHOOK_TOKEN=Read-Host 'Test bearer token'
node supabase/mechanic-worker.mjs --once
Remove-Item Env:SUPABASE_SERVICE_ROLE_KEY,Env:MECHANIC_WEBHOOK_TOKEN
```

Refresh the job and verify the receiver log. Accepted means the endpoint acknowledged delivery. Verify last-mile delivery separately with the test mechanic. Stop local services with `supabase.cmd stop` when done. See [dispatch and recovery](BREAKDOWNS.md) and [booking fields](INTEGRATION_CONTRACT.md).
