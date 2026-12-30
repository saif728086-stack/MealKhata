-- Security hardening (NOT live until Rayhan approves):
-- entry writers (manager/can_add) could spoof created_by or
-- put entries on non-members via direct API calls.
create or replace function public.guard_entry_subject()
returns trigger language plpgsql security definer set search_path = public as $$
declare v_subject uuid;
begin
  if tg_op = 'INSERT' and new.created_by is distinct from auth.uid() then
    raise exception 'created_by_mismatch';
  end if;
  if tg_op = 'UPDATE' and new.created_by is distinct from old.created_by then
    raise exception 'created_by_immutable';
  end if;
  v_subject := case tg_table_name
    when 'bazar_entries' then new.buyer_id else new.user_id end;
  if v_subject is not null and not exists (
    select 1 from public.mess_members
    where mess_id = new.mess_id and user_id = v_subject and status = 'active'
  ) then raise exception 'subject_not_member'; end if;
  return new;
end $$;
do $$ declare t text; begin
  foreach t in array array['meal_entries','bazar_entries','deposits'] loop
    execute format('drop trigger if exists guard_entry_subject on public.%I', t);
    execute format('create trigger guard_entry_subject before insert or update on public.%I for each row execute function public.guard_entry_subject()', t);
  end loop;
end $$;
-- expenses has no subject column; created_by guard only.
drop trigger if exists guard_entry_subject on public.expenses;
create trigger guard_entry_subject before insert or update on public.expenses
  for each row execute function public.guard_entry_subject();
