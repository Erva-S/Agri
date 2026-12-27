# Local Android demo. Leave the web server and WhatsApp worker on their own ports.
$ErrorActionPreference = 'Stop'
Set-Location $PSScriptRoot
$config = Join-Path $PSScriptRoot '.env.mobile'
if (!(Test-Path $config)) { throw 'Create backend/.env.mobile first.' }
$local = @{}
Push-Location ..
try {
  supabase.cmd status -o env | ForEach-Object {
    if ($_ -match '^([A-Z_]+)="(.*)"$') { $local[$Matches[1]] = $Matches[2] }
  }
} finally { Pop-Location }
if ($local.API_URL -ne 'http://127.0.0.1:54321' -or !$local.SERVICE_ROLE_KEY) {
  throw 'Start the local mobile Supabase project first.'
}
$env:SUPABASE_URL = $local.API_URL
$env:SUPABASE_SERVICE_ROLE_KEY = $local.SERVICE_ROLE_KEY
$env:REGISTRATION_STORE = 'mobile'
$env:PORT = '3200'
$env:WEBHOOK_PORT = '3201'
node --env-file=.env.mobile start-voice.js
