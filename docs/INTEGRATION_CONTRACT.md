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

- `jobs`: `id`, `job_code`, `booking_id`, `operator_id`, `scheduled_start`, `scheduled_end`, `billing_unit`, `status`, `paused_reason`, `staff_note`
- `farmers`: `id`, `full_name`, `phone`, `village`
- `fields`: `id`, `name`, `village`, `area_acres`, `crop`, `landmark`
- `services`: `id`, `code`, `name`, `name_hi`, `billing_unit`
- `job_equipment` + `machines`: `machine_id`, `role_label`, `is_primary`, `machine_code`, `name`, `category`, `make_model`, `registration_no`, `last_meter_reading`, `meter_unit`, `status`

## 3. Output Records Written by the Operator App

All mutations run through idempotent Postgres RPCs accepting `p_client_request_id` (`uuid`).

| Workflow | RPC Function | Tables Written | Downstream Consumer |
| --- | --- | --- | --- |
| Start Job | `public.start_job(...)` | `job_work_logs`, `jobs`, `machines`, `operator_action_requests` | Admin dashboard, Live job tracking |
| Log Downtime | `public.log_downtime(...)` | `job_downtime_logs`, `job_work_logs`, `operator_action_requests` | Billing review (separate from meter hours) |
| Log Fuel Fill | `public.log_fuel_fill(...)` | `job_fuel_logs`, `operator_action_requests` | Fleet fuel & cost tracking |
| Submit Work for Confirmation | `public.submit_job_for_confirmation(...)` | `job_work_revisions`, `job_work_logs`, `jobs`, `machines`, `operator_action_requests` | Farmer review, Staff audit |
| Record Farmer Confirmation | `public.record_farmer_confirmation(...)` | `job_confirmations`, `jobs`, `machines`, `operator_action_requests` | Billing / Khata (only `confirmed` revisions) |
| Report Breakdown | `public.report_breakdown(...)` | `machine_breakdowns`, `machines`, `jobs`, `operator_action_requests` | Mechanic / Dispatch / Admin |

### Important Billing Rule
- The Operator App records **meter-derived hours** (`end_meter_reading - start_meter_reading`) and **logged downtime minutes** separately.
- **Approved billable hours** are intentionally NOT computed or locked inside the operator app; Billing/Staff applies the agreed rule using the latest confirmed `job_work_revisions` snapshot and `billing_unit_snapshot`.

### Correction & Audit History
- Every submission creates an immutable `job_work_revisions` row with incrementing `revision_version`.
- Each farmer response (`confirmed` or `correction_requested`) inserts a `job_confirmations` row pointing to the exact `revision_id`, `revision_version`, and JSON `confirmed_snapshot`.
- Earlier confirmations are preserved even if a correction triggers a new revision.

### Photo Storage Contract
- Bucket: `field-photos` (private, `public = false`)
- Object path: `<operator_uid>/<job_id>/<timestamp>_<uuid>.jpg`
- Access: Authenticated operator scoped to their own `<operator_uid>` prefix; staff/admin/farmer modules should access via signed URLs or server-side policies once integrated.

### Job Lifecycle States
```
assigned -> in_progress -> awaiting_farmer_confirmation -> completed
                |  ^
                v  | (staff clears / reassigns)
              paused
```
`correction_requested` transitions `awaiting_farmer_confirmation -> in_progress` for edits and requires a fresh submission + confirmation.
