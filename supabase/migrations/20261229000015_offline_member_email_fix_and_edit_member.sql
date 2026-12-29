-- মিল আড্ডা — offline (.invalid) member fix + edit member
-- 2026-12-29. Symptom: adding a member with the app-generated
-- placeholder email (name@miladda.invalid) fails, while a
-- personal Gmail works.
--
-- Why: add_offline_member (00011/00014) has two paths. If the
-- email belongs to a real auth account it only inserts a
-- mess_members row and returns early. An .invalid email has
-- no auth account, so it falls through to the offline path:
-- the duplicate check on profiles.is_offline, then an insert
-- into profiles with a generated uuid. Anything missing or
-- foreign on that path breaks ONLY the .invalid case:
--   * profiles.is_offline missing (documented live fact in
--     the 00014 header: the function existed without the
--     column) -> undefined_column on the duplicate check.
--   * profiles.id / mess_members.user_id still carrying the
--     FK to auth.users (00011/00014 drop them, but a partial
--     or manual run may have skipped that section) -> the
--     generated uuid has no auth.users row -> FK violation.
--   * a foreign check/unique constraint on profiles.email
--     (no migration in this repo creates one; the live DB
--     has held foreign schema before, see 00002/00014) ->
--     .invalid rejected, or a second member whose name makes
--     the same placeholder slug rejected as a duplicate.
-- The auth trigger handle_new_user is NOT involved: it fires
-- on auth.users insert, and no auth row is created here.
--
-- This migration re-applies every prerequisite idempotently,
-- removes foreign email check/unique constraints on profiles
-- (one-email-one-mess stays enforced inside the function for
-- active/pending members), accepts .invalid placeholders
-- explicitly (auto-uniquified when the slug is taken), raises
-- distinct error codes the app maps to clear Bengali, and
-- adds update_mess_member for the member edit sheet
-- (manager only; offline: name+email+role, real account:
-- name+role, email read-only).
-- Idempotent: safe to re-run.
--
-- Markers for verification before Run:
--   add_offline_member / update_mess_member / invalid_email
--   / member_already_in_mess / email_already_used
--   / email_belongs_to_account / is_offline / miladda.invalid
--
-- Verification SELECTs (run after, expect the notes):
--   select column_name from information_schema.columns
--   where table_schema = 'public' and table_name = 'profiles'
--     and column_name in ('is_offline', 'email');
--   -- expect 2 rows
--   select conname, pg_get_constraintdef(oid)
--   from pg_constraint
--   where conrelid = 'public.profiles'::regclass;
--   -- expect no check/unique mentioning email, no FK to auth
--   select proname from pg_proc
--   where pronamespace = 'public'::regnamespace
--     and proname in ('add_offline_member', 'update_mess_member',
--                     'claim_offline_memberships');
--   -- expect 3 rows
--   select pg_get_functiondef(oid) ilike '%invalid_email%'
--   from pg_proc
--   where pronamespace = 'public'::regnamespace
--     and proname = 'add_offline_member';
--   -- expect true
--
-- NOTE: needs Rayhan's approval before running (standing rule).

-- 1. Columns the offline path writes.
alter table public.profiles
  add column if not exists is_offline boolean not null default false;
alter table public.profiles
  add column if not exists email text;

-- 2. Offline uuids have no auth.users row, so the FKs to
-- auth.users on the member columns must go. Constraint names
-- are looked up in pg_constraint, never guessed (same lookup
-- as 00011/00014; created_by columns keep their FK).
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

-- 3. Foreign email validation on profiles: drop any check
-- constraint mentioning email (it may reject .invalid) and
-- any single-column unique constraint/index on email (it
-- blocks re-adding a removed member and placeholder-slug
-- collisions). The function below still enforces
-- one-email-one-mess for active/pending members, and
-- .invalid placeholders are uniquified there.
do $$
declare
  r record;
begin
  for r in
    select c.conname
    from pg_constraint c
    join pg_class t on t.oid = c.conrelid
    join pg_namespace n on n.oid = t.relnamespace
    where n.nspname = 'public'
      and t.relname = 'profiles'
      and (
        (c.contype = 'c'
         and pg_get_constraintdef(c.oid) ilike '%email%')
        or (c.contype = 'u'
            and array_length(c.conkey, 1) = 1
            and c.conkey[1] = (select attnum from pg_attribute
               where attrelid = t.oid and attname = 'email'))
      )
  loop
    execute format(
      'alter table public.profiles drop constraint %I', r.conname
    );
  end loop;

  for r in
    select i.relname as index_name
    from pg_index x
    join pg_class i on i.oid = x.indexrelid
    join pg_class t on t.oid = x.indrelid
    join pg_namespace n on n.oid = t.relnamespace
    join pg_attribute a
      on a.attrelid = t.oid and a.attname = 'email'
    where n.nspname = 'public'
      and t.relname = 'profiles'
      and x.indisunique
      and not x.indisprimary
      and x.indkey::text = a.attnum::text
  loop
    execute format('drop index if exists public.%I', r.index_name);
  end loop;
end;
$$;

-- 4. add_offline_member, fixed. Differences from 00014:
--   * malformed email raises invalid_email (.invalid is a
--     valid placeholder and is accepted on purpose);
--   * duplicate real email raises member_already_in_mess
--     (the app no longer shows the join-flow wording);
--   * a taken .invalid placeholder slug is uniquified
--     (karim@ -> karim-2@ -> ...) instead of failing;
--   * re-adding a removed offline member of THIS mess with
--     the same real email reactivates that profile, so its
--     history stays attached.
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
    select id into v_real_id from auth.users
    where lower(email) = v_email limit 1;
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
    if v_email like '%.invalid' then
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

-- 5. claim_offline_memberships, recreated as in 00014 so this
-- migration is self-contained (it references is_offline too).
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

-- 6. Edit a member (manager only). Offline member: name,
-- email and role are editable. Real account: name and role
-- only; the email is the account's own and is never changed
-- here (the app shows it read-only). Changing an offline
-- email to one that belongs to a real account is rejected
-- (email_belongs_to_account): linking an account goes
-- through remove + add, where the app confirms first.
-- Demoting the last manager is stopped by the existing
-- mess_members_last_manager trigger.
create or replace function public.update_mess_member(
  p_mess_id uuid, p_user_id uuid, p_name text,
  p_email text default null, p_role text default 'member'
)
returns jsonb
language plpgsql security definer set search_path = public
as $$
declare
  v_name text := trim(coalesce(p_name, ''));
  v_email text := nullif(lower(trim(coalesce(p_email, ''))), '');
  v_role text := case when p_role = 'manager' then 'manager'
                      else 'member' end;
  v_is_offline boolean;
  v_current_email text;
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
  if not exists (
    select 1 from public.mess_members
    where mess_id = p_mess_id and user_id = p_user_id
      and status = 'active'
  ) then
    raise exception 'member_not_found';
  end if;

  select is_offline, email into v_is_offline, v_current_email
  from public.profiles where id = p_user_id;
  if not found then
    -- Real account whose profile row is missing: create it so
    -- the name has somewhere to live.
    v_is_offline := false;
    insert into public.profiles (id, full_name, is_offline)
    values (p_user_id, v_name, false)
    on conflict (id) do nothing;
  end if;

  if coalesce(v_is_offline, false) then
    if v_email is not null
       and v_email !~ '^[^@\s]+@[^@\s]+\.[^@\s]+$' then
      raise exception 'invalid_email';
    end if;
    if v_email is not null
       and lower(coalesce(v_current_email, '')) <> v_email then
      if exists (
        select 1 from auth.users where lower(email) = v_email
      ) then
        raise exception 'email_belongs_to_account';
      end if;
      if exists (
        select 1 from public.profiles pr
        join public.mess_members mm on mm.user_id = pr.id
        where pr.is_offline and pr.id <> p_user_id
          and lower(pr.email) = v_email
          and mm.status in ('active', 'pending')
      ) then
        raise exception 'email_already_used';
      end if;
    end if;
    update public.profiles
    set full_name = v_name, email = v_email
    where id = p_user_id;
  else
    -- Real account: email read-only, keep the stored value.
    v_email := v_current_email;
    update public.profiles set full_name = v_name
    where id = p_user_id;
  end if;

  update public.mess_members set role = v_role
  where mess_id = p_mess_id and user_id = p_user_id
    and status = 'active';

  return jsonb_build_object(
    'id', p_user_id, 'name', v_name,
    'is_offline', coalesce(v_is_offline, false),
    'email', v_email, 'role', v_role
  );
end;
$$;

grant execute on function
  public.update_mess_member(uuid, uuid, text, text, text)
  to authenticated;

-- 7. Make PostgREST pick up the column and functions.
notify pgrst, 'reload schema';

-- Section: bazar duty confirm (appended separately)

-- Bazar duty confirm: assignee asks, manager decides.
-- pending_duty -> confirm_requested -> completed | rejected
-- (rejected may be re-asked). Idempotent: safe to re-run.
-- Markers: bazar_duties_status_check / guard_bazar_duty_confirm
-- / bazar_duty_status_alert / বাজার হয়েছে — অনুমোদন করুন
alter table public.bazar_duties
  add column if not exists status text not null default 'pending_duty';
alter table public.bazar_duties drop constraint if exists bazar_duties_status_check;
update public.bazar_duties set status='pending_duty' where status not in ('pending_duty','confirm_requested','completed','rejected');
alter table public.bazar_duties
  drop constraint if exists bazar_duties_status_check;
alter table public.bazar_duties
  add constraint bazar_duties_status_check
  check (status in ('pending_duty', 'confirm_requested',
                    'completed', 'rejected'));
alter table public.bazar_duties
  add column if not exists confirm_requested_at timestamptz;
alter table public.bazar_duties
  add column if not exists decided_at timestamptz;
alter table public.bazar_duties
  add column if not exists decided_by uuid references auth.users(id);

create index if not exists bazar_duties_pending_confirm_idx
  on public.bazar_duties (mess_id)
  where status = 'confirm_requested';

grant select, insert, update, delete
  on public.bazar_duties to authenticated;

drop policy if exists "bazar_duties: confirm by assignee"
  on public.bazar_duties;
create policy "bazar_duties: confirm by assignee"
  on public.bazar_duties
  for update
  using (user_id = auth.uid() and public.is_mess_member(mess_id))
  with check (user_id = auth.uid() and public.is_mess_member(mess_id));

create or replace function public.guard_bazar_duty_confirm()
returns trigger
language plpgsql security definer set search_path = public
as $$
declare
  v_is_manager boolean :=
    public.mess_role_of(old.mess_id) = 'manager';
begin
  if tg_op = 'INSERT' then
    new.status := 'pending_duty';
    new.confirm_requested_at := null;
    new.decided_at := null;
    new.decided_by := null;
    return new;
  end if;
  if new.user_id = auth.uid() and old.user_id <> new.user_id
     and new.mess_id = old.mess_id
     and new.duty_date = old.duty_date
     and new.status = old.status then
    return new;
  end if;
  if new.status is distinct from old.status then
    if new.mess_id <> old.mess_id
       or new.user_id <> old.user_id
       or new.duty_date <> old.duty_date then
      raise exception 'bazar_duty_transition';
    end if;
    if old.status in ('pending_duty', 'rejected')
       and new.status = 'confirm_requested' then
      if auth.uid() <> old.user_id then
        raise exception 'bazar_duty_transition';
      end if;
      new.confirm_requested_at := now();
      new.decided_at := null;
      new.decided_by := null;
    elsif old.status = 'confirm_requested'
          and new.status in ('completed', 'rejected') then
      if not v_is_manager then
        raise exception 'bazar_duty_transition';
      end if;
      new.decided_at := now();
      new.decided_by := auth.uid();
    else
      raise exception 'bazar_duty_transition';
    end if;
  else
    if not v_is_manager
       and (new.mess_id <> old.mess_id
            or new.user_id <> old.user_id
            or new.duty_date <> old.duty_date
            or new.note is distinct from old.note) then
      raise exception 'bazar_duty_transition';
    end if;
    new.confirm_requested_at := old.confirm_requested_at;
    new.decided_at := old.decided_at;
    new.decided_by := old.decided_by;
  end if;
  return new;
end;
$$;

drop trigger if exists bazar_duties_confirm_guard
  on public.bazar_duties;
create trigger bazar_duties_confirm_guard
  before insert or update on public.bazar_duties
  for each row execute function public.guard_bazar_duty_confirm();

create or replace function public.bazar_duty_status_alert()
returns trigger
language plpgsql security definer set search_path = public
as $$
declare
  v_name text;
  v_date text := public.bangla_date_text(new.duty_date);
begin
  if new.status is not distinct from old.status then
    return new;
  end if;
  select coalesce(nullif(trim(full_name), ''), 'সদস্য')
    into v_name
    from public.profiles where id = new.user_id;
  v_name := coalesce(v_name, 'সদস্য');
  if new.status = 'confirm_requested' then
    insert into public.mess_notifications
      (mess_id, user_id, actor_id, type, kind, title, body)
    select new.mess_id, mm.user_id, auth.uid(),
           'bazar_duty', 'bazar_duty',
           'বাজার হয়েছে — অনুমোদন করুন',
           v_name || ' ' || v_date ||
             ' তারিখের বাজার করেছেন বলে জানিয়েছেন।'
      from public.mess_members mm
     where mm.mess_id = new.mess_id
       and mm.role = 'manager'
       and mm.status = 'active'
       and mm.user_id <> new.user_id;
  elsif new.status in ('completed', 'rejected')
        and auth.uid() is distinct from new.user_id then
    insert into public.mess_notifications
      (mess_id, user_id, actor_id, type, kind, title, body)
    values
      (new.mess_id, new.user_id, auth.uid(),
       'bazar_duty', 'bazar_duty',
       case when new.status = 'completed'
            then 'বাজার সম্পন্ন হয়েছে'
            else 'বাজার বাতিল হয়েছে' end,
       v_date || ' তারিখের বাজার ডিউটি ' ||
         case when new.status = 'completed'
              then 'সম্পন্ন হিসেবে অনুমোদন হয়েছে।'
              else 'বাতিল করা হয়েছে। আবার বাজার হলে জানান।' end);
  end if;
  return new;
end;
$$;

drop trigger if exists bazar_duties_status_alert
  on public.bazar_duties;
create trigger bazar_duties_status_alert
  after update of status on public.bazar_duties
  for each row execute function public.bazar_duty_status_alert();

notify pgrst, 'reload schema';
