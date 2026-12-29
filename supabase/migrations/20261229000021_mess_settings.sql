-- মেস সেটিংস: currency symbol.
-- Manager update policy on messes already exists
-- (00003 "messes: update by manager").
alter table public.messes
  add column if not exists currency text not null default '৳';
