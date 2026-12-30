-- What food costs, from everyone's receipts (D-410): each account's prices
-- by food, store and month, and the middle of other people's for the app.
--
-- Only additions. As with 5d and 5f, everything goes through the RPCs
-- below: the table is not read or written directly, and isn't synced.
-- Receipts stay on the phones: what comes here is a food's name from the
-- app's own list, a price per kilogram, one of the app's known stores (or
-- none) and the month.

create table public.price_reports (
  profile_id uuid not null references public.profiles (id)
    on delete cascade,
  -- An id of the app's food table ("almonds").
  food text not null check (char_length(food) between 1 and 60),
  store text not null default '' check (char_length(store) <= 30),
  month date not null check (extract(day from month) = 1),
  cents_per_kg numeric(9, 1) not null
    check (cents_per_kg between 1 and 500000),
  primary key (profile_id, food, store, month)
);
create index price_reports_month on public.price_reports (month, food);

alter table public.price_reports enable row level security;
revoke all on public.price_reports from anon, authenticated;

-- Your prices, all of them: they take the place of what you sent before,
-- so a receipt taken back goes away, and an empty list removes them all.
-- Months out of range and prices that can't be are left out. Everyone's
-- rows go after a year.
create function public.share_prices(p_prices jsonb)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  me uuid := private.me_or_fail();
  this_month date := date_trunc('month', now() at time zone 'utc')::date;
begin
  if p_prices is null or jsonb_typeof(p_prices) <> 'array' then
    raise exception 'bad_prices';
  end if;
  if jsonb_array_length(p_prices) > 3000 then
    raise exception 'bad_prices';
  end if;
  delete from public.price_reports r
    where r.profile_id = me or r.month < this_month - interval '12 months';
  insert into public.price_reports
    (profile_id, food, store, month, cents_per_kg)
  select me, x.food, coalesce(x.store, ''),
    date_trunc('month', x.month)::date, round(x.cents, 1)
  from jsonb_to_recordset(p_prices)
    as x (food text, store text, month date, cents numeric)
  where char_length(x.food) between 1 and 60
    and char_length(coalesce(x.store, '')) <= 30
    -- A phone's month can be a day ahead of the server's.
    and x.month >= this_month - interval '6 months'
    and x.month <= this_month + interval '1 month'
    and x.cents between 1 and 500000
  on conflict do nothing;
end;
$$;

-- What other people pay: {"almonds": [1210, 3]}, cents per kilogram and
-- how many people (10 at most). Yours isn't in it, and a food only one
-- other person bought isn't either, so a look at it doesn't give away one
-- person's price, or that they bought something. It doesn't stop someone
-- who tries: with a second account they can send a price of their own and
-- work out the third person's from the middle. Raise the 2 below when more
-- people use the app. Each person counts once, with
-- their newest month in the last six; the middle is taken of the prices'
-- logarithms, so a price ten times too high pulls no harder than one ten
-- times too low.
create function public.food_prices()
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  me uuid := private.me_or_fail();
  since date :=
    (date_trunc('month', now() at time zone 'utc') - interval '5 months')::date;
begin
  return (
    with newest as (
      select r.profile_id, r.food, max(r.month) as month
      from public.price_reports r
      where r.month >= since and r.profile_id <> me
      group by r.profile_id, r.food
    ),
    each_person as (
      select r.profile_id, r.food, avg(ln(r.cents_per_kg)) as price
      from public.price_reports r
      join newest n on n.profile_id = r.profile_id and n.food = r.food
        and n.month = r.month
      group by r.profile_id, r.food
    ),
    each_food as (
      select e.food, count(*) as people,
        exp(percentile_cont(0.5) within group
          (order by e.price::double precision)) as cents
      from each_person e
      group by e.food
      having count(*) >= 2
    )
    select coalesce(
      jsonb_object_agg(
        f.food,
        jsonb_build_array(round(f.cents::numeric), least(f.people, 10))
      ),
      '{}'::jsonb
    )
    from each_food f
  );
end;
$$;

revoke all on function public.share_prices(jsonb), public.food_prices()
  from public, anon, authenticated;
grant execute on function public.share_prices(jsonb), public.food_prices()
  to authenticated;
