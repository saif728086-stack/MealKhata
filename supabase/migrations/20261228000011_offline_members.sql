-- মিল আড্ডা — offline members
-- A member without a phone: manager adds by name only, no
-- account. The offline member is a profile row with a generated
-- uuid (is_offline = true) plus a normal mess_members row, so
-- meals, bazar, deposits, expense shares, balances, history and
-- reports all work unchanged.
-- Markers: is_offline / add_offline_member / offline member

alter table public.profiles
  add column if not exists is_offline boolean not null default false;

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

-- Manager adds an offline member by name only.
create or replace function public.add_offline_member(
  p_mess_id uuid, p_name text
)
returns jsonb
language plpgsql security definer set search_path = public
as $$
declare
  v_id uuid := gen_random_uuid();
  v_name text := trim(coalesce(p_name, ''));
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
  insert into public.profiles (id, full_name, is_offline)
  values (v_id, v_name, true);
  insert into public.mess_members (mess_id, user_id, role, status)
  values (p_mess_id, v_id, 'member', 'active');
  return jsonb_build_object(
    'id', v_id, 'name', v_name, 'is_offline', true
  );
end;
$$;

grant execute on function public.add_offline_member(uuid, text)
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
