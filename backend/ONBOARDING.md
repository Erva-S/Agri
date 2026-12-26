# Voice registration and WhatsApp onboarding

## Deployment gates

Project kahlarlltjkxfakxnacw has migration 20261226120734_dharti_farmer_voice_registration applied. Do not rerun the registration SQL. It created the farmer table from the shared operator contract, enabled RLS, restricted access and applied the voice SQL. No operator migrations were run. The mobile team should review its separate migrations against this baseline and align migration history before deploying. Flutter configuration and synchronization remain unverified.

The latest confirmed English registration was imported without Aadhaar digits or WhatsApp consent. Three calls for the same phone remain in SQLite. Do not bulk-import them. The local backend continues in SQLite mode until explicitly configured. Reconcile any subsequent local registrations before switching. The admin token is in the private backend environment. OPENWA_SENDER_NUMBER is an E.164 guard against linking the wrong phone. It does not establish a WhatsApp session.

Keep messaging disabled until the booking script matches available features. The current call flow supports registration and corrections, not phone bookings.

## Activation

1. Set SUPABASE_URL to https://kahlarlltjkxfakxnacw.supabase.co and SUPABASE_SERVICE_ROLE_KEY to a backend-only secret from Supabase project settings. Set DHARTI_ADMIN_TOKEN to a unique random password of at least 32 characters, separate from all provider credentials. Then enable supabase mode. Never publish port 3000. The local operator of the registration view is authenticated by this separate token. For shared hosting replace this local-only credential with individual admin authentication.
2. The existing SQLite file now also holds temporary confirmed work and retry payloads in cloud mode. Use a single persistent backend instance and restrict file access. Stop new calls and drain work before moving it. In-progress conversations are in memory. Confirmed work survives restart. A signed completed status or authenticated Twilio lookup must also confirm completion. Unconfirmed calls never create farmers. Callback-only receipts expire after one day. Database errors retry with backoff. Sent means gateway accepted. Delivery has no receipt integration yet.

## Gateway

Follow [OpenWA Quick Start](https://docs.open-wa.org/getting-started/quick-start) and [connect a session](https://docs.open-wa.org/getting-started/first-session). Run Docker Desktop separately. Example PowerShell command from outside this repository, using a named volume and a loopback-only binding:

```powershell
docker run -d --name openwa-api --stop-timeout 90 --restart unless-stopped -p 127.0.0.1:2785:2785 -v dharti-openwa:/app/data -e AUTO_START_SESSIONS=true rmyndharis/openwa:latest
```

Pin a reviewed release for deployment. This adapter targets the documented 0.41 REST interface. Obtain the generated admin key privately from the container's first-run output. Never share logs or QR codes. Use the local dashboard at http://127.0.0.1:2785, create a session and start it. On a dedicated WhatsApp phone choose Linked devices, Link a device and scan the QR. Wait for ready. Create a restricted API key scoped to this session with session read and message send permissions.

In backend/.env set OPENWA_BASE_URL=http://127.0.0.1:2785, OPENWA_SESSION_ID to the session UUID and OPENWA_API_KEY to the restricted key. Set SARVAM_API_KEY for localized Bulbul v3 Opus synthesis. Only set OPENWA_ENABLED=true when authorized to deliver pending messages. If remote use HTTPS. Protect the volume and keep the API private. OpenWA is unofficial. WhatsApp may disconnect or restrict the number. Do not use for unsolicited or bulk traffic. Review consent and provider rules. Replace openwa.js to change providers.

The health check calls GET /api/sessions/{id} using X-API-Key. Audio uses messages/send-audio with base64 Ogg Opus and ptt. Synthesis failures use messages/send-text. Five attempts maximum, same key, account, session and cached body. Do not rotate these during retries. The worker stops before the documented 24-hour key expiry. Inspect failed or ambiguous sends in WhatsApp before any manual retry. Never blindly resend. Monitor replies to the dedicated number and promptly apply opt-outs in the local view. No automated inbound WhatsApp reply listener is installed. Farmers may also opt out on the registration call. A message already submitted cannot be recalled.

## Start and test

From backend/ run npm ci on a fresh installation, then npm test and npm start. Node 24 recommended. Forward only port 3001 through HTTPS and set PUBLIC_BASE_URL to the resulting origin. Configure Twilio Voice POST /api/voice for a number you control and POST /api/call-status for call status changes. For website calls the server specifies statusCallback automatically. Trial proxies may limit callbacks or inbound routing. Signed callbacks are checked against the public URL. The unsigned exception is limited to outbound trial voice requests with a per-call secret. A confirmed call missing a status callback is checked via the Twilio API.

Open http://127.0.0.1:3000/admin.html and enter the local admin token. To check the gateway use GET /api/admin/openwa with Authorization Bearer followed by the same token, on loopback only. A 200 ready result verifies the session. With OpenWA off the queue stays pending. The admin view refreshes every 20 seconds and has an opt-out button. It displays the first PostgREST result page.

Test using a consenting verified phone different from the gateway phone. Select a language, confirm name and village, review all details, confirm and choose 1 for WhatsApp or 2 to decline. Wait for hangup. Check the farmer and event status, then confirm actual audio on the phone. Call again and choose 3 to correct the village. Check that the farmer ID stays the same and no second welcome appears. Test early disconnect, offline gateway and consent refusal using separate test records. Do not post credentials in chat.
