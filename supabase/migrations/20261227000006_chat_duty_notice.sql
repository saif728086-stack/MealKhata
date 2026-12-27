-- মিল আড্ডা: member chat, bazar duty schedule, notice board.
-- All free for every mess. Members read; chat posts are own rows;
-- duty and notices are manager-written.

create table if not exists public.mess_messages (
  id uuid primary key default gen_random_uuid(),
  mess_id uuid not null references public.messes(id) on delete cascade,
  user_id uuid not null references auth.users(id) on delete cascade,
  body text not null check (char_length(trim(body)) between 1 and 1000),
  created_at timestamptz not null default now()
);

create table if not exists public.bazar_duties (
  id uuid primary key default gen_random_uuid(),
  mess_id uuid not null references public.messes(id) on delete cascade,
  user_id uuid not null references auth.users(id) on delete cascade,
  duty_date date not null,
  note text,
  created_at timestamptz not null default now(),
  unique (mess_id, duty_date, user_id)
);

create table if not exists public.mess_notices (
  id uuid primary key default gen_random_uuid(),
  mess_id uuid not null references public.messes(id) on delete cascade,
  title text not null check (char_length(trim(title)) between 1 and 120),
  body text not null check (char_length(trim(body)) between 1 and 2000),
  created_by uuid not null references auth.users(id) on delete cascade,
  created_at timestamptz not null default now()
);

create index if not exists mess_messages_mess_created_idx
  on public.mess_messages (mess_id, created_at desc);
create index if not exists bazar_duties_mess_date_idx
  on public.bazar_duties (mess_id, duty_date);
create index if not exists mess_notices_mess_created_idx
  on public.mess_notices (mess_id, created_at desc);

alter table public.mess_messages enable row level security;
alter table public.bazar_duties enable row level security;
alter table public.mess_notices enable row level security;

drop policy if exists "mess_messages: read by member" on public.mess_messages;
create policy "mess_messages: read by member" on public.mess_messages
  for select using (public.is_mess_member(mess_id));
drop policy if exists "mess_messages: insert own" on public.mess_messages;
create policy "mess_messages: insert own" on public.mess_messages
  for insert with check (
    public.is_mess_member(mess_id) and user_id = auth.uid()
  );
drop policy if exists "mess_messages: delete own or manager" on public.mess_messages;
create policy "mess_messages: delete own or manager" on public.mess_messages
  for delete using (
    user_id = auth.uid()
    or public.mess_role_of(mess_id) = 'manager'
  );

drop policy if exists "bazar_duties: read by member" on public.bazar_duties;
create policy "bazar_duties: read by member" on public.bazar_duties
  for select using (public.is_mess_member(mess_id));
drop policy if exists "bazar_duties: write by manager" on public.bazar_duties;
create policy "bazar_duties: write by manager" on public.bazar_duties
  for all
  using (public.mess_role_of(mess_id) = 'manager')
  with check (public.mess_role_of(mess_id) = 'manager');

drop policy if exists "mess_notices: read by member" on public.mess_notices;
create policy "mess_notices: read by member" on public.mess_notices
  for select using (public.is_mess_member(mess_id));
drop policy if exists "mess_notices: write by manager" on public.mess_notices;
create policy "mess_notices: write by manager" on public.mess_notices
  for all
  using (public.mess_role_of(mess_id) = 'manager')
  with check (
    public.mess_role_of(mess_id) = 'manager'
    and created_by = auth.uid()
  );
