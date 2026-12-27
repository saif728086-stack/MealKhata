-- মিল আড্ডা (Mil Adda) — manager/member roles + one user, one mess
-- 2026-12-27, Rayhan's rules:
-- 1. No owner role. Roles are manager and member only; the mess
--    creator becomes manager.
-- 2. A user can belong to only one mess at a time, enforced
--    server-side in both RPCs.

-- Drop the old last-owner guard first, or it blocks the role update.
drop trigger if exists mess_members_last_owner on public.mess_members;
drop function if exists public.prevent_last_owner_removal() cascade;

alter table public.mess_members
  drop constraint if exists mess_members_role_check;

update public.mess_members
set role = 'manager'
where role in ('owner', 'admin');

alter table public.mess_members
  add constraint mess_members_role_check
  check (role in ('manager', 'member'));

drop policy if exists "messes: update by owner or admin" on public.messes;
drop policy if exists "messes: update by manager" on public.messes;
create policy "messes: update by manager" on public.messes
  for update using (public.mess_role_of(id) = 'manager')
  with check (public.mess_role_of(id) = 'manager');

drop policy if exists "invites: read by owner or admin" on public.mess_invites;
drop policy if exists "invites: read by manager" on public.mess_invites;
create policy "invites: read by manager" on public.mess_invites
  for select using (public.mess_role_of(mess_id) = 'manager');

create or replace function public.prevent_last_manager_removal()
returns trigger
language plpgsql security definer set search_path = public
as $$
declare
  v_managers int;
begin
  if old.role = 'manager' and old.status = 'active' then
    select count(*) into v_managers from public.mess_members
    where mess_id = old.mess_id and role = 'manager'
      and status = 'active';
    if v_managers <= 1 and (
      tg_op = 'DELETE'
      or new.role <> 'manager'
      or new.status <> 'active'
    ) then
      raise exception 'last_manager_cannot_be_removed';
    end if;
  end if;
  if tg_op = 'DELETE' then
    return old;
  end if;
  return new;
end;
$$;

drop trigger if exists mess_members_last_manager on public.mess_members;
create trigger mess_members_last_manager
  before update or delete on public.mess_members
  for each row execute function public.prevent_last_manager_removal();

create or replace function public.create_mess(
  p_name text,
  p_address text default null,
  p_description text default null
)
returns jsonb
language plpgsql security definer set search_path = public
as $$
declare
  v_mess public.messes;
  v_code text;
  v_attempt int := 0;
begin
  if auth.uid() is null then
    raise exception 'not_signed_in';
  end if;
  if exists (
    select 1 from public.mess_members
    where user_id = auth.uid() and status = 'active'
  ) then
    raise exception 'already_in_mess';
  end if;
  if p_name is null or char_length(trim(p_name)) = 0 then
    raise exception 'mess_name_required';
  end if;

  insert into public.messes (name, address, description, created_by)
  values (trim(p_name),
          nullif(trim(coalesce(p_address, '')), ''),
          nullif(trim(coalesce(p_description, '')), ''),
          auth.uid())
  returning * into v_mess;

  insert into public.mess_members (mess_id, user_id, role)
  values (v_mess.id, auth.uid(), 'manager');

  loop
    v_attempt := v_attempt + 1;
    v_code := (
      select string_agg(
        substr('ABCDEFGHJKLMNPQRSTUVWXYZ23456789',
               1 + floor(random() * 32)::int, 1), '')
      from generate_series(1, 6)
    );
    begin
      insert into public.mess_invites (mess_id, code, created_by)
      values (v_mess.id, v_code, auth.uid());
      exit;
    exception when unique_violation then
      if v_attempt >= 10 then
        raise;
      end if;
    end;
  end loop;

  return to_jsonb(v_mess) || jsonb_build_object('code', v_code);
end;
$$;


create or replace function public.join_mess(p_code text)
returns jsonb
language plpgsql security definer set search_path = public
as $$
declare
  v_invite public.mess_invites;
  v_mess public.messes;
  v_existing public.mess_members;
begin
  if auth.uid() is null then
    raise exception 'not_signed_in';
  end if;

  select * into v_invite from public.mess_invites
  where code = upper(trim(coalesce(p_code, '')))
  for update;

  if not found then
    raise exception 'mess_code_not_found';
  end if;
  if v_invite.status <> 'active'
     or (v_invite.expires_at is not null and v_invite.expires_at < now()) then
    raise exception 'mess_code_expired';
  end if;
  if v_invite.max_uses is not null
     and v_invite.use_count >= v_invite.max_uses then
    raise exception 'mess_code_expired';
  end if;

  if exists (
    select 1 from public.mess_members
    where user_id = auth.uid() and status = 'active'
      and mess_id <> v_invite.mess_id
  ) then
    raise exception 'already_in_mess';
  end if;

  select * into v_mess from public.messes where id = v_invite.mess_id;

  select * into v_existing from public.mess_members
  where mess_id = v_mess.id and user_id = auth.uid();

  if found and v_existing.status = 'active' then
    -- Already a member: no duplicate, no extra invite use.
    return to_jsonb(v_mess)
      || jsonb_build_object('code', v_invite.code,
                            'already_member', true);
  end if;

  if found then
    update public.mess_members
    set status = 'active', role = 'member', joined_at = now()
    where id = v_existing.id;
  else
    -- Invites only ever grant the member role.
    insert into public.mess_members (mess_id, user_id, role)
    values (v_mess.id, auth.uid(), 'member');
  end if;

  update public.mess_invites
  set use_count = use_count + 1
  where id = v_invite.id;

  return to_jsonb(v_mess) || jsonb_build_object('code', v_invite.code);
end;
$$;

