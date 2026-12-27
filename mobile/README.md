# Dharti Agri Rentals — Mobile App (Flutter)

Standalone Flutter Android application containing:
- **Farmer module:** Manual or AI call sign-in, equipment browsing, Hindi/English in-app voice navigation, booking flow, and My Bookings.
- **Operator module:** Operator ID + password sign-in, My Jobs, Start/Finish Job, diesel & downtime logs, farmer review, and breakdown reporting.

## Quick start (from `mobile/`)

```powershell
flutter pub get
flutter analyze
flutter test
```

## Farmer registration on a separate local server

Create the ignored file `backend/.env.mobile` with these settings. Use the mobile Supabase project with the farmer migrations applied. Keep service credentials on the server. The voice server also reads `SARVAM_API_KEY` from `backend/.env`.

```dotenv
REGISTRATION_STORE=mobile
PORT=3200
WEBHOOK_PORT=3201
SUPABASE_URL=
SUPABASE_SERVICE_ROLE_KEY=
TWILIO_ACCOUNT_SID=
TWILIO_AUTH_TOKEN=
TWILIO_FROM_NUMBER=
TWILIO_MODE=trial
TWILIO_VERIFIED_TO=
```

Enter the trial recipient in international format. The server checks this list before placing calls. With cloudflared installed and local Supabase running, run `.\backend\start-mobile-voice.ps1` from the project root. The launcher gets the local Supabase credentials from the CLI and renews expired tunnels. Wait for the public webhook check to pass. For a separate hosted mobile database, fill in both Supabase settings and run `node --env-file=.env.mobile start-voice.js` from `backend/`. Keep the tunnel open for Twilio callbacks. In a separate terminal from `mobile/`, run the following for a USB-connected Android device.

```powershell
& "$env:LOCALAPPDATA\Android\Sdk\platform-tools\adb.exe" reverse tcp:3200 tcp:3200
flutter run --dart-define=BACKEND_URL=http://127.0.0.1:3200
```

Manual registration creates an unverified session. For a verified number, use AI Call Sign In. Stopping the wait in the app leaves the phone call active.

### Booking during a farmer call

After confirming the name and village, the farmer can request one rental or press 0 to skip. The agent asks for acres, a service from the current mobile catalog, date, start time in India, and duration in hours or days. Say the answers or use the keypad. Enter dates as DDMMYYYY and times as HHMM on a 24-hour clock. Press # to finish shorter numeric answers.

The agent reads back the request. Press 1 to submit, 2 to start over, or 0 to sign in without booking. The app waits for submission before loading the dashboard. The newest booking opens My Bookings when tapped. Pending approval and waitlisted requests still require allocation or approval. If submission cannot be confirmed, check My Bookings before trying again.

## Run on Android phone / emulator

```powershell
# USB port forward when using http://127.0.0.1:3000
& "$env:LOCALAPPDATA\Android\Sdk\platform-tools\adb.exe" reverse tcp:3000 tcp:3000

flutter run `
  --dart-define=SUPABASE_URL=https://YOUR_PROJECT_REF.supabase.co `
  --dart-define=SUPABASE_PUBLISHABLE_KEY=YOUR_PUBLISHABLE_OR_ANON_KEY `
  --dart-define=BACKEND_URL=http://127.0.0.1:3000
```

## Build debug APK

```powershell
flutter build apk --debug `
  --dart-define=SUPABASE_URL=https://YOUR_PROJECT_REF.supabase.co `
  --dart-define=SUPABASE_PUBLISHABLE_KEY=YOUR_PUBLISHABLE_OR_ANON_KEY `
  --dart-define=BACKEND_URL=http://127.0.0.1:3000
```

See [.env.example](.env.example) for required dart-define names. Never embed a `service_role` or secret key in this client.
