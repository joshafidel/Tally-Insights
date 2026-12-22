-- The consumer app verifies people by self-identification at first
-- login; the earlier scanned-ID flow that set id_on_file is gone, so
-- gating engagement stats on id_on_file counted nobody. A constituent
-- counts once they have identified themselves: a party or a state on
-- their profile (or the legacy flag, for rows that have it).

CREATE OR REPLACE FUNCTION public.insights_refresh_rollup()
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  delete from insights_rollup;
  insert into insights_rollup
  select 'root', w.root_district, w.kind, w.item_id,
    count(*)::int, sum(w.value)::bigint,
    (count(*) filter (where w.value = 1))::int,
    (count(*) filter (where w.value = 2))::int,
    (count(*) filter (where w.value = 3))::int,
    (count(*) filter (where w.value = 4))::int,
    (count(*) filter (where w.value = 5))::int,
    (count(*) filter (where w.rated_at <= now() - interval '7 days'))::int,
    coalesce(sum(w.value) filter (where w.rated_at <= now() - interval '7 days'), 0)::bigint,
    (count(*) filter (where w.rated_at <= now() - interval '30 days'))::int,
    coalesce(sum(w.value) filter (where w.rated_at <= now() - interval '30 days'), 0)::bigint,
    max(w.title)
  from weigh_ins w
  group by 1, 2, 3, 4;

  insert into insights_rollup
  select 'exact', w.district_id, w.kind, w.item_id,
    count(*)::int, sum(w.value)::bigint,
    (count(*) filter (where w.value = 1))::int,
    (count(*) filter (where w.value = 2))::int,
    (count(*) filter (where w.value = 3))::int,
    (count(*) filter (where w.value = 4))::int,
    (count(*) filter (where w.value = 5))::int,
    (count(*) filter (where w.rated_at <= now() - interval '7 days'))::int,
    coalesce(sum(w.value) filter (where w.rated_at <= now() - interval '7 days'), 0)::bigint,
    (count(*) filter (where w.rated_at <= now() - interval '30 days'))::int,
    coalesce(sum(w.value) filter (where w.rated_at <= now() - interval '30 days'), 0)::bigint,
    max(w.title)
  from weigh_ins w
  where w.district_id <> w.root_district
  group by 1, 2, 3, 4;

  delete from insights_engagement_rollup;
  insert into insights_engagement_rollup
  with cur as (
    select distinct user_id from weigh_ins
    where rated_at >= date_trunc('month', now())
  ), prev as (
    select distinct user_id from weigh_ins
    where rated_at >= date_trunc('month', now()) - interval '1 month'
      and rated_at < date_trunc('month', now())
  )
  select coalesce(p.party, 'U'),
    count(*)::int,
    (count(*) filter (where p.id in (select user_id from cur)))::int,
    (count(*) filter (where p.id in (select user_id from prev)))::int,
    (count(*) filter (where p.created_at >= date_trunc('month', now())))::int
  from profiles p
  where (p.id_on_file or p.party is not null or p.state is not null)
  group by 1;

  delete from insights_volume_rollup;
  insert into insights_volume_rollup
  select w.root_district, w.rated_at::date, count(*)::int
  from weigh_ins w
  group by 1, 2;
end;
$function$

;

create or replace view public.insights_registrations as
select date_trunc('month', p.created_at)::date as month,
  count(*)::int as registrations
from profiles p
where (p.id_on_file or p.party is not null or p.state is not null)
  and public.insights_in_any_org()
group by 1;

select public.insights_refresh_rollup();
