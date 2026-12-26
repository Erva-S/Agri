# Dharti Agri Rentals — Mobile App (Flutter)

Standalone Flutter Android application containing:
- **Farmer module:** Fingerprint-only sign-in (`local_auth` + `flutter_secure_storage`), equipment browsing, Hindi/English in-app voice navigation (`speech_to_text`), booking flow, and My Bookings.
- **Operator module:** Operator ID + password sign-in, My Jobs, Start/Finish Job, diesel & downtime logs, farmer review, and breakdown reporting.

## Quick start (from `mobile/`)

```powershell
flutter pub get
flutter analyze
flutter test
```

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
