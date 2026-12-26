-- RLS bypass does not confer table privileges. Express uses the server role.
grant select,insert,update on public.farmers to service_role;
grant select,insert on public.call_registrations,public.farmer_sessions,
  public.fields,public.bookings to service_role;
grant select on public.services to service_role;
