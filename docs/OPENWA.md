# WhatsApp development runbook

Use PowerShell at the repo root, Node 24, Docker Desktop, Supabase CLI, psql, a public HTTPS tunnel, a dedicated WhatsApp test account and a different consenting test farmer. OpenWA is an unofficial linked-device gateway. Use only test data. Linking or messaging can lead to account restrictions. Use a private workstation and disable request inspection on the tunnel.

## Start the services

```powershell
npm.cmd --prefix backend ci
if (!(Test-Path backend/.env)) { Copy-Item backend/.env.example backend/.env }
supabase.cmd start -x realtime,studio,inbucket,edge-runtime,logflare,vector,supavisor,imgproxy,postgres-meta
supabase.cmd migration up --local
docker compose -f backend/openwa.compose.yml up -d
docker compose -f backend/openwa.compose.yml ps
```

Fresh databases need the service catalog. Follow the two account creation and psql seed commands in [operator QA](OPERATOR_QA.md) once. For an already seeded database skip account creation and seeding. The migrations include 000006 (farmer registration), 000007 (WhatsApp inbox and consent) and 000008 (Express service role table privileges). Use only a local development database.

```powershell
$vars=@{}
supabase.cmd status -o env 2>$null | ForEach-Object {
  if ($_ -match '^([A-Z_]+)="(.*)"$') { $vars[$Matches[1]]=$Matches[2] }
}
$env:SUPABASE_URL=$vars.API_URL
$env:SUPABASE_SERVICE_ROLE_KEY=$vars.SERVICE_ROLE_KEY
$env:OPENWA_URL='http://127.0.0.1:2785'
$root="$env:OPENWA_URL/api/sessions"
$key=docker compose -f backend/openwa.compose.yml exec -T openwa cat /app/data/.api-key
$admin=@{'X-API-Key'=$key.Trim()}
$sessions=Invoke-RestMethod $root -Headers $admin
$s=$sessions | Where-Object name -eq 'dharti-test' | Select-Object -First 1
if (!$s) {
  $s=Invoke-RestMethod $root -Method Post -Headers $admin -ContentType application/json -Body '{"name":"dharti-test"}'
}
$env:OPENWA_SESSION_ID=$s.id
$base="$root/$($s.id)"
if ($s.status -in 'created','disconnected','failed') {
  (Invoke-RestMethod "$base/start" -Method Post -Headers $admin).status
}
```

Open http://127.0.0.1:2785 on the same computer. Use the bootstrap key from the local container for dashboard login. Select dharti-test and display its QR. Phone A opens WhatsApp, Linked devices, Link a device, and scans the QR. Restart the session from the dashboard if it has timed out. Never share QR data or copy the named Docker session volume. Check that the following returns ready. The QR endpoint is GET /api/sessions/{sessionId}/qr and returns qrCode as a private data URL.

```powershell
(Invoke-RestMethod $base -Headers $admin).status
```

Create an operator API key scoped to this session in the dashboard with message send and read access. Keep admin credentials out of Express. In another terminal start the webhook tunnel, for example `ngrok http 3001 --inspect=false`. Route only the webhook listener. Do not expose port 2785 or 3000. Use the same shell as above for these variables and the server.

```powershell
$env:PUBLIC_BASE_URL=(Read-Host 'HTTPS tunnel origin without trailing slash').TrimEnd('/')
$env:OPENWA_API_KEY=Read-Host 'Session API key'
$env:DHARTI_BOOKING_PHONE=Read-Host 'Dharti test booking number in E.164'
$env:OPENWA_WEBHOOK_SECRET=node -p "require('crypto').randomBytes(32).toString('hex')"
$hook=@{url="$env:PUBLIC_BASE_URL/api/openwa";events=@('message.received');secret=$env:OPENWA_WEBHOOK_SECRET}
$hooks=Invoke-RestMethod "$base/webhooks" -Headers $admin
$existing=$hooks | Where-Object url -eq $hook.url | Select-Object -First 1
if ($existing) {
  Invoke-RestMethod "$base/webhooks/$($existing.id)" -Headers $admin -Method Put -ContentType application/json -Body ($hook|ConvertTo-Json) | Out-Null
} else {
  Invoke-RestMethod "$base/webhooks" -Headers $admin -Method Post -ContentType application/json -Body ($hook|ConvertTo-Json) | Out-Null
}
npm.cmd --prefix backend start
```

Before starting, set TWILIO_ACCOUNT_SID, TWILIO_AUTH_TOKEN, TWILIO_FROM_NUMBER, TWILIO_MODE (trial or paid), TWILIO_VERIFIED_TO (trial phone B), SARVAM_API_KEY in ignored backend/.env. The Twilio account must permit custom TwiML and signed completed callbacks. PORT defaults to 3000 and WEBHOOK_PORT to 3001. The shell values above override dotenv. Persist them in backend/.env or a server secret manager for restarts. Remove obsolete webhook URLs in the dashboard if the tunnel changes. Disable the gateway by leaving OPENWA_URL blank. Set ACRES_PER_BIGHA only after local approval. No default conversion is assumed.

For an Android debug build use `adb reverse tcp:3000 tcp:3000` then `flutter run --dart-define=BACKEND_URL=http://127.0.0.1:3000` with one device attached. Alternatively use http://127.0.0.1:3000/signin.html. Never supply gateway keys or the service role to a client.

## Two-phone checks

1. On B use AI Call Sign In with both consents. Complete name and village and wait for the call to end. Check for a Hindi voice bubble followed by just the booking number. Repeat without WhatsApp consent and expect no welcome. Manual sign-in creates an unverified profile and cannot authorize messages.
2. Save one field in the verified farmer account. Send A a Hindi note under 30 seconds from B, for example “पिपरिया में मेरे पूरब वाले खेत में दो एकड़ गेहूँ के लिए कल सुबह नौ बजे सीड ड्रिल चाहिए।” Use your saved name and village. Check the recap and say or type “हाँ” within 30 minutes. Expect a DR request code with confirmation pending. Check the farmer bookings screen. No slot is reserved until staff or a reservation service acts.
3. Send “मुझे मशीन चाहिए” and check for a short follow-up. With multiple matching fields expect a field question. An unverified sender receives verification instructions.
4. Replay a signed fixture twice with the local test below. Expect one recorded input and one booking. Never paste production webhook bodies into logs or support tickets.
5. Stop the gateway with `docker compose -f backend/openwa.compose.yml stop` before completing a test call. Inspect failed status, then use `docker compose -f backend/openwa.compose.yml start`, check ready and watch retry. The farmer remains saved. The local test also interrupts sending after a booking insert.

```powershell
psql $vars.DB_URL -c "select kind,status,audio_sent,attempts,last_error,request->>'state' as state from whatsapp_events order by created_at desc limit 12"
psql $vars.DB_URL -c "select booking_code,status,requested_slot_start from bookings where source_channel='whatsapp'"
$env:WA_LOCAL_TEST='1'
npm.cmd --prefix backend test
psql $vars.DB_URL -X -v ON_ERROR_STOP=1 -f backend/wa-handoff.sql
Remove-Item Env:WA_LOCAL_TEST
```

Local integration tests create synthetic records on 127.0.0.1:54321 only and use fake provider calls. The SQL handoff check simulates dispatch in a rolled-back transaction. Stop the server with Ctrl+C, then `docker compose -f backend/openwa.compose.yml stop` and `supabase.cmd stop`. The data volumes persist.

## Boundaries and reliability

- [OpenWA v0.42.0](https://github.com/rmyndharis/OpenWA/releases/tag/v0.42.0) uses the [OpenAPI contract](https://github.com/rmyndharis/OpenWA/blob/v0.42.0/openapi.json) and [signed webhook envelope](https://github.com/rmyndharis/OpenWA/blob/v0.42.0/docs/06-api-specification.md). The worker uses X-API-Key, GET messages/{chatId}/{messageId}/media, POST messages/send-audio with ptt true and POST messages/send-text under the session. The included synthetic eSpeak NG Hindi development recording is Ogg Opus. Override DHARTI_WELCOME_OGG with an absolute approved Ogg Opus path. The existing TwiML Say integration produces speech inside calls only.
- Signed completion queues a CallSid. The worker checks call_registrations.whatsapp_consent, farmer_id and phone_verified before sending. A signed message.received is stored before acknowledgement. The server verifies raw body HMAC SHA-256, session and direct chat, uses the signed idempotencyKey and message identity, and never treats a hidden @lid as a phone. Incoming audio stays in private OpenWA storage and worker memory. [Sarvam](https://docs.sarvam.ai/api-reference-docs/speech-to-text/transcribe) receives audio, the transcript and selected field names are used for extraction. Restrict provider access and retention. Text inputs are cleared after planning. The private event table retains routing data, extracted fields and replies. Set a retention policy before production.
- A database lease serializes turns. Delivery checkpoints let the number retry without repeating audio. OpenWA deduplicates sends for 24 hours with the same key and API credential. Keep both stable. After six attempts or 23 hours the event moves to review. Inspect provider state before manual intervention. Sent means gateway acceptance only.
- Current production path uses listFields, listServices and createBooking with verified farmer ID. An accepted recap writes source_channel=whatsapp, status=requested, unique whatsapp_request_id and a preferred one-hour window in India time. It conveys requested acreage and crop in notes without changing saved land. The one-hour window is a development convention, not job duration. There is no availability service in this checkout.
- Dispatch integration goes into createGateway(env,db,{availability}) in backend/server.js. Implement propose({farmerId,fieldId,serviceCode,acres,crop,start,end,...}) returning {offerId,start,end} or null, and reserve({farmerId,offerId,requestId}) that validates farmer and expiry, rechecks conflicts, and atomically reserves tractor, drill and operator for SEED_DRILL. Persist the idempotency result before returning {status:'confirmed',bookingCode,start} or return {alternative:{offerId,start,end}}. Only this committed result enables a confirmed reply. See [job fields](INTEGRATION_CONTRACT.md). The adapter is exercised with fixtures only.
