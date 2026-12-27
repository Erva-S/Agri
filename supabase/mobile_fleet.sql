-- Development only, after mobile_setup.sql. Top up existing records by category.
create or replace function public.mobile_seed_fleet() returns void language plpgsql set search_path=public,extensions,pg_temp as $$
declare i int; u uuid; x record; n int; m machines; sid uuid; tractor uuid; idx int;
begin
 for i in 1..10 loop
  exit when (select count(*) from profiles where role='operator')>=10;
  u:=gen_random_uuid();
  insert into auth.users(instance_id,id,aud,role,email,encrypted_password,email_confirmed_at,confirmation_token,recovery_token,email_change_token_new,email_change,raw_app_meta_data,raw_user_meta_data,created_at,updated_at)
  values('00000000-0000-0000-0000-000000000000',u,'authenticated','authenticated','fleet-'||i||'@example.invalid',crypt(encode(gen_random_bytes(18),'hex'),gen_salt('bf')),now(),'','','','','{"provider":"email","providers":["email"]}','{}',now(),now());
  insert into auth.identities(provider_id,user_id,identity_data,provider,created_at,updated_at)
  values(u::text,u,jsonb_build_object('sub',u,'email','fleet-'||i||'@example.invalid'),'email',now(),now());
  insert into profiles(id,role,full_name) values(u,'operator','Fleet operator '||i);
 end loop;
 for x in select * from (values
 ('tractor','TRACTOR_ONLY','Tractor',8,450,'hourly'),
 ('seed_drill','SEED_DRILL','Seed Drill',5,900,'per_acre'),
 ('rotavator','ROTAVATOR','Tractor + Rotavator',1,1000,'hourly'),
 ('harvester','HARVESTER','Combine Harvester',2,2000,'per_acre'),
 ('other','REAPER','Straw Reaper',2,900,'per_acre'),
 ('other','BATTERY','Battery Sprayer',2,300,'per_day'),
 ('other','PUMP','Water Pump',2,300,'per_day')
 ) t(cat,code,label,target,price,basis) loop
  insert into services(code,name,name_hi,billing_unit,hourly_rate_inr,daily_rate_inr,delivery_fee_inr)
  values(x.code,x.label,x.label,x.basis,x.price,x.price,0) on conflict(code) do nothing;
  select id into sid from services where code=x.code;
  update services set hourly_rate_inr=x.price,delivery_fee_inr=0 where id=sid and id::text like '11111111-1111-1111-1111-11111111110_' and hourly_rate_inr in (450,380,1200) and delivery_fee_inr=500;
  select count(*) into n from machines where category=x.cat and (x.cat<>'other' or name ilike '%'||x.label||'%');
  for i in n+1..x.target loop
   insert into machines(machine_code,name,category,make_model,meter_unit)
   values('DAR-'||x.code||'-'||i,x.label||' '||i,x.cat,'Evaluation',case when x.cat in ('tractor','harvester') or x.code='REAPER' then 'hours' else 'none' end) on conflict do nothing;
  end loop;
  idx:=0;
  for m in select * from machines where category=x.cat and (x.cat<>'other' or name ilike '%'||x.label||'%') order by machine_code loop
   tractor:=null;
   if x.cat in ('seed_drill','rotavator') then
    select id into tractor from machines where category='tractor' order by machine_code offset idx limit 1;
    if tractor is null then continue; end if;
   end if;
   insert into rental_rates(machine_id,service_id,hourly,tariff,basis,travel_minutes,attachment)
   values(m.id,sid,x.price,x.price,x.basis,30,tractor) on conflict do nothing;
   idx:=idx+1;
  end loop;
 end loop;
-- A self-powered evaluation reaper needs an hour meter to run the operator flow.
update machines set meter_unit='hours' where machine_code in ('DAR-REAPER-1','DAR-REAPER-2')
 and make_model='Evaluation' and meter_unit='none' and last_meter_reading=0;
-- Older operations bootstraps added these two demo assets before the fleet seed.
update rental_rates r set service_id=s.id,demo=false,travel_minutes=30
 from machines asset,services s where asset.id=r.machine_id and r.demo and
 ((asset.machine_code='DEMO-web-pump' and s.code='PUMP') or (asset.machine_code='DEMO-web-reaper' and s.code='REAPER'));
end $$;
revoke all on function public.mobile_seed_fleet() from public,anon,authenticated,service_role;
