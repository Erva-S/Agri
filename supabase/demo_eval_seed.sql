-- Dharti Agri Rentals — Final Evaluation Demo Dataset (~290 rows, idempotent)
-- Safe to rerun: uses deterministic UUIDs and ON CONFLICT DO NOTHING.
-- Does NOT drop, truncate, delete, or modify existing records.
-- Does NOT embed any passwords (demo auth users get random hashes if created;
-- set your chosen test passwords in Supabase Studio -> Authentication -> Users).
-- Sets mechanic_alerts.delivery_status = 'accepted' so no outbound alerts fire.

do $$
declare
  v_today timestamptz;
  v_op uuid[];
  v_svc_rot uuid := '11111111-1111-1111-1111-111111111101';
  v_svc_sd  uuid := '11111111-1111-1111-1111-111111111102';
  v_svc_hrv uuid := '11111111-1111-1111-1111-111111111103';
  v_svc_trc uuid := '11111111-1111-1111-1111-111111111104';
  v_svc_clt uuid := '11111111-1111-1111-1111-111111111105';
  v_svc_spr uuid := '11111111-1111-1111-1111-111111111106';
  v_villages text[] := array['Kheda Kala','Pipariya','Sehore Road','Badi Khurd','Ramgarh','Anand','Nadiad','Borsad'];
  v_fnames text[] := array['Mahesh','Sunita','Rajesh','Dinesh','Kamlesh','Bhavesh','Kiran','Nitin','Prakash','Rekha','Suresh','Harish','Meena','Vikas','Sanjay','Geeta','Manoj','Rakesh','Anita','Govind','Ashok','Deepak','Lata','Pankaj','Ramesh','Seema','Tarun','Vijay','Yash','Kishore','Devendra','Farida','Hitesh','Jatin','Kavita','Lokesh','Mohan','Narendra','Omprakash','Priya'];
  v_lnames text[] := array['Verma','Devi','Tiwari','Chouhan','Patidar','Patel','Shah','Desai','Rathod','Solanki','Parmar','Yadav','Thakur','Prajapati','Joshi','Mehta','Bhatt','Gohil','Makwana','Vaghela'];
  v_op_names text[] := array['Ramesh Yadav','Suresh Patel','Mahendra Singh','Kailash Verma','Bhupat Desai','Jitendra Parmar','Naresh Solanki','Praful Gohil','Ranjit Chauhan','Tushar Bhatt'];
  v_i int;
  v_uid uuid;
  v_fid uuid;
  v_fld uuid;
  v_mid uuid;
  v_svc uuid;
  v_unit text;
  v_bid uuid;
  v_jid uuid;
  v_rev_id uuid;
  v_start timestamptz;
  v_end timestamptz;
  v_status text;
  v_cat text;
  v_munit text;
  v_mcode text;
  v_mname text;
  v_mmodel text;
  v_meter numeric;
  v_email text;
  v_chan text;
  v_bstatus text;
  v_acres numeric;
  v_crop text;
begin
  perform set_config('TimeZone', 'Asia/Kolkata', true);
  v_today := date_trunc('day', now() at time zone 'Asia/Kolkata') at time zone 'Asia/Kolkata';

  -- When mobile operations is installed, reuse the incremental fleet seed.
  -- Legacy fixtures below use independent UUIDs and must not duplicate assets.
  if to_regprocedure('public.mobile_seed_fleet()') is not null then
    perform public.mobile_seed_fleet();
    return;
  end if;

  -- Ensure all 6 services exist without altering existing rows
  insert into public.services (id, code, name, name_hi, billing_unit, category, hourly_rate_inr, daily_rate_inr, delivery_fee_inr, description)
  values
    (v_svc_rot, 'ROTAVATOR', 'Tractor + Rotavator', 'ट्रैक्टर + रोटावेटर', 'hourly', 'rotavators', 450, 3500, 500, 'Primary soil tilling billed by hour'),
    (v_svc_sd,  'SEED_DRILL', 'Seed Drill', 'सीड ड्रिल', 'per_acre', 'seed_drills', 380, 2900, 500, 'Precision sowing with tractor + seed drill'),
    (v_svc_hrv, 'HARVESTER', 'Combine Harvester', 'कंबाइन हार्वेस्टर', 'per_acre', 'harvesters', 1200, 9500, 500, 'Crop harvesting billed per acre'),
    (v_svc_trc, 'TRACTOR_ONLY', 'Tractor Rental (50 HP)', 'ट्रैक्टर किराया (50 HP)', 'hourly', 'tractors', 450, 3500, 500, '50 HP tractor with trained operator'),
    (v_svc_clt, 'CULTIVATOR', 'Cultivator', 'कल्टीवेटर', 'hourly', 'cultivators', 400, 3000, 500, 'Secondary tillage and weed control'),
    (v_svc_spr, 'SPRAYER', 'Power Sprayer', 'पावर स्प्रेयर', 'per_acre', 'sprayers', 350, 2600, 500, 'Crop protection spraying')
  on conflict (code) do nothing;

  -- 1. 10 Operator Auth Users (only created if missing, no static password) & Profiles
  v_op := array[]::uuid[];
  for v_i in 1..10 loop
    v_email := format('operator%s@dhartiagri.local', v_i);
    select id into v_uid from auth.users where email = v_email limit 1;
    if v_uid is null then
      v_uid := format('d0000000-0000-4000-8000-%s', lpad(v_i::text, 12, '0'))::uuid;
      insert into auth.users (
        instance_id, id, aud, role, email, encrypted_password,
        email_confirmed_at, confirmation_token, recovery_token, email_change_token_new, email_change, raw_app_meta_data, raw_user_meta_data, created_at, updated_at
      )
      values (
        '00000000-0000-0000-0000-000000000000', v_uid, 'authenticated', 'authenticated',
        v_email, crypt(encode(gen_random_bytes(18), 'hex'), gen_salt('bf')),
        now(), '', '', '', '', '{"provider":"email","providers":["email"]}'::jsonb, '{}'::jsonb, now(), now()
      )
      on conflict (id) do nothing;
      select id into v_uid from auth.users where email = v_email limit 1;
    end if;
    insert into auth.identities (provider_id, user_id, identity_data, provider, created_at, updated_at)
    select v_uid::text, v_uid, jsonb_build_object('sub', v_uid::text, 'email', v_email, 'email_verified', true, 'phone_verified', false), 'email', now(), now()
    where not exists (select 1 from auth.identities where user_id = v_uid and provider = 'email');
    v_op := array_append(v_op, v_uid);

    insert into public.profiles (id, role, full_name, phone, preferred_language, is_active)
    values (
      v_uid, 'operator', v_op_names[v_i],
      format('+9198260111%s', lpad(v_i::text, 2, '0')),
      case when v_i % 2 = 0 then 'hi' else 'en' end,
      true
    )
    on conflict (id) do nothing;
  end loop;

  -- 2. 40 Farmers (fictional names & synthetic test numbers across 8 villages)
  for v_i in 1..40 loop
    v_fid := format('d0000001-0000-4000-8000-%s', lpad(v_i::text, 12, '0'))::uuid;
    insert into public.farmers (id, full_name, phone, village, language, signup_method, phone_verified)
    values (
      v_fid,
      v_fnames[v_i] || ' ' || v_lnames[((v_i - 1) % 20) + 1],
      format('+9198260500%s', lpad(v_i::text, 2, '0')),
      v_villages[((v_i - 1) % 8) + 1],
      case when v_i % 3 = 0 then 'hi-IN' else 'en-IN' end,
      case when v_i % 4 = 0 then 'ai_call' when v_i % 4 = 1 then 'manual' else 'staff' end,
      (v_i % 4 = 0)
    )
    on conflict (id) do nothing;
  end loop;

  -- 3. 45 Fields (realistic acreage, Soybean & Wheat crops)
  for v_i in 1..45 loop
    v_fld := format('d0000002-0000-4000-8000-%s', lpad(v_i::text, 12, '0'))::uuid;
    v_fid := format('d0000001-0000-4000-8000-%s', lpad((((v_i - 1) % 40) + 1)::text, 12, '0'))::uuid;
    v_crop := case when v_i % 2 = 0 then 'Wheat' else 'Soybean' end;
    v_acres := round((2.0 + ((v_i * 7) % 10) + ((v_i % 4) * 0.25))::numeric, 2);
    insert into public.fields (id, farmer_id, name, village, area_acres, crop, landmark)
    values (
      v_fld, v_fid,
      format('Plot %s - %s Block', v_i, case when v_i % 2 = 0 then 'North' else 'East' end),
      v_villages[((v_i - 1) % 8) + 1],
      v_acres, v_crop,
      format('Near canal marker #%s', v_i)
    )
    on conflict (id) do nothing;
  end loop;

  -- 4. 20 Machines (inserted initially as available so job_equipment trigger allows linking)
  for v_i in 1..20 loop
    v_mid := format('d0000003-0000-4000-8000-%s', lpad(v_i::text, 12, '0'))::uuid;
    if v_i <= 8 then
      v_cat := 'tractor'; v_munit := 'hours';
      v_mcode := format('TRC-EV-%s', lpad(v_i::text, 2, '0'));
      v_mname := format('Mahindra Arjun 555 #%s', v_i);
      v_mmodel := 'Mahindra 555 DI';
      v_meter := 1200 + (v_i * 15.5);
    elsif v_i <= 12 then
      v_cat := 'rotavator'; v_munit := 'none';
      v_mcode := format('ROT-EV-%s', lpad((v_i - 8)::text, 2, '0'));
      v_mname := format('Shaktiman Rotavator 7ft #%s', v_i - 8);
      v_mmodel := 'Shaktiman Semi-Champion';
      v_meter := 0;
    elsif v_i <= 15 then
      v_cat := 'seed_drill'; v_munit := 'none';
      v_mcode := format('SD-EV-%s', lpad((v_i - 12)::text, 2, '0'));
      v_mname := format('National 9-Tyne Seed Drill #%s', v_i - 12);
      v_mmodel := 'National Agri SD-9';
      v_meter := 0;
    elsif v_i <= 18 then
      v_cat := 'harvester'; v_munit := 'hours';
      v_mcode := format('HRV-EV-%s', lpad((v_i - 15)::text, 2, '0'));
      v_mname := format('Kartar 4000 Harvester #%s', v_i - 15);
      v_mmodel := 'Kartar 4000 Combine';
      v_meter := 600 + ((v_i - 15) * 10.25);
    else
      v_cat := 'other'; v_munit := 'none';
      v_mcode := format('SPR-EV-%s', lpad((v_i - 18)::text, 2, '0'));
      v_mname := format('Power Sprayer #%s', v_i - 18);
      v_mmodel := 'Aspee HTP Sprayer';
      v_meter := 0;
    end if;

    insert into public.machines (id, machine_code, name, category, make_model, registration_no, last_meter_reading, meter_unit, status)
    values (
      v_mid, v_mcode, v_mname, v_cat, v_mmodel,
      case when v_munit = 'hours' then format('GJ-23-EV-%s', lpad((4500 + v_i)::text, 4, '0')) else null end,
      v_meter, v_munit, 'available'
    )
    on conflict (id) do nothing;
  end loop;

  -- 5. 45 Bookings across past, today, and upcoming dates
  for v_i in 1..45 loop
    v_bid := format('d0000004-0000-4000-8000-%s', lpad(v_i::text, 12, '0'))::uuid;
    v_fid := format('d0000001-0000-4000-8000-%s', lpad((((v_i - 1) % 40) + 1)::text, 12, '0'))::uuid;
    v_fld := format('d0000002-0000-4000-8000-%s', lpad(v_i::text, 12, '0'))::uuid;
    v_svc := case (v_i % 6)
      when 0 then v_svc_rot when 1 then v_svc_sd when 2 then v_svc_hrv
      when 3 then v_svc_trc when 4 then v_svc_clt else v_svc_spr
    end;
    v_unit := case when v_svc in (v_svc_sd, v_svc_hrv, v_svc_spr) then 'per_acre' else 'hourly' end;
    v_chan := case (v_i % 4) when 0 then 'app' when 1 then 'whatsapp' when 2 then 'ai_phone' else 'staff' end;
    if v_i <= 10 then
      v_start := v_today - make_interval(days => (11 - v_i)) + interval '8 hours';
      v_bstatus := 'completed';
    elsif v_i <= 35 then
      v_start := v_today + make_interval(days => (v_i - 10)) + interval '9 hours';
      v_bstatus := 'confirmed';
    else
      v_start := v_today + make_interval(days => (v_i - 25)) + interval '10 hours';
      v_bstatus := 'requested';
    end if;
    v_end := v_start + interval '3 hours';

    insert into public.bookings (
      id, booking_code, farmer_id, field_id, service_id, billing_unit,
      requested_slot_start, requested_slot_end, source_channel, status,
      payment_method, total_payable_inr
    )
    values (
      v_bid, format('DR-EV-%s', lpad(v_i::text, 3, '0')), v_fid, v_fld, v_svc, v_unit,
      v_start, v_end, v_chan, v_bstatus,
      case when v_i % 3 = 0 then 'UPI (GPay / PhonePe)' else 'Cash on Delivery' end,
      case when v_unit = 'hourly' then 2300 else 4200 end
    )
    on conflict (id) do nothing;
  end loop;

  -- 6. 35 Jobs + 40 job_equipment links (non-overlapping per operator)
  for v_i in 1..35 loop
    v_jid := format('d0000005-0000-4000-8000-%s', lpad(v_i::text, 12, '0'))::uuid;
    v_bid := format('d0000004-0000-4000-8000-%s', lpad(v_i::text, 12, '0'))::uuid;
    v_fid := format('d0000001-0000-4000-8000-%s', lpad((((v_i - 1) % 40) + 1)::text, 12, '0'))::uuid;
    v_fld := format('d0000002-0000-4000-8000-%s', lpad(v_i::text, 12, '0'))::uuid;

    if v_i = 1 then
      -- Scenario 1: Assigned Tractor + Rotavator job for operator1 TODAY
      v_uid := v_op[1]; v_svc := v_svc_rot; v_unit := 'hourly'; v_status := 'assigned';
      v_start := v_today + interval '10 hours 30 minutes'; v_end := v_today + interval '13 hours 30 minutes';
    elsif v_i = 2 then
      -- Scenario 2: Active job with diesel & downtime logs for operator1 TODAY
      v_uid := v_op[1]; v_svc := v_svc_rot; v_unit := 'hourly'; v_status := 'in_progress';
      v_start := v_today + interval '6 hours 30 minutes'; v_end := v_today + interval '10 hours';
    elsif v_i = 3 then
      -- Scenario 3: Seed Drill job (tractor + drill + operator1) TODAY
      v_uid := v_op[1]; v_svc := v_svc_sd; v_unit := 'per_acre'; v_status := 'assigned';
      v_start := v_today + interval '14 hours'; v_end := v_today + interval '17 hours 30 minutes';
    elsif v_i = 4 then
      -- Scenario 4: Completed job with meter readings, acres & farmer confirmation
      v_uid := v_op[1]; v_svc := v_svc_rot; v_unit := 'hourly'; v_status := 'completed';
      v_start := v_today - interval '1 day' + interval '8 hours'; v_end := v_today - interval '1 day' + interval '12 hours';
    elsif v_i = 5 then
      -- Scenario 5: Paused Combine Harvester breakdown job (unavailable HRV-EV-03)
      v_uid := v_op[1]; v_svc := v_svc_hrv; v_unit := 'per_acre'; v_status := 'paused';
      v_start := v_today - interval '2 days' + interval '7 hours'; v_end := v_today - interval '2 days' + interval '11 hours';
    elsif v_i <= 13 then
      -- 8 more completed jobs (past days, spread across operators)
      v_uid := v_op[((v_i - 1) % 10) + 1]; v_svc := v_svc_trc; v_unit := 'hourly'; v_status := 'completed';
      v_start := v_today - make_interval(days => (v_i - 3)) + interval '8 hours'; v_end := v_start + interval '3 hours';
    elsif v_i <= 15 then
      -- 2 awaiting farmer confirmation
      v_uid := v_op[((v_i - 1) % 10) + 1]; v_svc := v_svc_sd; v_unit := 'per_acre'; v_status := 'awaiting_farmer_confirmation';
      v_start := v_today - interval '1 day' + interval '14 hours'; v_end := v_start + interval '3 hours';
    else
      -- 20 upcoming assigned jobs spread across operators & future days
      v_uid := v_op[((v_i - 1) % 10) + 1];
      v_svc := case (v_i % 3) when 0 then v_svc_rot when 1 then v_svc_sd else v_svc_hrv end;
      v_unit := case when v_svc = v_svc_rot then 'hourly' else 'per_acre' end;
      v_status := 'assigned';
      v_start := v_today + make_interval(days => ((v_i - 15) / 2) + 1) + interval '9 hours';
      v_end := v_start + interval '3 hours';
    end if;

    insert into public.jobs (
      id, job_code, booking_id, farmer_id, field_id, service_id, operator_id,
      scheduled_start, scheduled_end, billing_unit, status, paused_reason
    )
    values (
      v_jid, format('JOB-EV-%s', lpad(v_i::text, 2, '0')), v_bid, v_fid, v_fld, v_svc, v_uid,
      v_start, v_end, v_unit, v_status,
      case when v_i = 5 then 'Cutter bar belt snapped during harvesting' else null end
    )
    on conflict (id) do nothing;

    -- Primary machine assignment (35 rows)
    if v_i = 5 then
      v_mid := format('d0000003-0000-4000-8000-%s', lpad('18', 12, '0'))::uuid; -- HRV-EV-03
    elsif v_svc = v_svc_hrv then
      v_mid := format('d0000003-0000-4000-8000-%s', lpad((16 + (v_i % 2))::text, 12, '0'))::uuid;
    else
      v_mid := format('d0000003-0000-4000-8000-%s', lpad((((v_i - 1) % 8) + 1)::text, 12, '0'))::uuid;
    end if;
    insert into public.job_equipment (job_id, machine_id, role_label, is_primary)
    values (v_jid, v_mid, case when v_svc = v_svc_hrv then 'Combine Harvester' else 'Tractor' end, true)
    on conflict (job_id, machine_id) do nothing;

    -- Secondary implement assignment for 5 featured jobs (5 rows -> 40 total job_equipment)
    if v_i in (1, 2, 4) then
      insert into public.job_equipment (job_id, machine_id, role_label, is_primary)
      values (v_jid, 'd0000003-0000-4000-8000-000000000009'::uuid, 'Rotavator', false)
      on conflict (job_id, machine_id) do nothing;
    elsif v_i in (3, 14) then
      insert into public.job_equipment (job_id, machine_id, role_label, is_primary)
      values (v_jid, 'd0000003-0000-4000-8000-000000000013'::uuid, 'Seed Drill', false)
      on conflict (job_id, machine_id) do nothing;
    end if;
  end loop;

  -- 7. Supporting Work Logs (13), Revisions (11), Confirmations (9)
  -- Active job (JOB-EV-02)
  insert into public.job_work_logs (job_id, operator_id, meter_machine_id, start_meter_reading, started_at, billing_unit_snapshot, total_downtime_minutes)
  values ('d0000005-0000-4000-8000-000000000002', v_op[1], 'd0000003-0000-4000-8000-000000000002', 1231.00, v_today + interval '6 hours 35 minutes', 'hourly', 45)
  on conflict (job_id) do nothing;

  -- Paused breakdown job (JOB-EV-05)
  insert into public.job_work_logs (job_id, operator_id, meter_machine_id, start_meter_reading, started_at, billing_unit_snapshot, total_downtime_minutes)
  values ('d0000005-0000-4000-8000-000000000005', v_op[1], 'd0000003-0000-4000-8000-000000000018', 630.75, v_today - interval '2 days' + interval '7 hours 10 minutes', 'per_acre', 20)
  on conflict (job_id) do nothing;

  -- Completed jobs (JOB-EV-04 and JOB-EV-06..13 = 9 rows) + Awaiting (JOB-EV-14..15 = 2 rows)
  foreach v_i in array array[4,6,7,8,9,10,11,12,13,14,15] loop
    v_jid := format('d0000005-0000-4000-8000-%s', lpad(v_i::text, 12, '0'))::uuid;
    v_rev_id := format('d0000006-0000-4000-8000-%s', lpad(v_i::text, 12, '0'))::uuid;
    v_uid := case when v_i = 4 then v_op[1] else v_op[((v_i - 1) % 10) + 1] end;
    v_mid := format('d0000003-0000-4000-8000-%s', lpad((((v_i - 1) % 8) + 1)::text, 12, '0'))::uuid;
    v_unit := case when v_i in (14,15) then 'per_acre' else 'hourly' end;
    v_start := v_today - make_interval(days => greatest(1, v_i - 3)) + interval '8 hours';
    v_end := v_start + interval '3 hours 30 minutes';

    insert into public.job_work_logs (
      job_id, operator_id, meter_machine_id, start_meter_reading, started_at,
      end_meter_reading, ended_at, actual_acres, work_notes, completion_photo_path,
      meter_hours, total_downtime_minutes, billing_unit_snapshot, current_revision_version
    )
    values (
      v_jid, v_uid, v_mid, 1200 + v_i, v_start, 1203.50 + v_i, v_end, 4.25,
      'Completed cleanly for demo evaluation.', format('demo-eval/job-%s/done.jpg', v_i),
      3.50, case when v_i = 4 then 30 else 0 end, v_unit, 1
    )
    on conflict (job_id) do nothing;

    insert into public.job_work_revisions (
      id, job_id, revision_version, operator_id, meter_machine_id, start_meter_reading,
      end_meter_reading, meter_hours, total_downtime_minutes, actual_acres, work_notes,
      completion_photo_path, billing_unit_snapshot, started_at, ended_at, service_name,
      service_name_hi, submitted_at, client_request_id
    )
    values (
      v_rev_id, v_jid, 1, v_uid, v_mid, 1200 + v_i, 1203.50 + v_i, 3.50,
      case when v_i = 4 then 30 else 0 end, 4.25, 'Completed cleanly for demo evaluation.',
      format('demo-eval/job-%s/done.jpg', v_i), v_unit, v_start, v_end,
      case when v_unit = 'per_acre' then 'Seed Drill' else 'Tractor + Rotavator' end,
      case when v_unit = 'per_acre' then 'सीड ड्रिल' else 'ट्रैक्टर + रोटावेटर' end,
      v_end, format('d0000007-0000-4000-8000-%s', lpad(v_i::text, 12, '0'))::uuid
    )
    on conflict (id) do nothing;

    if v_i <= 13 then
      insert into public.job_confirmations (
        id, job_id, revision_id, revision_version, operator_id, decision,
        confirmed_by_channel, confirmed_snapshot, confirmed_at, client_request_id
      )
      values (
        format('d0000008-0000-4000-8000-%s', lpad(v_i::text, 12, '0'))::uuid,
        v_jid, v_rev_id, 1, v_uid, 'confirmed', 'operator_device',
        jsonb_build_object('revision_version',1,'meter_hours',3.50,'actual_acres',4.25,'billing_unit',v_unit),
        v_end + interval '5 minutes',
        format('d0000009-0000-4000-8000-%s', lpad(v_i::text, 12, '0'))::uuid
      )
      on conflict (id) do nothing;
    end if;
  end loop;

  -- 8. 8 Downtime Logs
  insert into public.job_downtime_logs (id, job_id, machine_id, operator_id, reason, duration_minutes, started_at, client_request_id)
  values
    ('d0000010-0000-4000-8000-000000000001', 'd0000005-0000-4000-8000-000000000002', 'd0000003-0000-4000-8000-000000000002', v_op[1], 'Tractor stuck in wet soil', 45, v_today + interval '7 hours 30 minutes', 'd0000011-0000-4000-8000-000000000001'),
    ('d0000010-0000-4000-8000-000000000002', 'd0000005-0000-4000-8000-000000000004', 'd0000003-0000-4000-8000-000000000004', v_op[1], 'Rotavator blade tightening', 30, v_today - interval '1 day' + interval '9 hours 30 minutes', 'd0000011-0000-4000-8000-000000000002'),
    ('d0000010-0000-4000-8000-000000000003', 'd0000005-0000-4000-8000-000000000005', 'd0000003-0000-4000-8000-000000000018', v_op[1], 'Belt inspection before snap', 20, v_today - interval '2 days' + interval '8 hours', 'd0000011-0000-4000-8000-000000000003'),
    ('d0000010-0000-4000-8000-000000000004', 'd0000005-0000-4000-8000-000000000006', 'd0000003-0000-4000-8000-000000000006', v_op[6], 'Waiting for farmer gate key', 15, v_today - interval '3 days' + interval '8 hours 15 minutes', 'd0000011-0000-4000-8000-000000000004'),
    ('d0000010-0000-4000-8000-000000000005', 'd0000005-0000-4000-8000-000000000007', 'd0000003-0000-4000-8000-000000000007', v_op[7], 'Light rain pause', 25, v_today - interval '4 days' + interval '9 hours', 'd0000011-0000-4000-8000-000000000005'),
    ('d0000010-0000-4000-8000-000000000006', 'd0000005-0000-4000-8000-000000000008', 'd0000003-0000-4000-8000-000000000008', v_op[8], 'Air filter cleaning', 15, v_today - interval '5 days' + interval '10 hours', 'd0000011-0000-4000-8000-000000000006'),
    ('d0000010-0000-4000-8000-000000000007', 'd0000005-0000-4000-8000-000000000009', 'd0000003-0000-4000-8000-000000000001', v_op[9], 'Coolant top-up', 10, v_today - interval '6 days' + interval '9 hours 30 minutes', 'd0000011-0000-4000-8000-000000000007'),
    ('d0000010-0000-4000-8000-000000000008', 'd0000005-0000-4000-8000-000000000010', 'd0000003-0000-4000-8000-000000000002', v_op[10], 'Field boundary marker shift', 20, v_today - interval '7 days' + interval '8 hours 45 minutes', 'd0000011-0000-4000-8000-000000000008')
  on conflict (id) do nothing;

  -- 9. 10 Fuel Logs (aligned to each job's assigned machine and operator)
  for v_i in 1..10 loop
    insert into public.job_fuel_logs (id, job_id, machine_id, operator_id, litres, filled_at, cost_inr, note, client_request_id)
    values (
      format('d0000012-0000-4000-8000-%s', lpad(v_i::text, 12, '0'))::uuid,
      case when v_i <= 2 then 'd0000005-0000-4000-8000-000000000002'::uuid
           when v_i = 3 then 'd0000005-0000-4000-8000-000000000005'::uuid
           else format('d0000005-0000-4000-8000-%s', lpad((v_i + 2)::text, 12, '0'))::uuid end,
      case when v_i <= 2 then 'd0000003-0000-4000-8000-000000000002'::uuid
           when v_i = 3 then 'd0000003-0000-4000-8000-000000000018'::uuid
           else format('d0000003-0000-4000-8000-%s', lpad((((v_i + 1) % 8) + 1)::text, 12, '0'))::uuid end,
      case when v_i <= 3 then v_op[1] else v_op[((v_i + 1) % 10) + 1] end,
      round((15.0 + (v_i * 2.5))::numeric, 2),
      v_today - make_interval(days => (v_i - 1)) + interval '7 hours',
      round(((15.0 + (v_i * 2.5)) * 93)::numeric, 2),
      'Diesel fill recorded for demo evaluation',
      format('d0000013-0000-4000-8000-%s', lpad(v_i::text, 12, '0'))::uuid
    )
    on conflict (id) do nothing;
  end loop;

  -- 10. 2 Breakdowns + 2 Mechanic Alerts (marked 'accepted' so worker NEVER sends real outbound alerts)
  insert into public.machine_breakdowns (
    id, job_id, machine_id, machine_label, operator_id, meter_reading, description,
    can_continue, job_paused, status, progress_notes, acres_completed, client_request_id, reported_at
  )
  values
    ('d0000014-0000-4000-8000-000000000001', 'd0000005-0000-4000-8000-000000000005', 'd0000003-0000-4000-8000-000000000018', 'HRV-EV-03 · Kartar 4000 Harvester #3', v_op[1], 632.50, 'Cutter bar belt snapped during harvesting', false, true, 'reported', 'North strip partially cut', 2.25, 'd0000015-0000-4000-8000-000000000001', v_today - interval '2 days' + interval '9 hours'),
    ('d0000014-0000-4000-8000-000000000002', 'd0000005-0000-4000-8000-000000000002', 'd0000003-0000-4000-8000-000000000002', 'TRC-EV-02 · Mahindra Arjun 555 #2', v_op[1], 1232.00, 'Minor headlight loose wire (work continued)', true, false, 'resolved', 'Secured temporarily', 1.50, 'd0000015-0000-4000-8000-000000000002', v_today + interval '8 hours')
  on conflict (id) do nothing;

  insert into public.mechanic_alerts (breakdown_id, payload, delivery_status, attempts, accepted_at)
  values
    ('d0000014-0000-4000-8000-000000000001', jsonb_build_object('breakdown_id','d0000014-0000-4000-8000-000000000001','job_code','JOB-EV-05','issue','Cutter bar belt snapped during harvesting','work_stopped',true,'demo_suppressed',true), 'accepted', 1, now()),
    ('d0000014-0000-4000-8000-000000000002', jsonb_build_object('breakdown_id','d0000014-0000-4000-8000-000000000002','job_code','JOB-EV-02','issue','Minor headlight loose wire','work_stopped',false,'demo_suppressed',true), 'accepted', 1, now())
  on conflict (breakdown_id) do nothing;

  -- Mark HRV-EV-03 unavailable and TRC-EV-02 in_use for consistent availability state
  update public.machines set status = 'unavailable', last_meter_reading = greatest(last_meter_reading, 632.50)
    where id = 'd0000003-0000-4000-8000-000000000018';
  update public.machines set status = 'in_use', last_meter_reading = greatest(last_meter_reading, 1232.00)
    where id = 'd0000003-0000-4000-8000-000000000002';
end $$;
