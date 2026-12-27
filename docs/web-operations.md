# Dharti Rental web demo

Use the Agri site on http://127.0.0.1:3000/ and the staff login at /staff-login.html. Each dashboard links to /operations.html. Farmer views use /operations.html?view=farmer. Staff must use their staff session for the new screens.

## Run locally

Open two PowerShell windows. From the Agri directory run the main application.

```powershell
Set-Location backend
$env:PORT='3000'
$env:WEBHOOK_PORT='3001'
$env:OPENWA_ENABLED='false'
npm.cmd run voice
```

In the existing separate dharti directory with the OpenWA credentials run the WhatsApp worker.

```powershell
Set-Location backend
$env:PORT='3100'
$env:WEBHOOK_PORT='3101'
$env:OPENWA_ENABLED='true'
npm.cmd run voice
```

Keep only one WhatsApp worker enabled for the shared queue. The worker requires the linked sender, OpenWA session and API key, Sarvam credentials and Supabase access. Both servers require their original local configuration. The public tunnel changes on restart. For incoming callback requests, a voice-capable number must POST to /api/missed-call on the public Agri tunnel. This signed endpoint logs the caller and declines the call. The outbound trial caller ID alone cannot configure incoming routing.

## Demo sequence

1. In Admin → Equipment review the rates, add district conversion factors and check the travel buffers. The demo factors are examples. The straw reaper rate is illustrative.
2. In Admin → Payments set a farmer credit limit before requesting Khata. In Payroll set the operator hourly rate before recording jobs.
3. In My farms save a plot and select it at checkout. Choose Cash, UPI or Khata. Submit the offer, then approve the booking from the admin dashboard. For a group, enter a line per registered farmer with phone, acres, date, time and duration. Group bookings currently use Cash and one agreed rate for the selected equipment. Overlapping requests for one machine fail together.
4. In Work start the job, log diesel and pauses, enter actual meter readings and acres, upload the field image and have the farmer confirm on screen. Adjust non-billable meter hours if the engine was off during a pause. In Tools record a deposit and issue condition, then a return with damage and refund. Cash movement and UPI checks happen outside the app.
5. In Payments record a verified amount with a reference. To correct an entry the admin approves a reversal with a reason and enters a replacement. A credit balance is calculated from completed jobs and receipts. Open Khata reservations reduce available credit.
6. Use Reports for the selected period. Season boundaries are June–October and November–May. Export the displayed report to XLSX or CSV, or use Print → Save as PDF. The operational ledger starts on deployment. It does not infer historic cash receipts.
7. The hourly reminder check queues overdue tool alerts, outstanding bills starting after one day and then weekly, and available waiting list slots. Waiting list priority is for one matching machine and start time, for up to seven days. The farmer rechecks the time before booking. Notifications require consent and a connected sender.

## Database and tests

The shared project already has backend/sql/operations.sql followed by backend/sql/group-bookings.sql. Do not run these migrations again. Test migrations against disposable PGlite with TEST_RENTAL_DB=1 and @electric-sql/pglite on NODE_PATH. Run npm.cmd test from backend. Do not point the test fixture at real customer data.

## Demo limitations

The original manual farmer sign-in does not verify ownership of an existing phone number. Staff sessions are shared by role. New operator roster entries are scheduling profiles with locked identities. Use this local demo with test data only. Before deployment add verified sign-in, individual accounts with assignment checks, production passwords and a retention policy for photos. The dashboard records payments, refunds, wages, EMIs and subsidy claims without executing bank transfers or filing government claims.
