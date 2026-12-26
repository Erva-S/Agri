alter table public.booking_notifications add column if not exists reply_language text check (reply_language in ('hi-IN','gu-IN','mr-IN','en-IN'));
