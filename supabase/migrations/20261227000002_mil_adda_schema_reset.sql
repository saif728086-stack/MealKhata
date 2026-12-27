-- মিল আড্ডা (Mil Adda) — schema reset + foundation (fix)
-- 2026-12-27: the live database held a different schema than this
-- app (deposits/expenses/meals/month_closures, messes.invite_code).
-- No real data existed yet. This drops that schema and installs
-- the app's own foundation schema below, then grants Data API
-- access (RLS still restricts every row).

drop table if exists public.month_closures cascade;
drop table if exists public.deposits cascade;
drop table if exists public.expenses cascade;
drop table if exists public.meals cascade;
drop table if exists public.mess_invites cascade;
drop table if exists public.mess_members cascade;
drop table if exists public.messes cascade;
drop table if exists public.profiles cascade;
drop function if exists public.close_month(uuid, date, date) cascade;
drop function if exists public.get_mess_dashboard(uuid) cascade;
drop function if exists public.month_summary(uuid, date, date) cascade;
drop function if exists public.shares_mess(uuid) cascade;
drop function if exists public.is_mess_admin(uuid) cascade;
drop function if exists public.is_mess_member(uuid) cascade;
drop function if exists public.create_mess(text, text, text) cascade;
drop function if exists public.join_mess(text) cascade;

-- মিল আড্ডা (Mil Adda) — foundation migration
-- Run once in Supabase dashboard: SQL Editor -> New query -> paste -> Run.
-- Idempotent: safe to run again.

create extension if not exists pgcrypto;

-- ---------- Tables ----------

create table if not exists public.profiles (
  id uuid primary key references auth.users (id) on delete cascade,
  full_name text not null default '',
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table if not exists public.messes (
  id uuid primary key default gen_random_uuid(),
  name text not null check (char_length(trim(name)) > 0),
  address text,
  description text,
  created_by uuid not null references auth.users (id),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table if not exists public.mess_members (
  id uuid primary key default gen_random_uuid(),
  mess_id uuid not null references public.messes (id) on delete cascade,
  user_id uuid not null references auth.users (id) on delete cascade,
  role text not null check (role in ('owner', 'admin', 'member')),
  status text not null default 'active'
    check (status in ('active', 'removed')),
  joined_at timestamptz not null default now(),
  unique (mess_id, user_id)
);

create table if not exists public.mess_invites (
  id uuid primary key default gen_random_uuid(),
  mess_id uuid not null references public.messes (id) on delete cascade,
  code text not null unique,
  status text not null default 'active'
    check (status in ('active', 'revoked', 'expired')),
  expires_at timestamptz,
  max_uses int check (max_uses is null or max_uses > 0),
  use_count int not null default 0 check (use_count >= 0),
  created_by uuid not null references auth.users (id),
  created_at timestamptz not null default now()
);

create index if not exists mess_members_user_idx
  on public.mess_members (user_id);
create index if not exists mess_members_mess_idx
  on public.mess_members (mess_id);
create index if not exists mess_invites_mess_idx
  on public.mess_invites (mess_id);

-- ---------- Helpers (security definer avoids recursive RLS) ----------

create or replace function public.is_mess_member(p_mess_id uuid)
returns boolean
language sql security definer set search_path = public stable
as $$
  select exists (
    select 1 from public.mess_members
    where mess_id = p_mess_id and user_id = auth.uid()
      and status = 'active'
  );
$$;

create or replace function public.mess_role_of(p_mess_id uuid)
returns text
language sql security definer set search_path = public stable
as $$
  select role from public.mess_members
  where mess_id = p_mess_id and user_id = auth.uid()
    and status = 'active';
$$;

-- ---------- Row Level Security (default deny) ----------

alter table public.profiles enable row level security;
alter table public.messes enable row level security;
alter table public.mess_members enable row level security;
alter table public.mess_invites enable row level security;

drop policy if exists "profiles: read own" on public.profiles;
create policy "profiles: read own" on public.profiles
  for select using (id = auth.uid());

drop policy if exists "profiles: insert own" on public.profiles;
create policy "profiles: insert own" on public.profiles
  for insert with check (id = auth.uid());

drop policy if exists "profiles: update own" on public.profiles;
create policy "profiles: update own" on public.profiles
  for update using (id = auth.uid()) with check (id = auth.uid());

drop policy if exists "profiles: read mess mates" on public.profiles;
create policy "profiles: read mess mates" on public.profiles
  for select using (
    exists (
      select 1
      from public.mess_members mine
      join public.mess_members theirs on theirs.mess_id = mine.mess_id
      where mine.user_id = auth.uid() and mine.status = 'active'
        and theirs.user_id = profiles.id and theirs.status = 'active'
    )
  );

drop policy if exists "messes: read if member" on public.messes;
create policy "messes: read if member" on public.messes
  for select using (public.is_mess_member(id));

drop policy if exists "messes: update by owner or admin" on public.messes;
create policy "messes: update by owner or admin" on public.messes
  for update using (public.mess_role_of(id) in ('owner', 'admin'))
  with check (public.mess_role_of(id) in ('owner', 'admin'));

drop policy if exists "members: read if member" on public.mess_members;
create policy "members: read if member" on public.mess_members
  for select using (public.is_mess_member(mess_id));

-- Invite codes are visible only to owner/admin of that mess.
drop policy if exists "invites: read by owner or admin" on public.mess_invites;
create policy "invites: read by owner or admin" on public.mess_invites
  for select using (public.mess_role_of(mess_id) in ('owner', 'admin'));

-- No direct client insert/update/delete on messes, mess_members or
-- mess_invites: creation/joining go through the RPCs below, roles
-- are enforced server-side, and invites can only grant 'member'.

-- ---------- Last-owner protection ----------

create or replace function public.prevent_last_owner_removal()
returns trigger
language plpgsql security definer set search_path = public
as $$
declare
  v_owners int;
begin
  if old.role = 'owner' and old.status = 'active' then
    select count(*) into v_owners from public.mess_members
    where mess_id = old.mess_id and role = 'owner' and status = 'active';
    if v_owners <= 1 and (
      tg_op = 'DELETE'
      or new.role <> 'owner'
      or new.status <> 'active'
    ) then
      raise exception 'last_owner_cannot_be_removed';
    end if;
  end if;
  if tg_op = 'DELETE' then
    return old;
  end if;
  return new;
end;
$$;

drop trigger if exists mess_members_last_owner on public.mess_members;
create trigger mess_members_last_owner
  before update or delete on public.mess_members
  for each row execute function public.prevent_last_owner_removal();

-- ---------- RPC: create mess (atomic: mess + owner + invite) ----------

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
  values (v_mess.id, auth.uid(), 'owner');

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

-- ---------- RPC: join mess by invite code ----------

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

-- ---------- Profile auto-create on signup ----------

create or replace function public.handle_new_user()
returns trigger
language plpgsql security definer set search_path = public
as $$
begin
  insert into public.profiles (id, full_name)
  values (new.id, coalesce(new.raw_user_meta_data ->> 'full_name', ''))
  on conflict (id) do nothing;
  return new;
end;
$$;

drop trigger if exists on_auth_user_created on auth.users;
create trigger on_auth_user_created
  after insert on auth.users
  for each row execute function public.handle_new_user();

-- ---------- Data API grants (RLS still applies) ----------
grant select, insert, update, delete
  on public.profiles, public.messes, public.mess_members,
     public.mess_invites
  to authenticated;
grant select on public.profiles, public.messes,
  public.mess_members, public.mess_invites to anon;
grant execute on function public.create_mess(text, text, text)
  to authenticated;
grant execute on function public.join_mess(text) to authenticated;
notify pgrst, 'reload schema';
