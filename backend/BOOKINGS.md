# Dharti Rental bookings

Signed-in farmers can request equipment from the website or send an audio note in a private WhatsApp chat with the configured OpenWA sender. The public dashboard preview uses browser samples only. The registration call has its own conversation and welcome queue.

## Local demonstration

Start the existing OpenWA Docker container and check that the approved sender session is connected. From the repository root, use PowerShell.

```powershell
$env:OPENWA_ENABLED = 'true'
$env:PORT = '3100'
$env:WEBHOOK_PORT = '3101'
npm.cmd --prefix backend run voice
```

Keep that terminal open. Use this command only when the existing server has stopped. Sign in at http://127.0.0.1:3100/ and opt in to WhatsApp. In the real dashboard, choose WhatsApp. Send a short note from the registered phone. Include the requested machine, area and unit, crop, day, morning/evening, hours and payment method. The saved village is used unless corrected. Ask for a specific time in India. The worker polls incoming messages every seven seconds while enabled. It uses the gateway’s chat lookup, retrieves audio for registered, consenting farmers, and sends it to Sarvam. Keep the server running. There is no public WhatsApp webhook.

Reply with missing details in audio or text. For offered alternatives reply with the option number. Review the estimate, then reply yes or send corrections. Use no to close an unsubmitted draft. Use My Bookings for cancellation before scheduled work. The admin reviews requests at http://127.0.0.1:3100/admin.html with the existing private admin token. Enter any rejection explanation in the farmer's preferred language.

Demo equipment is hourly in IST with 06:00 to 20:00 scheduling and half-hour duration increments. Times, coverage and travel buffers come from rental_rates. An empty villages array permits all villages. Configured village names must be lower case and match the supplied village. No live routing is used. Pending requests reserve both machine and operator until a decision or cancellation. Quotes are rechecked on submission. The demo supports Cash and UPI selection only. It does not process payments or grant credit. Demo operator accounts are locked and serve as scheduling resources.

## Data and setup

The connected registration project already has the booking migration. Do not reapply it. For a registration-only installation the migration combines sql/operator-core.sql, sql/rental-booking.sql and the optional sql/demo-rentals.sql. The core is an RLS-enabled subset of the repository's operator contract. It does not deploy the separate operator policies, RPCs or storage setup. Reconcile migration history with the mobile team before deploying their full module. With existing shared tables, inspect compatibility first. demo-operators.js is a one-time demo setup utility.

Supabase stores transcripts, structured drafts, pricing snapshots, bookings, assignment records and written notification history. The backend does not archive audio. OpenWA may retain message media under its own settings. The local SQLite cursor and duplicate keys must persist across restarts. Run only one listener for this prototype. Do not expose the service role key, admin token or gateway credentials. Review retention and polling scale before using beyond the demonstration.

## Verification

Run npm.cmd --prefix backend test for application tests. To also run the isolated database suite without changing application dependencies, use a temporary PGlite installation.

```powershell
npm.cmd install --prefix "$env:TEMP\dharti-booking-test" @electric-sql/pglite --ignore-scripts
$env:NODE_PATH = "$env:TEMP\dharti-booking-test\node_modules"
$env:TEST_RENTAL_DB = '1'
npm.cmd --prefix backend test
```

For a real delivery check, verify a voice reply on the farmer phone, submit once, and check for the same reference in My Bookings and admin. An accepted message is not proof it was played on the recipient's phone.
