# Run from the project root alongside the existing local OpenWA worker.
param([switch]$ConfigureOnly, [switch]$WithWeb)
$ErrorActionPreference = 'Continue'
$vars = @{}
supabase.cmd status -o env 2>$null | ForEach-Object {
  if ($_ -match '^([A-Z_]+)="(.*)"$') { $vars[$Matches[1]] = $Matches[2] }
}
$ErrorActionPreference = 'Stop'
if ($vars.API_URL -ne 'http://127.0.0.1:54321' -or !$vars.SERVICE_ROLE_KEY) { throw 'Start local Supabase first' }
$key = docker compose -f backend/openwa.compose.yml exec -T openwa cat /app/data/.api-key
$sessions = Invoke-RestMethod 'http://127.0.0.1:2785/api/sessions' -Headers @{'X-API-Key'=$key.Trim()}
$session = $sessions | Where-Object name -eq 'dharti-test' | Select-Object -First 1
if (!$session.id) { throw 'Missing dharti-test session' }
if (!(Invoke-RestMethod 'http://127.0.0.1:3100/api/health').ok) { throw 'Start the WhatsApp worker first' }
if ($WithWeb) {
  $env:REGISTRATION_STORE = 'supabase'
  $env:MOBILE_SUPABASE_URL = $vars.API_URL
  $env:MOBILE_SUPABASE_SERVICE_ROLE_KEY = $vars.SERVICE_ROLE_KEY
} else {
  $env:REGISTRATION_STORE = 'mobile'
  $env:SUPABASE_URL = $vars.API_URL
  $env:SUPABASE_SERVICE_ROLE_KEY = $vars.SERVICE_ROLE_KEY
}
$env:OPENWA_QUEUE_ONLY = 'true'
$env:OPENWA_SESSION_ID = $session.id
$env:PORT = '3000'
$env:WEBHOOK_PORT = '3001'
if (!$ConfigureOnly) { node backend/server.js }
