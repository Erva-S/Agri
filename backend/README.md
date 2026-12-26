# Shared backend

## Android AI Call Sign In

To serve both clients, keep the web project's SUPABASE_URL and server key in backend/.env.local. Set REGISTRATION_STORE=supabase and supply MOBILE_SUPABASE_URL and MOBILE_SUPABASE_SERVICE_ROLE_KEY for the separate Flutter schema. With the local mobile stack and worker already running, use the PowerShell setup below with `-WithWeb -ConfigureOnly`. Start a fresh PowerShell session so previously exported mobile credentials do not mask web settings. Run `npm.cmd --prefix backend run check:supabase` before starting. The web form requests a cookie and the updated Flutter client sends mobileSignIn=true for a login token.

Use Node 24. Flutter uses the mobile session and booking tables and the bearer login flow in `mobile/`. The web portal uses its own cookie flow. Keep their settings separate. For the current local stack with the separate WhatsApp worker already running on 3100, run these PowerShell commands from the project root after stopping any previous call server on 3000/3001.

```powershell
npm.cmd --prefix backend ci
. .\backend\start-local-calls.ps1 -ConfigureOnly
npm.cmd --prefix backend start
```

Use `npm.cmd --prefix backend run voice` instead of the last command if the Cloudflare Quick Tunnel is down. It publishes only the webhook listener and supplies its HTTPS origin to the child server. For an existing tunnel set PUBLIC_BASE_URL to that origin without a path. The server checks POST /api/voice-health before dialing. Keep the terminal open. Never publish the app listener. Use backend/.env.local or process environment for private overrides. Process variables take priority.

For a single mobile server without a separate worker, set REGISTRATION_STORE=mobile and OPENWA_QUEUE_ONLY=false. Use SUPABASE_URL and SUPABASE_SERVICE_ROLE_KEY for the migrated mobile database. Configure the gateway per [OpenWA](../docs/OPENWA.md). The mobile callback is /api/call/ended. Web cloud mode retains /api/call-status. The different schemas are not interchangeable.

Configure TWILIO_ACCOUNT_SID, TWILIO_AUTH_TOKEN, TWILIO_MODE=trial, TWILIO_FROM_NUMBER, TWILIO_VERIFIED_TO and SARVAM_API_KEY. Use the exact Voice sender and verified recipient pair in the same Twilio account. Only list multiple recipients if the same sender is assigned to each. Restart after changes. Never include secrets in Flutter.

In a second terminal with one Android device attached, run:

```powershell
adb reverse tcp:3000 tcp:3000
flutter build apk --debug --dart-define=BACKEND_URL=http://127.0.0.1:3000
adb install -r build/app/outputs/flutter-apk/app-debug.apk
```

Keep any existing public Flutter Supabase defines when rebuilding an operator-enabled APK. Repeat adb reverse after USB reconnection. BACKEND_URL is a compile-time origin without /api. Only a changed app build or Dart define requires reinstallation. GET /api/health should return JSON on port 3000. The webhook listener deliberately returns 404 for that path.

See [voice onboarding](ONBOARDING.md) for the optional Supabase registration flow, migration review, admin access, OpenWA setup and phone tests. The instructions below describe the existing SQLite default.

From this folder run `npm.cmd ci` on a fresh checkout, `npm.cmd test` for local tests and `npm.cmd start` to serve the website and API.

Copy .env.example to .env only if .env is missing. Use the matching Twilio account SID, auth token, caller ID and verified destination. Keep trial mode unless the account is upgraded. SARVAM_API_KEY enables response interpretation.

The website uses PORT (default 3000). Forward only WEBHOOK_PORT (default 3001) through the public HTTPS tunnel. Set PUBLIC_BASE_URL to the tunnel origin without a path. Restart Node after changing .env or when the tunnel address changes.

Completed registrations are stored in registrations.sqlite beside registrations.js. Keep this file private. Stop the server before moving it. Run `node registrations.js` only in a private terminal to view records.
