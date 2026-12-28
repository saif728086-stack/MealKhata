-- মিল আড্ডা — premium features free
-- 2026-12-28, Rayhan's order: the features Mess Manager sells as
-- premium are free here — (1) manager can grant a member special
-- permission to add entries like a manager, (2) meal request
-- (member asks meal on/off for a date, manager approves/rejects),
-- (3) profile picture. Bazar duty already exists (migration 00006).
-- Idempotent: safe to re-run.
--
-- Markers for verification before Run:
--   premium_free / can_add_entries / set_member_can_add /
--   meal_requests / decide_meal_request / avatars

-- 1. Special permission flag on membership.
alter table public.mess_members
  add column if not exists can_add boolean not null default false;

-- True when the signed-in user may add/edit entries in this mess:
-- the manager, or an active member the manager granted can_add.
create or replace function public.can_add_entries(p_mess_id uuid)
returns boolean
language sql security definer set search_path = public stable
as $$
  select exists (
    select 1 from public.mess_members
    where mess_id = p_mess_id and user_id = auth.uid()
      and status = 'active'
      and (role = 'manager' or can_add)
  );
$$;
grant execute on function public.can_add_entries(uuid) to authenticated;

-- 2. Entry write policies: manager OR permitted member.
do $$
declare t text;
begin
  foreach t in array array['meal_entries','bazar_entries','deposits','expenses']
  loop
    execute format('drop policy if exists "%s: write by manager" on public.%I', t, t);
    execute format('drop policy if exists "%s: write by permitted" on public.%I', t, t);
    execute format(
      'create policy "%s: write by permitted" on public.%I for all
       using (public.can_add_entries(mess_id))
       with check (public.can_add_entries(mess_id))', t, t);
  end loop;
end $$;

drop policy if exists "expense_shares: write by manager"
  on public.expense_shares;
drop policy if exists "expense_shares: write by permitted"
  on public.expense_shares;
create policy "expense_shares: write by permitted" on public.expense_shares
  for all
  using (
    exists (
      select 1 from public.expenses e
      where e.id = expense_id and public.can_add_entries(e.mess_id)
    )
  )
  with check (
    exists (
      select 1 from public.expenses e
      where e.id = expense_id and public.can_add_entries(e.mess_id)
    )
  );

-- 3. Manager grants/revokes the special permission.
-- Notification kinds for the new features (live table has kind
-- since migration 00008; add defensively for older shapes).
alter table public.mess_notifications
  add column if not exists kind text not null default 'notice';
alter table public.mess_notifications
  drop constraint if exists mess_notifications_kind_check;
alter table public.mess_notifications
  add constraint mess_notifications_kind_check
  check (kind in ('meal', 'bazar', 'deposit', 'expense', 'notice',
                  'join_request', 'join_approved',
                  'meal_request', 'meal_request_decided', 'permission'));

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
  insert into public.mess_notifications (mess_id, user_id, kind, title, body)
  values (
    p_mess_id, p_user_id, 'permission',
    case when p_can_add then 'বিশেষ অনুমতি পেয়েছেন'
         else 'বিশেষ অনুমতি বাতিল হয়েছে' end,
    case when p_can_add
         then 'এখন আপনি ম্যানেজারের মতো মিল, বাজার, জমা ও খরচ যোগ করতে পারবেন।'
         else 'হিসাব যোগ করার বিশেষ অনুমতি আর নেই।' end
  );
end;
$$;
grant execute on function public.set_member_can_add(uuid, uuid, boolean)
  to authenticated;

-- 4. Meal requests: member asks, manager decides.
create table if not exists public.meal_requests (
  id uuid primary key default gen_random_uuid(),
  mess_id uuid not null references public.messes(id) on delete cascade,
  user_id uuid not null references auth.users(id) on delete cascade,
  request_date date not null default current_date,
  meal_type text not null check (meal_type in ('on', 'off')),
  quantity numeric(6,2) not null default 1
    check (quantity > 0 and quantity <= 10),
  note text,
  status text not null default 'pending'
    check (status in ('pending', 'approved', 'rejected')),
  created_at timestamptz not null default now(),
  unique (mess_id, user_id, request_date, meal_type)
);

create index if not exists meal_requests_mess_status_idx
  on public.meal_requests (mess_id, status, request_date);

alter table public.meal_requests enable row level security;

-- Member creates own request (active members only) and can
-- withdraw/replace it while pending; manager reads all and is
-- the only one who can change status (through the RPC below,
-- which is security definer — direct updates stay manager-only).
drop policy if exists "meal_requests: read own or manager"
  on public.meal_requests;
create policy "meal_requests: read own or manager" on public.meal_requests
  for select using (
    user_id = auth.uid()
    or public.mess_role_of(mess_id) = 'manager'
  );
drop policy if exists "meal_requests: insert own" on public.meal_requests;
create policy "meal_requests: insert own" on public.meal_requests
  for insert with check (
    user_id = auth.uid()
    and public.is_mess_member(mess_id)
    and status = 'pending'
  );
drop policy if exists "meal_requests: update own pending or manager"
  on public.meal_requests;
create policy "meal_requests: update own pending or manager"
  on public.meal_requests
  for update
  using (
    (user_id = auth.uid() and status = 'pending')
    or public.mess_role_of(mess_id) = 'manager'
  )
  with check (
    (user_id = auth.uid() and status = 'pending')
    or public.mess_role_of(mess_id) = 'manager'
  );
drop policy if exists "meal_requests: delete own pending"
  on public.meal_requests;
create policy "meal_requests: delete own pending" on public.meal_requests
  for delete using (user_id = auth.uid() and status = 'pending');

grant select, insert, update, delete on public.meal_requests
  to authenticated;

-- Notify managers when a meal request arrives.
create or replace function public.notify_meal_request()
returns trigger
language plpgsql security definer set search_path = public
as $$
declare
  v_name text;
  v_manager uuid;
begin
  select coalesce(nullif(trim(full_name), ''), 'সদস্য') into v_name
  from public.profiles where id = new.user_id;
  for v_manager in
    select user_id from public.mess_members
    where mess_id = new.mess_id and status = 'active'
      and role = 'manager'
  loop
    insert into public.mess_notifications
      (mess_id, user_id, kind, title, body)
    values (
      new.mess_id, v_manager, 'meal_request', 'মিল রিকুয়েস্ট',
      coalesce(v_name, 'সদস্য') || ' ' ||
      to_char(new.request_date, 'DD Mon YYYY') || ' তারিখে মিল ' ||
      case when new.meal_type = 'on' then 'চালু' else 'বন্ধ' end ||
      ' করার রিকুয়েস্ট পাঠিয়েছেন।'
    );
  end loop;
  return new;
end;
$$;

drop trigger if exists meal_requests_notify on public.meal_requests;
create trigger meal_requests_notify
  after insert on public.meal_requests
  for each row execute function public.notify_meal_request();

-- Manager approves/rejects. Approving an 'on' request creates the
-- meal entry (the entry trigger then notifies the mess). 'off'
-- approval only records the decision — no entry is created.
create or replace function public.decide_meal_request(
  p_id uuid,
  p_approve boolean
)
returns void
language plpgsql security definer set search_path = public
as $$
declare
  v_req public.meal_requests;
begin
  if auth.uid() is null then
    raise exception 'not_signed_in';
  end if;
  select * into v_req from public.meal_requests where id = p_id;
  if not found then
    raise exception 'request_not_found';
  end if;
  if public.mess_role_of(v_req.mess_id) is distinct from 'manager' then
    raise exception 'manager_only';
  end if;
  if v_req.status <> 'pending' then
    raise exception 'request_not_found';
  end if;

  update public.meal_requests
  set status = case when p_approve then 'approved' else 'rejected' end
  where id = p_id;

  if p_approve and v_req.meal_type = 'on' then
    insert into public.meal_entries
      (mess_id, user_id, entry_date, quantity, note, created_by)
    values (
      v_req.mess_id, v_req.user_id, v_req.request_date,
      v_req.quantity, 'মিল রিকুয়েস্ট থেকে', auth.uid()
    );
  end if;

  insert into public.mess_notifications (mess_id, user_id, kind, title, body)
  values (
    v_req.mess_id, v_req.user_id, 'meal_request_decided',
    case when p_approve then 'মিল রিকুয়েস্ট অনুমোদিত'
         else 'মিল রিকুয়েস্ট বাতিল' end,
    to_char(v_req.request_date, 'DD Mon YYYY') || ' তারিখে মিল ' ||
    case when v_req.meal_type = 'on' then 'চালু' else 'বন্ধ' end ||
    ' করার রিকুয়েস্ট ' ||
    case when p_approve then 'অনুমোদন হয়েছে।' else 'বাতিল হয়েছে।' end
  );
end;
$$;
grant execute on function public.decide_meal_request(uuid, boolean)
  to authenticated;

-- 5. Profile picture.
alter table public.profiles
  add column if not exists avatar_url text;

insert into storage.buckets (id, name, public)
values ('avatars', 'avatars', true)
on conflict (id) do update set public = true;

-- Public read (bucket is public); each user writes only inside
-- their own folder: avatars/<user_id>/avatar.<ext>
drop policy if exists "avatars: public read" on storage.objects;
create policy "avatars: public read" on storage.objects
  for select using (bucket_id = 'avatars');
drop policy if exists "avatars: upload own folder" on storage.objects;
create policy "avatars: upload own folder" on storage.objects
  for insert with check (
    bucket_id = 'avatars'
    and (storage.foldername(name))[1] = auth.uid()::text
  );
drop policy if exists "avatars: update own folder" on storage.objects;
create policy "avatars: update own folder" on storage.objects
  for update
  using (
    bucket_id = 'avatars'
    and (storage.foldername(name))[1] = auth.uid()::text
  )
  with check (
    bucket_id = 'avatars'
    and (storage.foldername(name))[1] = auth.uid()::text
  );
drop policy if exists "avatars: delete own folder" on storage.objects;
create policy "avatars: delete own folder" on storage.objects
  for delete using (
    bucket_id = 'avatars'
    and (storage.foldername(name))[1] = auth.uid()::text
  );

notify pgrst, 'reload schema';
