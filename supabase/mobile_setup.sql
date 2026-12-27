\set ON_ERROR_STOP on
begin;
set local dharti.mobile_setup='on';
do $$ begin
 if to_regclass('public.farmer_sessions') is null or to_regclass('public.job_work_revisions') is null then
  raise exception 'Expected the mobile operator database with all migrations applied';
 end if;
end $$;
select to_regclass('public.rental_rates') is null as missing \gset
\if :missing
\ir ../backend/sql/rental-booking.sql
\ir ../backend/sql/booking-reply-language.sql
\endif
select to_regclass('public.dharti_events') is null as missing \gset
\if :missing
\ir ../backend/sql/operations.sql
\endif
select to_regprocedure('public.dharti_group(jsonb,uuid,text)') is null as missing \gset
\if :missing
\ir ../backend/sql/group-bookings.sql
\endif
alter table services drop constraint services_billing_unit_check, add constraint services_billing_unit_check check(billing_unit in ('hourly','per_day','per_acre'));
\ir mobile_bridge.sql
\ir mobile_reports.sql
\ir mobile_fleet.sql
notify pgrst,'reload schema';
commit;
