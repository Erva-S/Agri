-- Demo tariffs only. No existing price or inventory record is updated.
do $$
declare row record; sid uuid; mid uuid;
begin
 for row in select * from (values
 ('tractor','Tractor','ट्रैक्टर',850),('harvester','Harvester','हार्वेस्टर',2100),
 ('rotavator','Rotavator','रोटावेटर',650),('cultivator','Cultivator','कल्टीवेटर',550),
 ('seed_drill','Seed drill','बीज ड्रिल',700),('sprayer','Sprayer','स्प्रेयर',450)
 ) as x(code,label,hindi,rate)
 loop
  if exists(select from machines where machine_code='DEMO-'||row.code) then continue; end if;
  insert into services(code,name,name_hi,billing_unit) values('DEMO-'||row.code,row.label,row.hindi,'hourly') returning id into sid;
  insert into machines(machine_code,name,category,make_model) values('DEMO-'||row.code,'Demo '||row.label,
   case when row.code in ('cultivator','sprayer') then 'other' else row.code end,'Demo') returning id into mid;
  insert into rental_rates(machine_id,service_id,hourly,demo) values(mid,sid,row.rate,true);
 end loop;
end $$;
