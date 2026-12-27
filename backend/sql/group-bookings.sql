-- Group requests reserve each family's slot together or fail together.
create function dharti_group(payload jsonb,token uuid,who text) returns integer language plpgsql set search_path=public,pg_temp as $$
declare
 family jsonb; req uuid; offer jsonb; f uuid; bid uuid; agreed numeric:=(payload->>'amount')::numeric;
 qty numeric; mid uuid:=(payload->>'machine')::uuid; n int:=jsonb_array_length(payload->'families');
begin
 if n not between 1 and 20 or agreed<=0 then raise exception 'Check group size and rate'; end if;
 lock table bookings,jobs,job_equipment in share row exclusive mode;
 if exists(select from dharti_events where id=token) then return 0; end if;
 if (select basis from rental_rates where machine_id=mid)='per_day' then raise exception 'Use tool checkout'; end if;
 for family in select * from jsonb_array_elements(payload->'families') loop
  select id into strict f from farmers where phone=family->>'phone';
  insert into booking_requests(farmer_id,channel,details) values(f,'web',jsonb_build_object(
   'equipment',(select name from machines where id=mid),'machine',mid,'hours',(family->>'hours')::numeric,
   'unit','Acre','area',(family->>'area')::numeric,'date',family->>'date','time',family->>'time',
   'village',payload->>'village','crop',payload->>'crop','payment','Cash','group',token)) returning id into req;
  offer:=rental_action('quote',f,req);
  if offer->>'total' is null then raise exception 'Unavailable'; end if;
  bid:=(rental_action('submit',f,req)->>'booked')::uuid;
  if bid is null then raise exception 'Could not reserve'; end if;
  qty:=case when offer->>'unit'='per_acre' then (family->>'area')::numeric else (family->>'hours')::numeric end;
  update bookings set rate=agreed,estimate=round(agreed*qty,2) where id=bid;
  update booking_requests set quote=jsonb_build_object('price',agreed,'total',round(agreed*qty,2)) where id=req;
 end loop;
 insert into dharti_events(id,kind,actor,info,amount,machine) values(token,'group',who,payload-'families',agreed,mid);
 return n;
end $$;
revoke execute on function dharti_group(jsonb,uuid,text) from public,anon,authenticated;
grant execute on function dharti_group(jsonb,uuid,text) to service_role;

create function dharti_notices() returns trigger language plpgsql set search_path=public,pg_temp as $$
declare b bookings;
begin
 if new.kind='invoice' and exists(select from machines where id=new.machine and category='harvester') then
  insert into booking_notifications(id,farmer_id,booking_id,body)
   select 'straw-'||new.booking,new.farmer,new.booking,case preferred_language
   when 'hi-IN' then 'कटाई पूरी हो गई है। स्ट्रॉ रीपर बुक करने के लिए तारीख और समय का वॉइस नोट भेजें।'
   when 'gu-IN' then 'લણણી થઈ ગઈ છે. સ્ટ્રો રીપર માટે તારીખ અને સમયનો વૉઇસ મેસેજ મોકલો.'
   when 'mr-IN' then 'कापणी पूर्ण झाली आहे. स्ट्रॉ रीपरसाठी तारीख आणि वेळेचा आवाज संदेश पाठवा.'
   else 'Harvest complete. To book a straw reaper, send a voice note requesting it with your preferred date and time.' end
   from farmers where id=new.farmer and whatsapp_consent on conflict do nothing;
 elsif new.kind in ('payment','correction') then
  select * into b from bookings where id=new.booking;
  update booking_notifications set status='superseded' where id like 'due-'||new.booking||'-%' and status in ('pending','retrying');
  insert into booking_notifications(id,farmer_id,booking_id,body)
  select 'receipt-'||new.id,new.farmer,new.booking,b.booking_code||' · '||case when new.kind='correction' then 'Reversal' else 'Payment' end||' ₹'||abs(new.amount)||' · शेष / Balance ₹'||dharti_due(b) from farmers where id=new.farmer and whatsapp_consent;
 end if;
 return new;
end $$;
create trigger dharti_notices after insert on dharti_events for each row execute function dharti_notices();
revoke execute on function dharti_notices() from public,anon,authenticated;

create function dharti_breakdown() returns trigger language plpgsql set search_path=public,pg_temp as $$
begin
 if not new.can_continue then
  insert into booking_notifications(id,farmer_id,booking_id,body)
  select 'delay-'||new.id||b.id,b.farmer_id,b.id,b.booking_code||' • मशीन खराब होने के कारण देरी हो सकती है। Equipment breakdown may delay your booking. Please contact Dharti Rental.'
  from bookings b where new.machine_id in (b.machine_id,b.attachment) and b.status in ('pending','approved') and b.requested_slot_start>now()
  and not exists(select from jobs where booking_id=b.id and id=new.job_id);
 end if;
 return new;
end $$;
create trigger dharti_breakdown after insert on machine_breakdowns for each row execute function dharti_breakdown();
revoke execute on function dharti_breakdown() from public,anon,authenticated;
