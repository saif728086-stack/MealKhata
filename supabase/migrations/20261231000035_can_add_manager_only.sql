-- হিসাব যোগ করার অনুমতি (can_add): only the manager may
-- grant/revoke (Rayhan, 2026-12-31). A member who holds
-- the permission must not change anyone's permission.
--
-- PREPARE ONLY — do not run live without explicit approval.
--
-- The RPC from 00010 already checks manager_only, and
-- mess_members has no client UPDATE policy, so a direct
-- table update is denied by RLS. Re-assert the exact RPC
-- idempotently (in case the live copy drifted — the app
-- toggle was erroring) and stamp actor_id on the
-- notification so badge/push sender-exclusion can see
-- who granted it. The app now shows the real error
-- (manager_only / member_not_found / ...) instead of a
-- generic failure, so any remaining live drift is visible
-- from the phone.
create or replace function public.set_member_can_add(
  p_mess_id uuid,
  p_user_id uuid,
  p_can_add boolean
)
returns void
language plpgsql security definer set search_path = public
as $$
begin
  if auth.uid() is null then
    raise exception 'not_signed_in';
  end if;
  if public.mess_role_of(p_mess_id) is distinct from 'manager' then
    raise exception 'manager_only';
  end if;
  update public.mess_members
  set can_add = coalesce(p_can_add, false)
  where mess_id = p_mess_id and user_id = p_user_id
    and status = 'active';
  if not found then
    raise exception 'member_not_found';
  end if;
  insert into public.mess_notifications
    (mess_id, user_id, kind, title, body, actor_id)
  values (
    p_mess_id, p_user_id, 'permission',
    case when p_can_add then 'বিশেষ অনুমতি পেয়েছেন'
         else 'বিশেষ অনুমতি বাতিল হয়েছে' end,
    case when p_can_add
         then 'এখন আপনি ম্যানেজারের মতো মিল, বাজার, জমা ও খরচ যোগ করতে পারবেন।'
         else 'হিসাব যোগ করার বিশেষ অনুমতি আর নেই।' end,
    auth.uid()
  );
end;
$$;
grant execute on function public.set_member_can_add(uuid, uuid, boolean)
  to authenticated;
