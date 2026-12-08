-- The Mattson Album Wall. Lives in the poster-wall Supabase project, fully separate tables (aw_*).
create table public.aw_walls (
  id bigserial primary key,
  slug text not null unique,
  name text not null,
  album_size numeric not null default 12.375 check (album_size between 4 and 30),
  rows int not null default 3 check (rows between 1 and 10),
  segments int not null default 3 check (segments between 1 and 12),
  seg_len numeric not null default 44 check (seg_len between 6 and 600),
  seg_gap numeric not null default 4 check (seg_gap between 0 and 120),
  gap numeric not null default 0.5 check (gap between 0 and 12),
  row_pitch numeric not null default 16 check (row_pitch between 4 and 60),
  bottom_shelf numeric not null default 30 check (bottom_shelf between 0 and 120),
  wall_w numeric not null default 144 check (wall_w between 12 and 1200),
  wall_h numeric not null default 96 check (wall_h between 12 and 600),
  auto_sort boolean not null default true,
  edit_key text not null default encode(extensions.gen_random_bytes(9), 'hex'),
  created_at timestamptz not null default now()
);
create table public.aw_albums (
  id bigserial primary key,
  wall_id bigint not null references public.aw_walls(id) on delete cascade,
  itunes_id bigint not null,
  title text not null,
  artist text,
  release_date date,
  art_url text,
  spotify_url text,
  pos int,
  added_by text,
  created_at timestamptz not null default now(),
  unique (wall_id, itunes_id)
);
create index aw_albums_wall_idx on public.aw_albums (wall_id);
alter table public.aw_walls enable row level security;
alter table public.aw_albums enable row level security;
create policy aw_walls_read on public.aw_walls for select to anon, authenticated using (true);
create policy aw_albums_read on public.aw_albums for select to anon, authenticated using (true);
revoke all on public.aw_walls from anon, authenticated;
revoke all on public.aw_albums from anon, authenticated;
grant select (id, slug, name, album_size, rows, segments, seg_len, seg_gap, gap, row_pitch, bottom_shelf, wall_w, wall_h, auto_sort, created_at) on public.aw_walls to anon, authenticated;
grant select on public.aw_albums to anon, authenticated;

create function public.aw_wall_for(p_slug text, p_key text)
returns public.aw_walls language plpgsql security definer set search_path = public as $$
declare w public.aw_walls;
begin
  select * into w from public.aw_walls where slug = p_slug;
  if w.id is null then raise exception 'Wall not found'; end if;
  if p_key is null or p_key <> w.edit_key then raise exception 'This link is view-only'; end if;
  return w;
end $$;
revoke execute on function public.aw_wall_for(text, text) from public, anon, authenticated;

create function public.aw_check_key(p_slug text, p_key text)
returns boolean language sql security definer set search_path = public stable as $$
  select exists (select 1 from public.aw_walls where slug = p_slug and edit_key = p_key);
$$;

create function public.aw_add(p_slug text, p_key text, p_album jsonb, p_by text default null)
returns public.aw_albums language plpgsql security definer set search_path = public as $$
declare w public.aw_walls; r public.aw_albums; n int;
begin
  w := public.aw_wall_for(p_slug, p_key);
  if exists (select 1 from public.aw_albums where wall_id = w.id and itunes_id = (p_album->>'itunes_id')::bigint) then
    raise exception '% is already on the wall', p_album->>'title';
  end if;
  select count(*) into n from public.aw_albums where wall_id = w.id;
  if n >= 300 then raise exception 'Too many albums'; end if;
  insert into public.aw_albums (wall_id, itunes_id, title, artist, release_date, art_url, spotify_url, pos, added_by)
  values (w.id, (p_album->>'itunes_id')::bigint, left(p_album->>'title', 200), left(p_album->>'artist', 200),
          nullif(p_album->>'release_date', '')::date, nullif(left(p_album->>'art_url', 500), ''),
          nullif(left(p_album->>'spotify_url', 300), ''), null, nullif(left(trim(p_by), 30), ''))
  returning * into r;
  return r;
end $$;

create function public.aw_remove(p_slug text, p_key text, p_id bigint)
returns void language plpgsql security definer set search_path = public as $$
declare w public.aw_walls;
begin
  w := public.aw_wall_for(p_slug, p_key);
  delete from public.aw_albums where id = p_id and wall_id = w.id;
end $$;

-- edit one album's spotify link / release date
create function public.aw_update(p_slug text, p_key text, p_id bigint, p_spotify_url text, p_release_date date)
returns void language plpgsql security definer set search_path = public as $$
declare w public.aw_walls;
begin
  w := public.aw_wall_for(p_slug, p_key);
  if p_spotify_url is not null and p_spotify_url <> '' and p_spotify_url !~ '^https://(open\.spotify\.com|spotify\.link)/' then
    raise exception 'That is not a Spotify link';
  end if;
  update public.aw_albums set spotify_url = nullif(left(p_spotify_url, 300), ''), release_date = coalesce(p_release_date, release_date)
  where id = p_id and wall_id = w.id;
end $$;

-- p_layout: [{"id":1,"pos":0}, ...]; pos null = on the overflow shelf
create function public.aw_set_layout(p_slug text, p_key text, p_layout jsonb)
returns void language plpgsql security definer set search_path = public as $$
declare w public.aw_walls;
begin
  w := public.aw_wall_for(p_slug, p_key);
  update public.aw_albums p set pos = null where p.wall_id = w.id;
  update public.aw_albums p set pos = (e->>'pos')::int
    from jsonb_array_elements(p_layout) e
    where p.wall_id = w.id and p.id = (e->>'id')::bigint
      and (e->>'pos') is not null and (e->>'pos')::int between 0 and 999;
  update public.aw_walls set auto_sort = false where id = w.id;
end $$;

create function public.aw_set_auto(p_slug text, p_key text)
returns void language plpgsql security definer set search_path = public as $$
declare w public.aw_walls;
begin
  w := public.aw_wall_for(p_slug, p_key);
  update public.aw_albums set pos = null where wall_id = w.id;
  update public.aw_walls set auto_sort = true where id = w.id;
end $$;

create function public.aw_set_size(p_slug text, p_key text, p_cfg jsonb)
returns void language plpgsql security definer set search_path = public as $$
declare w public.aw_walls;
begin
  w := public.aw_wall_for(p_slug, p_key);
  update public.aw_walls set
    album_size = least(30, greatest(4, coalesce((p_cfg->>'album_size')::numeric, album_size))),
    rows = least(10, greatest(1, coalesce((p_cfg->>'rows')::int, rows))),
    segments = least(12, greatest(1, coalesce((p_cfg->>'segments')::int, segments))),
    seg_len = least(600, greatest(6, coalesce((p_cfg->>'seg_len')::numeric, seg_len))),
    seg_gap = least(120, greatest(0, coalesce((p_cfg->>'seg_gap')::numeric, seg_gap))),
    gap = least(12, greatest(0, coalesce((p_cfg->>'gap')::numeric, gap))),
    row_pitch = least(60, greatest(4, coalesce((p_cfg->>'row_pitch')::numeric, row_pitch))),
    bottom_shelf = least(120, greatest(0, coalesce((p_cfg->>'bottom_shelf')::numeric, bottom_shelf))),
    wall_w = least(1200, greatest(12, coalesce((p_cfg->>'wall_w')::numeric, wall_w))),
    wall_h = least(600, greatest(12, coalesce((p_cfg->>'wall_h')::numeric, wall_h)))
  where id = w.id;
end $$;

grant execute on function public.aw_check_key(text,text), public.aw_add(text,text,jsonb,text),
  public.aw_remove(text,text,bigint), public.aw_update(text,text,bigint,text,date), public.aw_set_layout(text,text,jsonb),
  public.aw_set_auto(text,text), public.aw_set_size(text,text,jsonb) to anon, authenticated;

insert into public.aw_walls (slug, name) values ('mattson', 'The Mattson Album Wall');
