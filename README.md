# Dharti Agri Rentals — Operator Module (Flutter + Supabase)

Android-first mobile app for **Dharti Agri Rentals** field operators. Built to run immediately with realistic **Seeded Demo Mode**, and switch cleanly to a live **Supabase** backend using `--dart-define` flags.

## Features Implemented
- Operator sign-in (`email` + `password`) with backend role/ownership enforcement (`public.profiles` + RLS).
- **Jobs** tabs (`Due` (today and earlier), `Upcoming`, `Completed`) showing time, service, village, field, assigned multi-equipment list, billing unit, and status badge.
- **Job Detail**: farmer name + tap-to-call (`tel:`), saved field area, crop, scheduled slot, machine details & latest meter reading, and inline actions.
- **Full Workflow**: `Assigned -> In Progress -> Awaiting Farmer Confirmation -> Completed` (plus `Paused` on breakdown).
  - Start job with hour-meter validation against latest known reading and idempotency (`client_request_id`).
  - Log downtime (reason, minutes, machine) and diesel fills (machine, litres, optional cost & note) separately from meter hours.
  - Finish job with end meter, fractional acres, work notes, camera/gallery photo capture, preview, and retry on failed upload.
  - Farmer review screen with English/Hindi toggle, versioned work revision (`v1`, `v2`, ...), `Confirm` and `Request Correction` actions preserving history.
  - Atomic breakdown reporting that marks the machine `unavailable` and pauses the job while preserving existing work/fuel logs.
- High-contrast outdoor light theme with English (`en`) and simple Hindi (`hi`) localization and local draft persistence (`shared_preferences`).

## Environment Variables (`--dart-define`)
| Name | Required for Live Mode | Description |
| --- | --- | --- |
| `SUPABASE_URL` | Yes | Your Supabase project URL |
| `SUPABASE_PUBLISHABLE_KEY` | Yes | Supabase publishable/anon key (never `service_role`!) |
| `SUPABASE_ANON_KEY` | Optional fallback | Legacy fallback if `SUPABASE_PUBLISHABLE_KEY` is omitted |

## Running in Demo Mode (No Supabase Credentials)
```bash
flutter pub get
flutter run
```

## Running with a Development Supabase Project
1. Link a development project and apply pending migrations in order:
   ```bash
   supabase link --project-ref YOUR_DEV_PROJECT_REF
   supabase db push
   ```
   Use a separate development project until the shared tables have been reconciled.
2. Create test Auth users in Supabase Studio (`Authentication -> Users -> Add user`):
   - `operator1@dhartiagri.local`
   - `operator2@dhartiagri.local` (for RLS denial testing)
3. Confirm both accounts and use the passwords chosen in Studio. In PowerShell, set `$env:DEV_DATABASE_URL` to the development Postgres connection URI. Seed and check the policies as the database owner:
   ```powershell
   psql "$env:DEV_DATABASE_URL" -v ON_ERROR_STOP=1 -f supabase/seed.sql
   psql "$env:DEV_DATABASE_URL" -v ON_ERROR_STOP=1 -f supabase/tests/operator_start.sql
   psql "$env:DEV_DATABASE_URL" -v ON_ERROR_STOP=1 -f supabase/tests/operator_logs.sql
   ```
   Both tests roll back. Re-seeding preserves starts. Only live mode persists jobs across app restarts.
4. Launch the app:
   ```bash
   flutter run \
     --dart-define=SUPABASE_URL=https://YOUR_PROJECT.supabase.co \
     --dart-define=SUPABASE_PUBLISHABLE_KEY=YOUR_PUBLISHABLE_KEY
   ```

## Checking diesel and downtime on Android

Use live mode with operator 1. Start JOB-101 with a reading at or above the displayed tractor meter. Under Log diesel, select TRC-01, set the local refuelling date and time, enter 12.5 litres and save. Log downtime for 60 minutes with the reason “Tractor stuck in wet soil”. Reopen the job after restarting and check the work summary against the original totals. With a fresh assignment these should now be 12.50 L and 60 min.

For a retry test disconnect before saving, reconnect and use Retry. One submission should appear once. Open a new form for a separate fill of the same quantity. On JOB-102 only TRC-02 should be offered for diesel. The operator_logs.sql test checks the database directly, including rejection of the drill, a foreign tractor and a second operator.

## Integration Contract
See [docs/INTEGRATION_CONTRACT.md](docs/INTEGRATION_CONTRACT.md) for the shared schema identifiers, input fields, output RPCs, billing rule, and private `field-photos` storage path contract.
