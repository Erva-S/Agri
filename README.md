# Dharti Agri Rentals — Operator Module (Flutter + Supabase)

Android-first mobile app for **Dharti Agri Rentals** field operators. Built to run immediately with realistic **Seeded Demo Mode**, and switch cleanly to a live **Supabase** backend using `--dart-define` flags.

## Features Implemented
- Operator sign-in (`email` + `password`) with backend role/ownership enforcement (`public.profiles` + RLS).
- **Jobs** tabs (`Today`, `Upcoming`, `Completed`) showing time, service, village, field, assigned multi-equipment list, billing unit, and status badge.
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
1. Apply the migration:
   ```bash
   supabase db push
   ```
   (Or run [20261226000001_operator_module.sql](supabase/migrations/20261226000001_operator_module.sql) in the Supabase SQL Editor.)
2. Create test Auth users in Supabase Studio (`Authentication -> Users -> Add user`):
   - `operator1@dhartiagri.local`
   - `operator2@dhartiagri.local` (for RLS denial testing)
3. Run [seed.sql](supabase/seed.sql) in the SQL Editor (or `psql`).
4. Launch the app:
   ```bash
   flutter run \
     --dart-define=SUPABASE_URL=https://YOUR_PROJECT.supabase.co \
     --dart-define=SUPABASE_PUBLISHABLE_KEY=YOUR_PUBLISHABLE_KEY
   ```

## Integration Contract
See [docs/INTEGRATION_CONTRACT.md](docs/INTEGRATION_CONTRACT.md) for the shared schema identifiers, input fields, output RPCs, billing rule, and private `field-photos` storage path contract.
