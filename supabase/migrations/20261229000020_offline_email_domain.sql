-- মিল আড্ডা — offline member default email domain change.
-- Default placeholder is now name@miladda.rayhanabedin.tech
-- (was name@miladda.invalid). Server treats both as offline
-- placeholders: slug collisions uniquify, and they are never
-- matched to a real auth account. Run only with approval.
create or replace function public.add_offline_member(
  p_mess_id uuid, p_name text,
  p_email text default null, p_role text default 'member'
)
returns jsonb
language plpgsql security definer set search_path = public
as $$
declare
  v_id uuid := gen_random_uuid();
  v_name text := trim(coalesce(p_name, ''));
  v_email text := nullif(lower(trim(coalesce(p_email, ''))), '');
  v_role text := case when p_role = 'manager' then 'manager'
                      else 'member' end;
  v_real_id uuid;
  v_removed_id uuid;
  v_base text;
  v_suffix int := 1;
begin
  if auth.uid() is null then
    raise exception 'not_signed_in';
  end if;
  if public.mess_role_of(p_mess_id) is distinct from 'manager' then
    raise exception 'manager_only';
  end if;
  if v_name = '' then
    raise exception 'member_name_required';
  end if;
  if v_email is not null
     and v_email !~ '^[^@\s]+@[^@\s]+\.[^@\s]+$' then
    raise exception 'invalid_email';
  end if;
  if v_email is not null then
    -- Placeholder emails (legacy .invalid and the new
    -- name@miladda.rayhanabedin.tech default) are offline
    -- members, never matched to a real auth account.
    if v_email not like '%.invalid'
       and v_email not like '%@miladda.rayhanabedin.tech' then
      select id into v_real_id from auth.users
      where lower(email) = v_email limit 1;
    end if;
    if v_real_id is not null then
      if exists (
        select 1 from public.mess_members
        where user_id = v_real_id and status in ('active', 'pending')
      ) then
        raise exception 'member_already_in_mess';
      end if;
      insert into public.mess_members (mess_id, user_id, role, status)
      values (p_mess_id, v_real_id, v_role, 'active')
      on conflict (mess_id, user_id)
      do update set role = excluded.role, status = 'active';
      return jsonb_build_object(
        'id', v_real_id, 'name', v_name, 'is_offline', false,
        'email', v_email, 'role', v_role
      );
    end if;
    if v_email like '%.invalid'
       or v_email like '%@miladda.rayhanabedin.tech' then
      -- Placeholder: never fail on a slug collision, uniquify.
      v_base := split_part(v_email, '@', 1);
      while exists (
        select 1 from public.profiles pr
        join public.mess_members mm on mm.user_id = pr.id
        where pr.is_offline and lower(pr.email) = v_email
          and mm.status in ('active', 'pending')
      ) loop
        v_suffix := v_suffix + 1;
        v_email := v_base || '-' || v_suffix || '@' ||
                   split_part(v_email, '@', 2);
      end loop;
    else
      if exists (
        select 1 from public.profiles pr
        join public.mess_members mm on mm.user_id = pr.id
        where pr.is_offline and lower(pr.email) = v_email
          and mm.status in ('active', 'pending')
      ) then
        raise exception 'member_already_in_mess';
      end if;
      -- Removed from this mess before: reactivate the same
      -- profile so old entries stay with this member.
      select pr.id into v_removed_id
      from public.profiles pr
      join public.mess_members mm on mm.user_id = pr.id
      where pr.is_offline and lower(pr.email) = v_email
        and mm.mess_id = p_mess_id and mm.status = 'removed'
      limit 1;
      if v_removed_id is not null then
        update public.profiles set full_name = v_name
        where id = v_removed_id;
        update public.mess_members
        set role = v_role, status = 'active'
        where mess_id = p_mess_id and user_id = v_removed_id;
        return jsonb_build_object(
          'id', v_removed_id, 'name', v_name, 'is_offline', true,
          'email', v_email, 'role', v_role
        );
      end if;
    end if;
  end if;
  insert into public.profiles (id, full_name, is_offline, email)
  values (v_id, v_name, true, v_email);
  insert into public.mess_members (mess_id, user_id, role, status)
  values (p_mess_id, v_id, v_role, 'active');
  return jsonb_build_object(
    'id', v_id, 'name', v_name, 'is_offline', true,
    'email', v_email, 'role', v_role
  );
end;
$$;

grant execute on function public.add_offline_member(uuid, text, text, text)
  to authenticated;
