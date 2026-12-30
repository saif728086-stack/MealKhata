-- বানান ঠিক: 'ব্যালান্স' -> 'ব্যালেন্স' (user order 2026-12-30).
-- start_new_period-এর balance-transfer note/category ঠিক বানানে,
-- আর আগের তৈরি হওয়া deposit/expense row-এর note/category-ও ঠিক করা হয়।
drop function if exists public.start_new_period(uuid);
drop function if exists public.start_new_period(uuid, boolean);

create function public.start_new_period(
  p_mess_id uuid,
  p_transfer_balance boolean default false
)
returns jsonb
language plpgsql security definer set search_path = public
as $$
declare
  v_period public.accounting_periods;
  v_last_period uuid;
  v_member uuid;
  v_mess_name text;
  v_row jsonb;
  v_balance numeric;
  v_expense_id uuid;
begin
  if public.mess_role_of(p_mess_id) is distinct from 'manager' then
    raise exception 'manager_only';
  end if;
  if exists (
    select 1 from public.accounting_periods
    where mess_id = p_mess_id and status = 'open'
  ) then
    raise exception 'period_already_open';
  end if;

  select id into v_last_period
  from public.accounting_periods
  where mess_id = p_mess_id and status = 'closed'
  order by closed_at desc nulls last, start_date desc
  limit 1;

  insert into public.accounting_periods (mess_id, start_date)
  values (p_mess_id, current_date)
  returning * into v_period;

  if p_transfer_balance and v_last_period is not null then
    for v_row in
      select value
      from jsonb_array_elements(
        public.member_balances_period(p_mess_id, v_last_period)
      )
    loop
      v_balance := coalesce((v_row ->> 'balance')::numeric, 0);
      if v_balance > 0 then
        insert into public.deposits
          (mess_id, user_id, entry_date, amount, note, created_by)
        values (
          p_mess_id,
          (v_row ->> 'user_id')::uuid,
          current_date,
          v_balance,
          'আগের মাসের ব্যালেন্স',
          auth.uid()
        );
      elsif v_balance < 0 then
        insert into public.expenses
          (mess_id, entry_date, amount, category, note, created_by)
        values (
          p_mess_id,
          current_date,
          -v_balance,
          'আগের মাসের ব্যালেন্স',
          'আগের মাসের ব্যালেন্স',
          auth.uid()
        )
        returning id into v_expense_id;
        insert into public.expense_shares (expense_id, user_id)
        values (v_expense_id, (v_row ->> 'user_id')::uuid);
      end if;
    end loop;
  end if;

  select name into v_mess_name from public.messes where id = p_mess_id;
  for v_member in
    select user_id from public.mess_members
    where mess_id = p_mess_id and status = 'active'
  loop
    insert into public.mess_notifications (mess_id, user_id, kind, title, body)
    values (
      p_mess_id, v_member, 'month_started', 'নতুন মাস শুরু হয়েছে',
      coalesce(v_mess_name, 'মেস') || '-এর নতুন মাসের হিসাব শুরু হয়েছে।'
    );
  end loop;

  return jsonb_build_object(
    'period_id', v_period.id,
    'start_date', v_period.start_date,
    'balance_transferred', p_transfer_balance and v_last_period is not null
  );
end;
$$;
grant execute on function public.start_new_period(uuid, boolean)
  to authenticated;

notify pgrst, 'reload schema';

alter table public.deposits disable trigger user;
alter table public.expenses disable trigger user;

update public.deposits
set note = replace(note, 'ব্যালান্স', 'ব্যালেন্স')
where note like '%ব্যালান্স%';

update public.expenses
set note = replace(note, 'ব্যালান্স', 'ব্যালেন্স'),
    category = replace(category, 'ব্যালান্স', 'ব্যালেন্স')
where note like '%ব্যালান্স%' or category like '%ব্যালান্স%';

alter table public.deposits enable trigger user;
alter table public.expenses enable trigger user;

notify pgrst, 'reload schema';
