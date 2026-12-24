-- ECRAN DES NOTIFICATIONS : droits et fonctions -------------------------------
grant select on public.notifications to authenticated;

create or replace function public.unread_notification_count()
returns int language sql stable security definer set search_path = '' as $$
  select count(*)::int from public.notifications
  where user_id = auth.uid() and not is_read;
$$;

create or replace function public.mark_notifications_read()
returns void language sql security definer set search_path = '' as $$
  update public.notifications set is_read = true
  where user_id = auth.uid() and not is_read;
$$;

revoke execute on function public.unread_notification_count(), public.mark_notifications_read()
  from public, anon;
grant execute on function public.unread_notification_count(), public.mark_notifications_read()
  to authenticated;
