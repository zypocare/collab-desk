-- Switch Engagement Rate across Miracle to Engagement Rate by Reach (ERR):
--   Sum(Likes + Comments + Shares + Saves) / Sum(Reach) * 100 across the last 10 settled non-Story posts (3+ days old),
--   with a safe fallback to follower-based ER when post-level reach is unavailable.
-- Also aligns public_insights(), my_insights(), private.creator_card(), and backfills existing ig_account + creator_settings rows.

create or replace function public.public_insights()
returns jsonb
language sql
stable security definer
set search_path = public
as $$
  select case when not s.show_insights or not a.connected then null else jsonb_build_object(
    'display_name', s.display_name, 'handle', s.handle, 'niche', s.niche, 'city', s.city,
    'username', a.username, 'profile_picture_url', a.profile_picture_url,
    'followers', a.followers, 'media_count', a.media_count,
    'engagement_rate', a.engagement_rate, 'avg_views', a.avg_views, 'avg_reach', a.avg_reach,
    'demographics', a.demographics,
    'insights', case
      when not s.insights_stories then coalesce(a.insights, '{}'::jsonb) #- '{formats,stories}'
      when a.insights ? 'formats' and (s.story_stats ?| array['avg_views', 'avg_reach', 'avg_interactions']) then
        jsonb_set(a.insights, '{formats,stories}',
          coalesce(a.insights #> '{formats,stories}', '{"posts": 0}'::jsonb)
          || jsonb_strip_nulls(jsonb_build_object(
               'avg_views', s.story_stats -> 'avg_views',
               'avg_reach', s.story_stats -> 'avg_reach',
               'avg_interactions', s.story_stats -> 'avg_interactions'))
          || '{"manual": true}'::jsonb)
      else a.insights end,
    'updated_at', a.last_sync_at,
    'history', coalesce((
      select jsonb_agg(jsonb_build_object('day', h.day, 'followers', h.followers) order by h.day)
      from public.ig_followers_history h where h.creator_id = s.id and h.day >= current_date - 90), '[]'::jsonb),
    'top', coalesce((
      select jsonb_agg(t) from (
        select jsonb_build_object('permalink', m.permalink, 'thumbnail_url', m.thumbnail_url, 'media_type', m.media_type,
          'product_type', m.product_type, 'views', m.views, 'reach', m.reach, 'interactions', m.interactions,
          'likes', m.likes, 'comments', m.comments, 'posted_at', m.posted_at) t
        from (select * from public.ig_media where creator_id = s.id and product_type <> 'STORY' order by posted_at desc limit 30) m
        order by coalesce(m.views, m.reach, m.interactions, m.likes, 0) desc
        limit 6) x), '[]'::jsonb),
    -- Engagement by Reach (ERR) on her last 10 Reels of each kind (3+ days old): own vs collab Reels.
    'reels_split', (
      select jsonb_build_object(
        'own', jsonb_build_object(
          'posts', count(*) filter (where not k.collab and k.n <= 10),
          'avg_interactions', round(avg(k.inter) filter (where not k.collab and k.n <= 10)),
          'er', coalesce(
            case when sum(k.reach) filter (where not k.collab and k.n <= 10 and k.reach > 0) > 0
              then round((sum(k.inter) filter (where not k.collab and k.n <= 10 and k.reach > 0) / sum(k.reach) filter (where not k.collab and k.n <= 10 and k.reach > 0)) * 100, 2)
            end,
            case when a.followers > 0 then round(avg(k.inter) filter (where not k.collab and k.n <= 10) / a.followers * 100, 2) end
          )
        ),
        'collab', jsonb_build_object(
          'posts', count(*) filter (where k.collab and k.n <= 10),
          'avg_interactions', round(avg(k.inter) filter (where k.collab and k.n <= 10)),
          'er', coalesce(
            case when sum(k.reach) filter (where k.collab and k.n <= 10 and k.reach > 0) > 0
              then round((sum(k.inter) filter (where k.collab and k.n <= 10 and k.reach > 0) / sum(k.reach) filter (where k.collab and k.n <= 10 and k.reach > 0)) * 100, 2)
            end,
            case when a.followers > 0 then round(avg(k.inter) filter (where k.collab and k.n <= 10) / a.followers * 100, 2) end
          )
        )
      )
      from (
        select r.inter, r.reach, r.collab, row_number() over (partition by r.collab order by r.posted_at desc) as n
        from (
          select m.posted_at,
            coalesce(m.interactions, coalesce(m.likes, 0) + coalesce(m.comments, 0) + coalesce(m.saves, 0) + coalesce(m.shares, 0))::numeric as inter,
            m.reach::numeric as reach,
            (exists (select 1 from public.collab_posts p where p.media_id = m.id)
              or split_part(coalesce(m.caption, ''), E'\n', 1) ~* '#(ad|collab|sponsored|paidpartnership|partner)([^a-z]|$)') as collab
          from public.ig_media m
          where m.creator_id = s.id and m.product_type <> 'STORY' and (m.product_type = 'REELS' or m.media_type = 'VIDEO')
            and m.posted_at < now() - interval '3 days' and coalesce(m.interactions, m.likes, m.comments) is not null
        ) r
      ) k)
  ) end
  from public.creator_settings s, public.ig_account a
  where s.id = private.page_creator() and a.id = s.id;
$$;

create or replace function public.my_insights()
returns jsonb
language sql
stable security definer
set search_path = public
as $$
  select case when not a.connected then null else jsonb_build_object(
    'display_name', s.display_name, 'handle', s.handle, 'niche', s.niche, 'city', s.city,
    'username', a.username, 'profile_picture_url', a.profile_picture_url,
    'followers', a.followers, 'media_count', a.media_count,
    'engagement_rate', a.engagement_rate, 'avg_views', a.avg_views, 'avg_reach', a.avg_reach,
    'demographics', a.demographics,
    'insights', case
      when a.insights ? 'formats' and (s.story_stats ?| array['avg_views', 'avg_reach', 'avg_interactions']) then
        jsonb_set(a.insights, '{formats,stories}',
          coalesce(a.insights #> '{formats,stories}', '{"posts": 0}'::jsonb)
          || jsonb_strip_nulls(jsonb_build_object(
               'avg_views', s.story_stats -> 'avg_views',
               'avg_reach', s.story_stats -> 'avg_reach',
               'avg_interactions', s.story_stats -> 'avg_interactions'))
          || '{"manual": true}'::jsonb)
      else a.insights end,
    'updated_at', a.last_sync_at,
    'history', coalesce((
      select jsonb_agg(jsonb_build_object('day', h.day, 'followers', h.followers) order by h.day)
      from public.ig_followers_history h where h.creator_id = s.id and h.day >= current_date - 90), '[]'::jsonb),
    'top', coalesce((
      select jsonb_agg(t) from (
        select jsonb_build_object('permalink', m.permalink, 'thumbnail_url', m.thumbnail_url, 'media_type', m.media_type,
          'product_type', m.product_type, 'views', m.views, 'reach', m.reach, 'interactions', m.interactions,
          'likes', m.likes, 'comments', m.comments, 'posted_at', m.posted_at) t
        from (select * from public.ig_media where creator_id = s.id and product_type <> 'STORY' order by posted_at desc limit 30) m
        order by coalesce(m.views, m.reach, m.interactions, m.likes, 0) desc
        limit 6) x), '[]'::jsonb),
    -- Engagement by Reach (ERR) on her last 10 Reels of each kind (3+ days old): own vs collab Reels.
    'reels_split', (
      select jsonb_build_object(
        'own', jsonb_build_object(
          'posts', count(*) filter (where not k.collab and k.n <= 10),
          'avg_interactions', round(avg(k.inter) filter (where not k.collab and k.n <= 10)),
          'er', coalesce(
            case when sum(k.reach) filter (where not k.collab and k.n <= 10 and k.reach > 0) > 0
              then round((sum(k.inter) filter (where not k.collab and k.n <= 10 and k.reach > 0) / sum(k.reach) filter (where not k.collab and k.n <= 10 and k.reach > 0)) * 100, 2)
            end,
            case when a.followers > 0 then round(avg(k.inter) filter (where not k.collab and k.n <= 10) / a.followers * 100, 2) end
          )
        ),
        'collab', jsonb_build_object(
          'posts', count(*) filter (where k.collab and k.n <= 10),
          'avg_interactions', round(avg(k.inter) filter (where k.collab and k.n <= 10)),
          'er', coalesce(
            case when sum(k.reach) filter (where k.collab and k.n <= 10 and k.reach > 0) > 0
              then round((sum(k.inter) filter (where k.collab and k.n <= 10 and k.reach > 0) / sum(k.reach) filter (where k.collab and k.n <= 10 and k.reach > 0)) * 100, 2)
            end,
            case when a.followers > 0 then round(avg(k.inter) filter (where k.collab and k.n <= 10) / a.followers * 100, 2) end
          )
        )
      )
      from (
        select r.inter, r.reach, r.collab, row_number() over (partition by r.collab order by r.posted_at desc) as n
        from (
          select m.posted_at,
            coalesce(m.interactions, coalesce(m.likes, 0) + coalesce(m.comments, 0) + coalesce(m.saves, 0) + coalesce(m.shares, 0))::numeric as inter,
            m.reach::numeric as reach,
            (exists (select 1 from public.collab_posts p where p.media_id = m.id)
              or split_part(coalesce(m.caption, ''), E'\n', 1) ~* '#(ad|collab|sponsored|paidpartnership|partner)([^a-z]|$)') as collab
          from public.ig_media m
          where m.creator_id = s.id and m.product_type <> 'STORY' and (m.product_type = 'REELS' or m.media_type = 'VIDEO')
            and m.posted_at < now() - interval '3 days' and coalesce(m.interactions, m.likes, m.comments) is not null
        ) r
      ) k)
  ) end
  from public.creator_settings s, public.ig_account a
  where s.id = public.current_creator() and a.id = s.id;
$$;

-- Align brand-side creator_card() with the centralized ERR stored in ig_account.engagement_rate
-- (falling back to 30-day engaged/reach only if engagement_rate is null).
create or replace function private.creator_card(p_id integer)
returns jsonb
language sql stable security definer
set search_path = public
as $$
  select jsonb_build_object(
    'id', s.id,
    'slug', s.slug,
    'name', s.display_name,
    'niche', s.niche,
    'city', s.city,
    'handle', s.handle,
    'accepting', s.accepting,
    'kinds', to_jsonb(s.offered_kinds),
    'languages', to_jsonb(s.content_languages),
    'photo', case when a.connected then nullif(a.profile_picture_url, '') end,
    'followers', case when a.connected then a.followers end,
    'engagement', case when a.connected then coalesce(
      a.engagement_rate,
      case
        when (a.insights -> 'totals' ->> 'reach') ~ '^\d+$'
         and (a.insights -> 'totals' ->> 'accounts_engaged') ~ '^\d+$'
         and (a.insights -> 'totals' ->> 'reach')::numeric > 0
         and (a.insights -> 'totals' ->> 'accounts_engaged')::numeric >= 0
         and (a.insights -> 'totals' ->> 'accounts_engaged')::numeric <= (a.insights -> 'totals' ->> 'reach')::numeric
        then round(
          ((a.insights -> 'totals' ->> 'accounts_engaged')::numeric * 100.0)
          / (a.insights -> 'totals' ->> 'reach')::numeric,
          2
        )
      end
    ) end,
    'avg_views', case when a.connected then a.avg_views end,
    'trust', private.creator_trust(s.id),
    'health', case when a.connected and a.health ? 'checks' then a.health end
  )
  from public.creator_settings s
  left join public.ig_account a on a.id = s.id
  where s.id = p_id;
$$;
revoke execute on function private.creator_card(integer) from public, anon, authenticated;

-- Backfill existing connected creators to ERR immediately from stored ig_media (last 10 settled non-Story posts).
with ranked as (
  select
    m.creator_id,
    coalesce(m.interactions, coalesce(m.likes, 0) + coalesce(m.comments, 0) + coalesce(m.saves, 0) + coalesce(m.shares, 0))::numeric as inter,
    m.reach::numeric as reach,
    row_number() over (partition by m.creator_id order by m.posted_at desc) as rn
  from public.ig_media m
  where coalesce(m.product_type, '') <> 'STORY'
    and coalesce(m.media_type, '') <> 'STORY'
    and m.posted_at < now() - interval '3 days'
    and coalesce(m.interactions, m.likes, m.comments) is not null
),
err_calc as (
  select
    creator_id,
    round((sum(inter) filter (where reach > 0) / nullif(sum(reach) filter (where reach > 0), 0)) * 100, 2) as err
  from ranked
  where rn <= 10
  group by creator_id
)
update public.ig_account a
set engagement_rate = e.err
from err_calc e
where a.id = e.creator_id
  and e.err is not null;

update public.creator_settings s
set engagement = trim_scale(round(a.engagement_rate, 2))::text || '%'
from public.ig_account a
where a.id = s.id
  and a.connected
  and a.engagement_rate is not null;
