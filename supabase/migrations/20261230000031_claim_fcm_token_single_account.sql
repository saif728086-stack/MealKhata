-- One phone, one account for push: claiming this device's
-- FCM token for the signed-in account removes the same token
-- from every other profile, so switching accounts on one
-- phone never delivers both accounts' notifications here.
-- RLS only lets a user update their own profile, hence a
-- security-definer RPC scoped to the exact token value.
create or replace function public.claim_fcm_token(p_token text)
returns boolean
language plpgsql
security definer
set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
begin
  if v_uid is null or p_token is null or length(trim(p_token)) = 0 then
    return false;
  end if;

  update public.profiles
     set fcm_token = null
   where fcm_token = p_token
     and id <> v_uid;

  insert into public.profiles (id, fcm_token)
  values (v_uid, p_token)
  on conflict (id) do update set fcm_token = excluded.fcm_token;

  return exists (
    select 1 from public.profiles
     where id = v_uid and fcm_token = p_token
  );
end;
$$;

revoke all on function public.claim_fcm_token(text) from public;
revoke all on function public.claim_fcm_token(text) from anon;
grant execute on function public.claim_fcm_token(text) to authenticated;
