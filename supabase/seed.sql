-- Dharti Agri Rentals - Development Seed Data (Operator Module)
--
-- PREREQUISITE:
-- Create two Auth users in Supabase Studio (or via Admin API) BEFORE running this seed:
--   1. operator1@dhartiagri.local (Primary test operator)
--   2. operator2@dhartiagri.local (Second operator, used to verify RLS denial)
-- Look up the Auth IDs by email. Use Indian local time for the schedule.

do $$
declare
  v_op1 uuid;
  v_op2 uuid;
begin
  perform set_config('TimeZone', 'Asia/Kolkata', true);
  select id into v_op1 from auth.users where email = 'operator1@dhartiagri.local' limit 1;
  select id into v_op2 from auth.users where email = 'operator2@dhartiagri.local' limit 1;

  if v_op1 is null then
    raise exception 'Create auth user operator1@dhartiagri.local before running seed.sql';
  end if;

  if v_op2 is null then
    raise exception 'Create auth user operator2@dhartiagri.local before running seed.sql';
  end if;

  -- Profiles
  insert into public.profiles (id, role, full_name, phone, preferred_language, is_active)
  values (v_op1, 'operator', 'Ramesh Yadav', '+919826011101', 'en', true)
  on conflict (id) do update
    set role = excluded.role, full_name = excluded.full_name, is_active = true;

  if v_op2 is not null then
    insert into public.profiles (id, role, full_name, phone, preferred_language, is_active)
    values (v_op2, 'operator', 'Suresh Patel', '+919826011102', 'hi', true)
    on conflict (id) do update
      set role = excluded.role, full_name = excluded.full_name, is_active = true;
  end if;

  -- Services
  insert into public.services (id, code, name, name_hi, billing_unit, description)
  values
    ('11111111-1111-1111-1111-111111111101', 'ROTAVATOR', 'Tractor + Rotavator', 'ट्रैक्टर + रोटावेटर', 'hourly', 'Primary soil tilling billed by hour'),
    ('11111111-1111-1111-1111-111111111102', 'SEED_DRILL', 'Seed Drill', 'सीड ड्रिल', 'per_acre', 'Precision sowing with tractor + seed drill'),
    ('11111111-1111-1111-1111-111111111103', 'HARVESTER', 'Combine Harvester', 'कंबाइन हार्वेस्टर', 'per_acre', 'Crop harvesting billed per acre')
  on conflict (id) do nothing;

  -- Farmers
  insert into public.farmers (id, full_name, phone, village)
  values
    ('22222222-2222-2222-2222-222222222201', 'Mahesh Verma', '+919826022201', 'Kheda Kala'),
    ('22222222-2222-2222-2222-222222222202', 'Sunita Devi', '+919826022202', 'Pipariya'),
    ('22222222-2222-2222-2222-222222222203', 'Rajesh Tiwari', '+919826022203', 'Sehore Road'),
    ('22222222-2222-2222-2222-222222222204', 'Dinesh Chouhan', '+919826022204', 'Badi Khurd')
  on conflict (id) do nothing;

  -- Fields
  insert into public.fields (id, farmer_id, name, village, area_acres, crop, landmark)
  values
    ('33333333-3333-3333-3333-333333333301', '22222222-2222-2222-2222-222222222201', 'East Canal Plot', 'Kheda Kala', 4.50, 'Soybean', 'Near Hanuman temple'),
    ('33333333-3333-3333-3333-333333333302', '22222222-2222-2222-2222-222222222202', 'Boring Well Field', 'Pipariya', 6.25, 'Wheat', 'Opposite water tank'),
    ('33333333-3333-3333-3333-333333333303', '22222222-2222-2222-2222-222222222203', 'Highway South Block', 'Sehore Road', 8.00, 'Paddy', 'Behind petrol pump'),
    ('33333333-3333-3333-3333-333333333304', '22222222-2222-2222-2222-222222222204', 'River Side Plot', 'Badi Khurd', 5.00, 'Gram', 'Near culvert')
  on conflict (id) do nothing;

  -- Machines
  insert into public.machines (id, machine_code, name, category, make_model, registration_no, last_meter_reading, meter_unit, status)
  values
    ('44444444-4444-4444-4444-444444444401', 'TRC-01', 'Mahindra Arjun 555', 'tractor', 'Mahindra 555 DI', 'MP-04-AB-1021', 1245.50, 'hours', 'available'),
    ('44444444-4444-4444-4444-444444444402', 'ROT-01', 'Shaktiman Rotavator 7ft', 'rotavator', 'Shaktiman Semi-Champion', null, 0.00, 'none', 'available'),
    ('44444444-4444-4444-4444-444444444403', 'TRC-02', 'Swaraj 744 FE', 'tractor', 'Swaraj 744 FE', 'MP-04-CD-4412', 882.00, 'hours', 'available'),
    ('44444444-4444-4444-4444-444444444404', 'SD-02', 'National 9-Tyne Seed Drill', 'seed_drill', 'National Agri SD-9', null, 0.00, 'none', 'available'),
    ('44444444-4444-4444-4444-444444444405', 'HRV-01', 'Kartar 4000 Harvester', 'harvester', 'Kartar 4000 Combine', 'MP-04-HR-9001', 610.25, 'hours', 'in_use')
  on conflict (id) do nothing;

  -- Bookings
  insert into public.bookings (id, booking_code, farmer_id, field_id, service_id, billing_unit, requested_slot_start, requested_slot_end, source_channel, status)
  values
    ('55555555-5555-5555-5555-555555555501', 'BK-1001', '22222222-2222-2222-2222-222222222201', '33333333-3333-3333-3333-333333333301', '11111111-1111-1111-1111-111111111101', 'hourly', date_trunc('day', now()) + interval '8 hours', date_trunc('day', now()) + interval '12 hours', 'whatsapp', 'confirmed'),
    ('55555555-5555-5555-5555-555555555502', 'BK-1002', '22222222-2222-2222-2222-222222222202', '33333333-3333-3333-3333-333333333302', '11111111-1111-1111-1111-111111111102', 'per_acre', date_trunc('day', now()) + interval '13 hours', date_trunc('day', now()) + interval '17 hours', 'ai_phone', 'confirmed'),
    ('55555555-5555-5555-5555-555555555503', 'BK-1003', '22222222-2222-2222-2222-222222222203', '33333333-3333-3333-3333-333333333303', '11111111-1111-1111-1111-111111111103', 'per_acre', date_trunc('day', now()) + interval '7 hours', date_trunc('day', now()) + interval '11 hours', 'staff', 'confirmed'),
    ('55555555-5555-5555-5555-555555555504', 'BK-1004', '22222222-2222-2222-2222-222222222204', '33333333-3333-3333-3333-333333333304', '11111111-1111-1111-1111-111111111101', 'hourly', date_trunc('day', now()) + interval '1 day 9 hours', date_trunc('day', now()) + interval '1 day 13 hours', 'farmer_app', 'confirmed')
  on conflict (id) do nothing;

  -- Jobs for operator 1
  insert into public.jobs (id, job_code, booking_id, farmer_id, field_id, service_id, operator_id, scheduled_start, scheduled_end, billing_unit, status, staff_note)
  values
    -- Today: Hourly Tractor + Rotavator (assigned)
    ('66666666-6666-6666-6666-666666666601', 'JOB-101', '55555555-5555-5555-5555-555555555501', '22222222-2222-2222-2222-222222222201', '33333333-3333-3333-3333-333333333301', '11111111-1111-1111-1111-111111111101', v_op1, date_trunc('day', now()) + interval '8 hours', date_trunc('day', now()) + interval '12 hours', 'hourly', 'assigned', 'Check rotavator blade bolts before entering field.'),
    -- Today: Per-acre Seed Drill with Tractor + Seed Drill (assigned)
    ('66666666-6666-6666-6666-666666666602', 'JOB-102', '55555555-5555-5555-5555-555555555502', '22222222-2222-2222-2222-222222222202', '33333333-3333-3333-3333-333333333302', '11111111-1111-1111-1111-111111111102', v_op1, date_trunc('day', now()) + interval '13 hours', date_trunc('day', now()) + interval '17 hours', 'per_acre', 'assigned', 'Multi-equipment job: select tractor for diesel fills.'),
    -- Today: Active Harvester job ready to test breakdown
    ('66666666-6666-6666-6666-666666666603', 'JOB-103', '55555555-5555-5555-5555-555555555503', '22222222-2222-2222-2222-222222222203', '33333333-3333-3333-3333-333333333303', '11111111-1111-1111-1111-111111111103', v_op1, date_trunc('day', now()) + interval '7 hours', date_trunc('day', now()) + interval '11 hours', 'per_acre', 'in_progress', 'Cutter bar belt showed wear during morning check.'),
    -- Upcoming: Tomorrow hourly job
    ('66666666-6666-6666-6666-666666666604', 'JOB-104', '55555555-5555-5555-5555-555555555504', '22222222-2222-2222-2222-222222222204', '33333333-3333-3333-3333-333333333304', '11111111-1111-1111-1111-111111111101', v_op1, date_trunc('day', now()) + interval '1 day 9 hours', date_trunc('day', now()) + interval '1 day 13 hours', 'hourly', 'assigned', null)
  on conflict (id) do nothing;

  -- Fresh stop-report scenario. Keep the existing active JOB-103 intact.
  insert into public.machines (id,machine_code,name,category,make_model,last_meter_reading)
  values ('44444444-4444-4444-4444-444444444406','HRV-02','Kartar 4000 #2','harvester','Kartar 4000 Combine',410.25)
  on conflict (id) do nothing;

  insert into public.jobs (id,job_code,farmer_id,field_id,service_id,operator_id,scheduled_start,scheduled_end,billing_unit)
  values ('66666666-6666-6666-6666-666666666606','JOB-106',
    '22222222-2222-2222-2222-222222222204','33333333-3333-3333-3333-333333333304',
    '11111111-1111-1111-1111-111111111103',v_op1,
    date_trunc('day', now()) + interval '16 hours',date_trunc('day', now()) + interval '19 hours','per_acre')
  on conflict (id) do nothing;

  -- Equipment assignments
  insert into public.job_equipment (job_id, machine_id, role_label, is_primary)
  values
    ('66666666-6666-6666-6666-666666666606','44444444-4444-4444-4444-444444444406','Combine Harvester',true),
    ('66666666-6666-6666-6666-666666666601', '44444444-4444-4444-4444-444444444401', 'Tractor', true),
    ('66666666-6666-6666-6666-666666666601', '44444444-4444-4444-4444-444444444402', 'Rotavator', false),
    ('66666666-6666-6666-6666-666666666602', '44444444-4444-4444-4444-444444444403', 'Tractor', true),
    ('66666666-6666-6666-6666-666666666602', '44444444-4444-4444-4444-444444444404', 'Seed Drill', false),
    ('66666666-6666-6666-6666-666666666603', '44444444-4444-4444-4444-444444444405', 'Combine Harvester', true),
    ('66666666-6666-6666-6666-666666666604', '44444444-4444-4444-4444-444444444401', 'Tractor', true),
    ('66666666-6666-6666-6666-666666666604', '44444444-4444-4444-4444-444444444402', 'Rotavator', false)
  on conflict (job_id, machine_id) do nothing;

  -- Active work log for JOB-103 (Harvester)
  insert into public.job_work_logs (job_id, operator_id, start_meter_reading, started_at, billing_unit_snapshot, total_downtime_minutes)
  values ('66666666-6666-6666-6666-666666666603', v_op1, 610.25, date_trunc('day', now()) + interval '7 hours 15 minutes', 'per_acre', 0)
  on conflict (job_id) do nothing;

  -- Pre-logged diesel fill on JOB-103 so breakdown preserves existing logs
  insert into public.job_fuel_logs (job_id, machine_id, operator_id, litres, filled_at, cost_inr, note, client_request_id)
  values (
    '66666666-6666-6666-6666-666666666603',
    '44444444-4444-4444-4444-444444444405',
    v_op1, 35.00, date_trunc('day', now()) + interval '7 hours 30 minutes', 3255.00, 'Morning tank top-up',
    '77777777-7777-7777-7777-777777777701'
  )
  on conflict (client_request_id) do nothing;

  -- Another operator's job (for RLS denial verification)
  if v_op2 is not null then
    insert into public.jobs (id, job_code, booking_id, farmer_id, field_id, service_id, operator_id, scheduled_start, scheduled_end, billing_unit, status)
    values (
      '66666666-6666-6666-6666-666666666699', 'JOB-999', null,
      '22222222-2222-2222-2222-222222222201', '33333333-3333-3333-3333-333333333301',
      '11111111-1111-1111-1111-111111111101', v_op2,
      date_trunc('day', now()) + interval '10 hours', date_trunc('day', now()) + interval '14 hours',
      'hourly', 'assigned'
    )
    on conflict (id) do nothing;

    insert into public.job_equipment (job_id, machine_id, role_label, is_primary)
    values ('66666666-6666-6666-6666-666666666699', '44444444-4444-4444-4444-444444444403', 'Tractor', true)
    on conflict (job_id, machine_id) do nothing;
  end if;
end;
$$;
