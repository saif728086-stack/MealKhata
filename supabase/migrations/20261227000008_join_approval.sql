-- মিল আড্ডা — manager approval for join requests
-- 2026-12-27, Rayhan's rule: anyone with the code must not enter
-- directly. join_mess now creates a PENDING request; only the
-- manager can approve (active) or reject (removed). Pending users
-- cannot read any mess data: is_mess_member / mess_role_of already
-- require status = 'active', and that stays unchanged.
--
-- Markers for verification before Run:
--   join_approval / approve_member / reject_member /
--   cancel_join_request / pending

-- 1. Allow 'pending' member status.
alter table public.mess_members
  drop constraint if exists mess_members_status_check;
alter table public.mess_members
  add constraint mess_members_status_check
  check (status in ('active', 'pending', 'removed'));

-- 2. Notification kinds for join requests / approvals.
-- Live table predates migration 00007 (has type/actor_id/is_read,
-- no kind), so add kind first; existing rows get 'notice'.
alter table public.mess_notifications
  add column if not exists kind text not null default 'notice';
alter table public.mess_notifications
  drop constraint if exists mess_notifications_kind_check;
alter table public.mess_notifications
  add constraint mess_notifications_kind_check
  check (kind in ('meal', 'bazar', 'deposit', 'expense', 'notice',
                  'join_request', 'join_approved'));

-- 3. Pending user can see own membership row and the mess name
--    (waiting screen). Manager (active member) already reads all
--    member rows of the mess, including pending ones.
drop policy if exists "members: read own row" on public.mess_members;
create policy "members: read own row" on public.mess_members
  for select using (user_id = auth.uid());

drop policy if exists "messes: read if pending" on public.messes;
create policy "messes: read if pending" on public.messes
  for select using (
    exists (
      select 1 from public.mess_members
      where mess_id = messes.id and user_id = auth.uid()
        and status = 'pending'
    )
  );

-- Manager needs the requester's name: allow reading profiles of
-- pending requesters in a mess the reader manages.
drop policy if exists "profiles: read pending requesters"
  on public.profiles;
create policy "profiles: read pending requesters" on public.profiles
  for select using (
    exists (
      select 1
      from public.mess_members req
      join public.mess_members mgr
        on mgr.mess_id = req.mess_id
      where req.user_id = profiles.id and req.status = 'pending'
        and mgr.user_id = auth.uid() and mgr.status = 'active'
        and mgr.role = 'manager'
    )
  );

-- 4. create_mess: a pending request also blocks creating a mess
--    (one user, one mess — cancel the request first).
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
    where user_id = auth.uid() and status in ('active', 'pending')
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

  insert into public.mess_members (mess_id, user_id, role, status)
  values (v_mess.id, auth.uid(), 'manager', 'active');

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

-- 5. join_mess: creates a PENDING request instead of active
--    membership. Returns member_status: 'pending' | 'active'.
create or replace function public.join_mess(p_code text)
returns jsonb
language plpgsql security definer set search_path = public
as $$
declare
  v_invite public.mess_invites;
  v_mess public.messes;
  v_existing public.mess_members;
  v_name text;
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

  -- One user, one mess: active OR pending elsewhere blocks joining.
  if exists (
    select 1 from public.mess_members
    where user_id = auth.uid() and status in ('active', 'pending')
      and mess_id <> v_invite.mess_id
  ) then
    raise exception 'already_in_mess';
  end if;

  select * into v_mess from public.messes where id = v_invite.mess_id;

  select * into v_existing from public.mess_members
  where mess_id = v_mess.id and user_id = auth.uid();

  if found and v_existing.status = 'active' then
    return to_jsonb(v_mess)
      || jsonb_build_object('code', v_invite.code,
                            'already_member', true,
                            'member_status', 'active');
  end if;

  if found and v_existing.status = 'pending' then
    -- Already waiting: no duplicate request, no extra invite use.
    return to_jsonb(v_mess)
      || jsonb_build_object('code', v_invite.code,
                            'already_pending', true,
                            'member_status', 'pending');
  end if;

  if found then
    -- Previously removed/rejected: request again as pending.
    update public.mess_members
    set status = 'pending', role = 'member', joined_at = now()
    where id = v_existing.id;
  else
    insert into public.mess_members (mess_id, user_id, role, status)
    values (v_mess.id, auth.uid(), 'member', 'pending');
  end if;

  update public.mess_invites
  set use_count = use_count + 1
  where id = v_invite.id;

  -- Notify every active manager of this mess.
  select coalesce(nullif(trim(full_name), ''), 'একজন')
    into v_name
  from public.profiles where id = auth.uid();

  insert into public.mess_notifications
    (mess_id, user_id, kind, title, body)
  select v_mess.id, mgr.user_id, 'join_request',
         'যোগ দেওয়ার অনুরোধ',
         v_name || ' মেসে যোগ দিতে চান। ম্যানেজার প্যানেল থেকে '
           || 'অনুমোদন করুন।'
  from public.mess_members mgr
  where mgr.mess_id = v_mess.id and mgr.role = 'manager'
    and mgr.status = 'active';

  return to_jsonb(v_mess)
    || jsonb_build_object('code', v_invite.code,
                          'member_status', 'pending');
end;
$$;

-- 6. Manager approves a pending request.
create or replace function public.approve_member(
  p_mess_id uuid,
  p_user_id uuid
)
returns void
language plpgsql security definer set search_path = public
as $$
declare
  v_mess_name text;
begin
  if auth.uid() is null then
    raise exception 'not_signed_in';
  end if;
  if public.mess_role_of(p_mess_id) is distinct from 'manager' then
    raise exception 'manager_only';
  end if;

  update public.mess_members
  set status = 'active', joined_at = now()
  where mess_id = p_mess_id and user_id = p_user_id
    and status = 'pending';
  if not found then
    raise exception 'request_not_found';
  end if;

  select name into v_mess_name from public.messes where id = p_mess_id;
  insert into public.mess_notifications
    (mess_id, user_id, kind, title, body)
  values (p_mess_id, p_user_id, 'join_approved',
          'অনুরোধ অনুমোদিত হয়েছে',
          coalesce(v_mess_name, 'মেস') || '-এ আপনাকে স্বাগতম!');
end;
$$;

-- 7. Manager rejects a pending request.
create or replace function public.reject_member(
  p_mess_id uuid,
  p_user_id uuid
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
  set status = 'removed'
  where mess_id = p_mess_id and user_id = p_user_id
    and status = 'pending';
  if not found then
    raise exception 'request_not_found';
  end if;
end;
$$;

-- 8. Requester cancels own pending request.
create or replace function public.cancel_join_request()
returns void
language plpgsql security definer set search_path = public
as $$
begin
  if auth.uid() is null then
    raise exception 'not_signed_in';
  end if;

  update public.mess_members
  set status = 'removed'
  where user_id = auth.uid() and status = 'pending';
  if not found then
    raise exception 'request_not_found';
  end if;
end;
$$;
