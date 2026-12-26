# Dharti Agri Rentals — Operator Module Integration Contract

This document defines the minimum database and API contract between the **Operator Module** and the parallel **Farmer**, **Admin/Dispatch**, **Billing/Khata**, and **Mechanic** modules.

## 1. Shared Identifiers (Source of Truth)

| Entity | Table | Primary Key | Notes |
| --- | --- | --- | --- |
| User Profile / Role | `public.profiles` | `id` (`uuid`, = `auth.users.id`) | `role` in `('operator', 'farmer', 'staff', 'admin')` |
| Farmer | `public.farmers` | `id` (`uuid`) | Owned by Farmer/Admin modules |
| Field | `public.fields` | `id` (`uuid`) | Linked to `farmer_id`; stores `area_acres`, `crop`, `village` |
| Service | `public.services` | `id` (`uuid`) | Defines `code`, `name`, `name_hi`, `billing_unit` (`hourly` \| `per_acre`) |
| Machine | `public.machines` | `id` (`uuid`) | Tracks `last_meter_reading`, `meter_unit`, `status` |
| Booking | `public.bookings` | `id` (`uuid`) | Originated by Farmer app / WhatsApp / AI phone / Staff |
| Job | `public.jobs` | `id` (`uuid`) | Created by Staff/Dispatch; assigned to `operator_id` |
| Job Equipment | `public.job_equipment` | `id` (`uuid`) | Many-to-many link allowing Tractor + Seed Drill on one job |

> **Flagged Shared Schema Decision:** Align `billing_unit` enum/check values (`hourly`, `per_acre`), `jobs.status` lifecycle states, and `profiles.role` before running migrations against a shared team database.

## 2. Minimum Input Fields Required by the Operator App

For each job assigned to `auth.uid()`, the Operator App reads:

- `jobs`: `id`, `farmer_id`, `field_id`, `service_id`, `job_code`, `booking_id`, `operator_id`, `scheduled_start`, `scheduled_end`, `billing_unit`, `status`, `paused_reason`, `staff_note`
- `farmers`: `id`, `full_name`, `phone`, `village`
- `fields`: `id`, `name`, `village`, `area_acres`, `crop`, `landmark`
- `services`: `id`, `code`, `name`, `name_hi`, `billing_unit`
- `job_equipment` + `machines`: `machine_id`, `role_label`, `is_primary`, `machine_code`, `name`, `category`, `make_model`, `registration_no`, `last_meter_reading`, `meter_unit`, `status`

Dispatch creates a job with a unique `job_code`, matching farmer and field, an active operator profile, and an increasing timestamptz slot. The database generates `id` and defaults `status` to `assigned`. The booking link and staff note are optional. A booking alone does not assign work.

Insert one `job_equipment` row per machine with `job_id` and `machine_id`. Mark the tractor or other hour-meter machine primary. Start requires a machine with `meter_unit = 'hours'`, preferring primary then lowest machine UUID. Use `none` for unmetered implements. The server checks `last_meter_reading` and records one start per job, using server time even if a client supplies `p_started_at`. Keep the operator and equipment stable after start. Use a new job ID for a new start. Migration 000004 pins `job_work_logs.meter_machine_id` at start. Check older jobs against their assignment before migration, as earlier versions did not record the machine ID.

## Finish and review contract

Pass `p_expected_version` from `job_work_logs.current_revision_version` and nullable `p_ended_at` with the other finish parameters. Only in-progress jobs accept a new revision. The end time defaults to the previous end on correction or the server clock on first submission. Each revision snapshots the service, machine, start and end times, readings, meter hours, downtime, actual acres, notes, photo path and original billing unit. Elapsed time is the difference between timestamps. No payable time is inferred.

Only the active assigned operator may record the farmer's choice for the current pending revision. One decision per revision is enforced. The channel is `operator_device` under the operator session, without separate identity verification. For billing join the confirmed decision to its exact revision by `revision_id`. Corrections create a new revision on resubmission. The trusted machine meter advances on confirmation.


## 3. Output Records Written by the Operator App

All mutations run through idempotent Postgres RPCs accepting `p_client_request_id` (`uuid`).

| Workflow | RPC Function | Tables Written | Downstream Consumer |
| --- | --- | --- | --- |
| Start Job | `public.start_job(...)` | `job_work_logs`, `jobs`, `machines`, `operator_action_requests` | Admin dashboard, Live job tracking |
| Log Downtime | `public.log_downtime(...)` | `job_downtime_logs`, `job_work_logs`, `operator_action_requests` | Billing review (separate from meter hours) |
| Log Fuel Fill | `public.log_fuel_fill(...)` | `job_fuel_logs`, `operator_action_requests` | Fleet fuel & cost tracking |
| Submit Work for Confirmation | `public.submit_job_for_confirmation(...)` | `job_work_revisions`, `job_work_logs`, `jobs`, `machines`, `operator_action_requests` | Farmer review, Staff audit |
| Record Farmer Confirmation | `public.record_farmer_confirmation(...)` | `job_confirmations`, `jobs`, `machines`, `operator_action_requests` | Billing / Khata (only `confirmed` revisions) |
| Report Breakdown | `public.report_breakdown(...)` | `machine_breakdowns`, `mechanic_alerts`, `machines`, `jobs`, `operator_action_requests` | Mechanic / Dispatch / Admin |

### Diesel and downtime

Both logging RPCs require an active assigned operator and `jobs.status = 'in_progress'`. Generate a new `p_client_request_id` for each intentional entry and reuse it with the same inputs until acknowledged. A duplicate request returns the earlier result. Re-fetch job details for current totals.

- `log_fuel_fill` requires an assigned machine with `machines.category` equal to `tractor` or `harvester`. Supply positive `p_litres` to two decimal places and a timestamp with offset in `p_filled_at`. Optional `p_note` and `p_cost_inr` may be null.
- `log_downtime` requires a nonblank `p_reason` and positive integer `p_duration_minutes`. If supplied, `p_machine_id` must be assigned. Work logs summarize downtime in `total_downtime_minutes`. No meter or billing adjustments are made.

### Breakdown handoff

See [setup and tests](BREAKDOWNS.md). The operator RPC accepts nullable `p_meter_reading` only for unmetered equipment. Supply `p_progress_notes` and `p_acres_completed` when available. Dispatch uses `dispatch_breakdowns()` and `clear_breakdown(p_breakdown_id,p_note)`. For a replacement of the original metered machine after start, preserve the existing meter record and dispatch a new linked job for the replacement. No cross-machine meter arithmetic is defined.

### Important Billing Rule

- `job_work_logs.operator_elapsed_seconds` is computed from actual start and end timestamps. It includes pauses. Payroll, paid breaks and downtime deductions are undecided.
- The Operator App records **meter-derived hours** (`end_meter_reading - start_meter_reading`) and **logged downtime minutes** separately.
- **Approved billable hours** are intentionally NOT computed or locked inside the operator app; Billing/Staff applies the agreed rule using the latest confirmed `job_work_revisions` snapshot and `billing_unit_snapshot`.

### Correction & Audit History
- Every submission creates an immutable `job_work_revisions` row with incrementing `revision_version`.
- Each farmer response (`confirmed` or `correction_requested`) inserts a `job_confirmations` row pointing to the exact `revision_id`, `revision_version`, and JSON `confirmed_snapshot`.
- Earlier confirmations are preserved even if a correction triggers a new revision.

### Photo Storage Contract
- Bucket: `field-photos` (private, `public = false`)
- Object path: `<operator_uid>/<job_id>/<uuid>.<image-extension>`
- Access: The signed-in operator must own the job and the path prefix. Upload a fresh JPEG, PNG or WebP object for replacements. Previously issued signed URLs expire after one hour.

### Job Lifecycle States
```
assigned -> in_progress -> awaiting_farmer_confirmation -> completed
                |  ^
                v  | (staff clears / reassigns)
              paused
```
`correction_requested` transitions `awaiting_farmer_confirmation -> in_progress` for edits and requires a fresh submission + confirmation.
