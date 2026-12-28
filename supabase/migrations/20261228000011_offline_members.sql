-- মিল আড্ডা — offline members
-- A member without a phone: manager adds by name only, no
-- account. The offline member is a profile row with a generated
-- uuid (is_offline = true) plus a normal mess_members row, so
-- meals, bazar, deposits, expense shares, balances, history and
-- reports all work unchanged.
-- Markers: is_offline / add_offline_member / offline member

alter table public.profiles
  add column if not exists is_offline boolean not null default false;
alter table public.profiles
  add column if not exists email text;

-- Offline uuids have no auth.users row, so the foreign keys to
-- auth.users on the member columns must go. Constraint names are
-- looked up in pg_constraint, never guessed. Only FKs whose
-- referenced table is auth.users and whose column is listed here
-- are dropped; created_by columns keep their FK (always a real
-- signed-in user).
do $$
declare
  r record;
begin
  for r in
    select c.conname, t.relname as table_name
    from pg_constraint c
    join pg_class t on t.oid = c.conrelid
    join pg_namespace n on n.oid = t.relnamespace
    join pg_class rt on rt.oid = c.confrelid
    join pg_namespace rn on rn.oid = rt.relnamespace
    join pg_attribute a
      on a.attrelid = c.conrelid and a.attnum = any (c.conkey)
    where c.contype = 'f'
      and n.nspname = 'public'
      and rn.nspname = 'auth' and rt.relname = 'users'
      and (t.relname, a.attname) in (
        ('profiles', 'id'),
        ('mess_members', 'user_id'),
        ('meal_entries', 'user_id'),
        ('bazar_entries', 'buyer_id'),
        ('deposits', 'user_id'),
        ('expense_shares', 'user_id'),
        ('bazar_duties', 'user_id'),
        ('meal_requests', 'user_id')
      )
  loop
    execute format(
      'alter table public.%I drop constraint %I',
      r.table_name, r.conname
    );
  end loop;
end;
$$;

-- Manager adds a member by name. If the email belongs to a
-- real account, that account is added directly (it sees the
-- mess on login). One email = one mess: a real user already
-- active/pending anywhere, or an offline profile with the
-- same email in another mess, raises already_in_mess.
drop function if exists public.add_offline_member(uuid, text);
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
  if v_email is not null then
    select id into v_real_id from auth.users
    where lower(email) = v_email limit 1;
    if v_real_id is not null then
      if exists (
        select 1 from public.mess_members
        where user_id = v_real_id and status in ('active', 'pending')
      ) then
        raise exception 'already_in_mess';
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
    if exists (
      select 1 from public.profiles pr
      join public.mess_members mm on mm.user_id = pr.id
      where pr.is_offline and lower(pr.email) = v_email
        and mm.status in ('active', 'pending')
    ) then
      raise exception 'already_in_mess';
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

-- After login: if an offline profile carries my email, its
-- membership and entries become mine. Skipped when I already
-- belong to a mess (one email = one mess).
create or replace function public.claim_offline_memberships()
returns jsonb
language plpgsql security definer set search_path = public
as $$
declare
  v_me uuid := auth.uid();
  v_email text;
  v_off record;
  v_claimed int := 0;
begin
  if v_me is null then
    raise exception 'not_signed_in';
  end if;
  if exists (
    select 1 from public.mess_members
    where user_id = v_me and status in ('active', 'pending')
  ) then
    return jsonb_build_object('claimed', 0, 'skipped', true);
  end if;
  select lower(email) into v_email from auth.users where id = v_me;
  if v_email is null then
    return jsonb_build_object('claimed', 0);
  end if;
  for v_off in
    select pr.id from public.profiles pr
    where pr.is_offline and lower(pr.email) = v_email
  loop
    update public.mess_members set user_id = v_me
    where user_id = v_off.id;
    update public.meal_entries set user_id = v_me
    where user_id = v_off.id;
    update public.bazar_entries set buyer_id = v_me
    where buyer_id = v_off.id;
    update public.deposits set user_id = v_me
    where user_id = v_off.id;
    update public.expense_shares set user_id = v_me
    where user_id = v_off.id;
    update public.bazar_duties set user_id = v_me
    where user_id = v_off.id;
    update public.meal_requests set user_id = v_me
    where user_id = v_off.id;
    delete from public.profiles where id = v_off.id;
    v_claimed := v_claimed + 1;
    exit; -- one mess only
  end loop;
  return jsonb_build_object('claimed', v_claimed);
end;
$$;

grant execute on function public.claim_offline_memberships()
  to authenticated;

-- remove_member already works for offline members (it only
-- updates mess_members status); recreated unchanged so this
-- migration is self-contained.
create or replace function public.remove_member(
  p_mess_id uuid, p_user_id uuid
)
returns jsonb
language plpgsql security definer set search_path = public
as $$
begin
  if public.mess_role_of(p_mess_id) is distinct from 'manager' then
    raise exception 'manager_only';
  end if;
  if p_user_id = auth.uid() then
    raise exception 'cannot_remove_self';
  end if;
  update public.mess_members set status = 'removed'
  where mess_id = p_mess_id and user_id = p_user_id and status = 'active';
  if not found then
    raise exception 'member_not_found';
  end if;
  return jsonb_build_object('removed', true);
end;
$$;

grant execute on function public.remove_member(uuid, uuid)
  to authenticated;
