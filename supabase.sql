create table if not exists public.profiles (
  id uuid primary key references auth.users (id) on delete cascade,
  display_name text not null,
  age smallint,
  city text,
  drink text,
  bio text,
  photo_url text,
  photo_urls text[] not null default '{}',
  photo_paths text[] not null default '{}',
  interests text[] not null default '{}',
  pronouns text,
  occupation text,
  languages text[] not null default '{}',
  looking_for text,
  is_active boolean not null default false,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint profiles_adult_age check (age is null or age between 18 and 120),
  constraint profiles_active_fields check (
    not is_active or (
      age is not null and
      nullif(btrim(display_name), '') is not null and
      nullif(btrim(city), '') is not null and
      nullif(btrim(drink), '') is not null and
      nullif(btrim(bio), '') is not null and
      photo_url is not null and
      photo_url ~ '^https?://' and
      cardinality(interests) > 0
    )
  ),
  constraint profiles_interest_count check (cardinality(interests) <= 12),
  constraint profiles_language_count check (cardinality(languages) <= 8),
  constraint profiles_photo_urls_count check (cardinality(photo_urls) <= 3),
  constraint profiles_photo_paths_count check (cardinality(photo_paths) <= 3)
);

alter table public.profiles
  add column if not exists photo_urls text[] not null default '{}',
  add column if not exists photo_paths text[] not null default '{}';

update public.profiles
set photo_urls = array[photo_url]
where cardinality(photo_urls) = 0 and photo_url is not null;

do $$
begin
  if not exists (
    select 1 from pg_constraint
    where conname = 'profiles_photo_urls_count'
      and conrelid = 'public.profiles'::regclass
  ) then
    alter table public.profiles
      add constraint profiles_photo_urls_count check (cardinality(photo_urls) <= 3);
  end if;
  if not exists (
    select 1 from pg_constraint
    where conname = 'profiles_photo_paths_count'
      and conrelid = 'public.profiles'::regclass
  ) then
    alter table public.profiles
      add constraint profiles_photo_paths_count check (cardinality(photo_paths) <= 3);
  end if;
end;
$$;

create table if not exists public.swipes (
  swiper_id uuid not null references auth.users (id) on delete cascade,
  swiped_id uuid not null references auth.users (id) on delete cascade,
  action text not null check (action in ('like', 'pass')),
  created_at timestamptz not null default now(),
  primary key (swiper_id, swiped_id),
  constraint swipes_not_self check (swiper_id <> swiped_id)
);

create table if not exists public.matches (
  id uuid primary key default gen_random_uuid(),
  user1_id uuid not null references auth.users (id) on delete cascade,
  user2_id uuid not null references auth.users (id) on delete cascade,
  created_at timestamptz not null default now(),
  constraint matches_sorted_pair check (user1_id < user2_id),
  constraint matches_unique_pair unique (user1_id, user2_id)
);

create table if not exists public.messages (
  id uuid primary key default gen_random_uuid(),
  match_id uuid not null references public.matches (id) on delete cascade,
  sender_id uuid not null references auth.users (id) on delete cascade,
  body text not null check (char_length(btrim(body)) between 1 and 1000),
  created_at timestamptz not null default now()
);

create table if not exists public.notifications (
  id uuid primary key default gen_random_uuid(),
  recipient_id uuid not null references auth.users (id) on delete cascade,
  actor_id uuid not null references auth.users (id) on delete cascade,
  related_user_id uuid not null references auth.users (id) on delete cascade,
  match_id uuid not null references public.matches (id) on delete cascade,
  kind text not null check (kind in ('match', 'message')),
  title text not null,
  detail text not null,
  created_at timestamptz not null default now(),
  read_at timestamptz
);

create table if not exists public.blocks (
  blocker_id uuid not null references auth.users (id) on delete cascade,
  blocked_id uuid not null references auth.users (id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (blocker_id, blocked_id),
  constraint blocks_not_self check (blocker_id <> blocked_id)
);

create index if not exists swipes_swiped_id_idx on public.swipes (swiped_id);
create index if not exists matches_user2_id_idx on public.matches (user2_id);
create index if not exists messages_match_created_idx on public.messages (match_id, created_at);
create index if not exists notifications_recipient_created_idx on public.notifications (recipient_id, created_at desc);
create index if not exists blocks_blocked_id_idx on public.blocks (blocked_id);

alter table public.profiles enable row level security;
alter table public.swipes enable row level security;
alter table public.matches enable row level security;
alter table public.messages enable row level security;
alter table public.notifications enable row level security;
alter table public.blocks enable row level security;

create or replace function public.touch_updated_at()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  new.updated_at := now();
  return new;
end;
$$;

drop trigger if exists profiles_touch_updated_at on public.profiles;
create trigger profiles_touch_updated_at
before update on public.profiles
for each row execute function public.touch_updated_at();

create or replace function public.create_profile_for_new_user()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_name text;
begin
  v_name := nullif(btrim(new.raw_user_meta_data ->> 'display_name'), '');
  if v_name is null then
    v_name := nullif(btrim(concat_ws(' ',
      new.raw_user_meta_data ->> 'first_name',
      new.raw_user_meta_data ->> 'last_name'
    )), '');
  end if;
  if v_name is null then
    v_name := split_part(coalesce(new.email, 'Vybely member'), '@', 1);
  end if;

  insert into public.profiles (id, display_name)
  values (new.id, left(v_name, 80))
  on conflict (id) do nothing;
  return new;
end;
$$;

drop trigger if exists auth_user_created_profile on auth.users;
create trigger auth_user_created_profile
after insert on auth.users
for each row execute function public.create_profile_for_new_user();

insert into public.profiles (id, display_name)
select
  u.id,
  left(coalesce(
    nullif(btrim(u.raw_user_meta_data ->> 'display_name'), ''),
    nullif(btrim(concat_ws(' ', u.raw_user_meta_data ->> 'first_name', u.raw_user_meta_data ->> 'last_name')), ''),
    split_part(coalesce(u.email, 'Vybely member'), '@', 1)
  ), 80)
from auth.users u
on conflict (id) do nothing;

create or replace function public.is_blocked_between(p_first uuid, p_second uuid)
returns boolean
language plpgsql
stable
security definer
set search_path = ''
as $$
begin
  if auth.uid() is null or auth.uid() not in (p_first, p_second) then
    return true;
  end if;
  return exists (
    select 1
    from public.blocks b
    where (b.blocker_id = p_first and b.blocked_id = p_second)
       or (b.blocker_id = p_second and b.blocked_id = p_first)
  );
end;
$$;

create or replace function public.create_match_for_mutual_likes()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_user1 uuid;
  v_user2 uuid;
  v_match_id uuid;
  v_name1 text;
  v_name2 text;
begin
  if new.action <> 'like' or not exists (
    select 1
    from public.swipes reverse_swipe
    where reverse_swipe.swiper_id = new.swiped_id
      and reverse_swipe.swiped_id = new.swiper_id
      and reverse_swipe.action = 'like'
  ) then
    return new;
  end if;

  if exists (
    select 1 from public.blocks b
    where (b.blocker_id = new.swiper_id and b.blocked_id = new.swiped_id)
       or (b.blocker_id = new.swiped_id and b.blocked_id = new.swiper_id)
  ) then
    return new;
  end if;

  if new.swiper_id < new.swiped_id then
    v_user1 := new.swiper_id;
    v_user2 := new.swiped_id;
  else
    v_user1 := new.swiped_id;
    v_user2 := new.swiper_id;
  end if;

  insert into public.matches (user1_id, user2_id)
  values (v_user1, v_user2)
  on conflict (user1_id, user2_id) do nothing
  returning id into v_match_id;

  if v_match_id is null then
    return new;
  end if;

  select p.display_name into v_name1 from public.profiles p where p.id = v_user1;
  select p.display_name into v_name2 from public.profiles p where p.id = v_user2;

  insert into public.notifications (recipient_id, actor_id, related_user_id, match_id, kind, title, detail)
  values
    (v_user1, v_user2, v_user2, v_match_id, 'match', 'It’s a match!', coalesce(v_name2, 'Someone') || ' liked you back.'),
    (v_user2, v_user1, v_user1, v_match_id, 'match', 'It’s a match!', coalesce(v_name1, 'Someone') || ' liked you back.');
  return new;
end;
$$;

drop trigger if exists swipes_create_mutual_match on public.swipes;
create trigger swipes_create_mutual_match
after insert on public.swipes
for each row execute function public.create_match_for_mutual_likes();

create or replace function public.notify_match_message()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_recipient uuid;
  v_sender_name text;
begin
  select case
    when m.user1_id = new.sender_id then m.user2_id
    else m.user1_id
  end into v_recipient
  from public.matches m
  where m.id = new.match_id;

  if v_recipient is null then
    return new;
  end if;

  select p.display_name into v_sender_name
  from public.profiles p
  where p.id = new.sender_id;

  insert into public.notifications (recipient_id, actor_id, related_user_id, match_id, kind, title, detail)
  values (
    v_recipient,
    new.sender_id,
    new.sender_id,
    new.match_id,
    'message',
    'New message from ' || coalesce(v_sender_name, 'your match'),
    left(new.body, 120)
  );
  return new;
end;
$$;

drop trigger if exists messages_create_notification on public.messages;
create trigger messages_create_notification
after insert on public.messages
for each row execute function public.notify_match_message();

create or replace function public.remove_relationships_on_block()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  delete from public.matches m
  where (m.user1_id = new.blocker_id and m.user2_id = new.blocked_id)
     or (m.user1_id = new.blocked_id and m.user2_id = new.blocker_id);
  delete from public.swipes s
  where (s.swiper_id = new.blocker_id and s.swiped_id = new.blocked_id)
     or (s.swiper_id = new.blocked_id and s.swiped_id = new.blocker_id);
  delete from public.notifications n
  where (n.recipient_id = new.blocker_id and n.related_user_id = new.blocked_id)
     or (n.recipient_id = new.blocked_id and n.related_user_id = new.blocker_id);
  return new;
end;
$$;

drop trigger if exists blocks_remove_relationships on public.blocks;
create trigger blocks_remove_relationships
after insert on public.blocks
for each row execute function public.remove_relationships_on_block();

create or replace function public.get_discovery_profiles()
returns setof public.profiles
language plpgsql
stable
security definer
set search_path = ''
as $$
begin
  if auth.uid() is null then
    raise exception 'Sign in to discover profiles';
  end if;
  if not exists (
    select 1 from public.profiles me
    where me.id = auth.uid() and me.is_active
  ) then
    raise exception 'Complete your profile before discovering people';
  end if;

  return query
  select candidate.*
  from public.profiles candidate
  where candidate.is_active
    and candidate.age >= 18
    and candidate.id <> auth.uid()
    and not exists (
      select 1 from public.swipes s
      where s.swiper_id = auth.uid() and s.swiped_id = candidate.id
    )
    and not exists (
      select 1 from public.matches m
      where (m.user1_id = auth.uid() and m.user2_id = candidate.id)
         or (m.user2_id = auth.uid() and m.user1_id = candidate.id)
    )
    and not exists (
      select 1 from public.blocks b
      where (b.blocker_id = auth.uid() and b.blocked_id = candidate.id)
         or (b.blocker_id = candidate.id and b.blocked_id = auth.uid())
    );
end;
$$;

create or replace function public.submit_swipe(p_target uuid, p_action text)
returns table (matched boolean)
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_user uuid := auth.uid();
  v_pair_key text;
begin
  if v_user is null then
    raise exception 'Sign in to swipe';
  end if;
  if p_action is null or p_action not in ('like', 'pass') then
    raise exception 'Swipe action must be like or pass';
  end if;
  if p_target is null or p_target = v_user then
    raise exception 'Invalid profile';
  end if;
  if not exists (
    select 1 from public.profiles p
    where p.id = v_user and p.is_active
  ) then
    raise exception 'Complete your profile before swiping';
  end if;
  if not exists (
    select 1 from public.profiles p
    where p.id = p_target and p.is_active and p.age >= 18
  ) then
    raise exception 'That profile is not available';
  end if;
  if exists (
    select 1 from public.blocks b
    where (b.blocker_id = v_user and b.blocked_id = p_target)
       or (b.blocker_id = p_target and b.blocked_id = v_user)
  ) then
    raise exception 'That profile is not available';
  end if;

  v_pair_key := least(v_user::text, p_target::text) || ':' || greatest(v_user::text, p_target::text);
  perform pg_advisory_xact_lock(hashtextextended(v_pair_key, 0));

  insert into public.swipes (swiper_id, swiped_id, action)
  values (v_user, p_target, p_action)
  on conflict (swiper_id, swiped_id) do nothing;

  return query
  select exists (
    select 1 from public.matches m
    where (m.user1_id = v_user and m.user2_id = p_target)
       or (m.user2_id = v_user and m.user1_id = p_target)
  );
end;
$$;

drop policy if exists "Profiles visible to members" on public.profiles;
create policy "Profiles visible to members" on public.profiles
for select to authenticated
using (is_active or id = (select auth.uid()));

drop policy if exists "Members create own profile" on public.profiles;
create policy "Members create own profile" on public.profiles
for insert to authenticated
with check (id = (select auth.uid()));

drop policy if exists "Members update own profile" on public.profiles;
create policy "Members update own profile" on public.profiles
for update to authenticated
using (id = (select auth.uid()))
with check (id = (select auth.uid()));

drop policy if exists "Members read own swipes" on public.swipes;
create policy "Members read own swipes" on public.swipes
for select to authenticated
using (swiper_id = (select auth.uid()));

drop policy if exists "Matched members read their matches" on public.matches;
create policy "Matched members read their matches" on public.matches
for select to authenticated
using (
  ((user1_id = (select auth.uid())) or (user2_id = (select auth.uid())))
  and not public.is_blocked_between(user1_id, user2_id)
);

drop policy if exists "Matched members read messages" on public.messages;
create policy "Matched members read messages" on public.messages
for select to authenticated
using (
  exists (
    select 1 from public.matches m
    where m.id = match_id
      and ((m.user1_id = (select auth.uid())) or (m.user2_id = (select auth.uid())))
      and not public.is_blocked_between(m.user1_id, m.user2_id)
  )
);

drop policy if exists "Matched members send messages" on public.messages;
create policy "Matched members send messages" on public.messages
for insert to authenticated
with check (
  sender_id = (select auth.uid())
  and exists (
    select 1 from public.matches m
    where m.id = match_id
      and ((m.user1_id = (select auth.uid())) or (m.user2_id = (select auth.uid())))
      and not public.is_blocked_between(m.user1_id, m.user2_id)
  )
);

drop policy if exists "Members read their notifications" on public.notifications;
create policy "Members read their notifications" on public.notifications
for select to authenticated
using (recipient_id = (select auth.uid()));

drop policy if exists "Members update their notifications" on public.notifications;
create policy "Members update their notifications" on public.notifications
for update to authenticated
using (recipient_id = (select auth.uid()))
with check (recipient_id = (select auth.uid()));

drop policy if exists "Members read their blocks" on public.blocks;
create policy "Members read their blocks" on public.blocks
for select to authenticated
using (blocker_id = (select auth.uid()));

drop policy if exists "Members create their blocks" on public.blocks;
create policy "Members create their blocks" on public.blocks
for insert to authenticated
with check (blocker_id = (select auth.uid()) and blocked_id <> (select auth.uid()));

drop policy if exists "Members remove their blocks" on public.blocks;
create policy "Members remove their blocks" on public.blocks
for delete to authenticated
using (blocker_id = (select auth.uid()));

revoke all on public.profiles, public.swipes, public.matches, public.messages, public.notifications, public.blocks from anon, authenticated;
grant select, insert on public.profiles to authenticated;
grant update (display_name, age, city, drink, bio, photo_url, photo_urls, photo_paths, interests, pronouns, occupation, languages, looking_for, is_active)
  on public.profiles to authenticated;
grant select on public.swipes, public.matches, public.messages, public.notifications, public.blocks to authenticated;
grant insert on public.messages, public.blocks to authenticated;
grant update (read_at) on public.notifications to authenticated;
grant delete on public.blocks to authenticated;

revoke all on function public.create_profile_for_new_user() from public, anon, authenticated;
revoke all on function public.create_match_for_mutual_likes() from public, anon, authenticated;
revoke all on function public.notify_match_message() from public, anon, authenticated;
revoke all on function public.remove_relationships_on_block() from public, anon, authenticated;
revoke all on function public.touch_updated_at() from public, anon, authenticated;
revoke all on function public.is_blocked_between(uuid, uuid) from public, anon;
revoke all on function public.get_discovery_profiles() from public, anon;
revoke all on function public.submit_swipe(uuid, text) from public, anon;
grant execute on function public.is_blocked_between(uuid, uuid) to authenticated;
grant execute on function public.get_discovery_profiles() to authenticated;
grant execute on function public.submit_swipe(uuid, text) to authenticated;

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values (
  'profile-photos',
  'profile-photos',
  true,
  5242880,
  array['image/jpeg', 'image/png', 'image/webp', 'image/avif']::text[]
)
on conflict (id) do update
set public = excluded.public,
    file_size_limit = excluded.file_size_limit,
    allowed_mime_types = excluded.allowed_mime_types;

drop policy if exists "Public profile photos are readable" on storage.objects;
create policy "Public profile photos are readable" on storage.objects
for select to public
using (bucket_id = 'profile-photos');

drop policy if exists "Members upload their profile photos" on storage.objects;
create policy "Members upload their profile photos" on storage.objects
for insert to authenticated
with check (
  bucket_id = 'profile-photos'
  and (storage.foldername(name))[1] = (select auth.uid())::text
);

drop policy if exists "Members update their profile photos" on storage.objects;
create policy "Members update their profile photos" on storage.objects
for update to authenticated
using (
  bucket_id = 'profile-photos'
  and (storage.foldername(name))[1] = (select auth.uid())::text
)
with check (
  bucket_id = 'profile-photos'
  and (storage.foldername(name))[1] = (select auth.uid())::text
);

drop policy if exists "Members delete their profile photos" on storage.objects;
create policy "Members delete their profile photos" on storage.objects
for delete to authenticated
using (
  bucket_id = 'profile-photos'
  and (storage.foldername(name))[1] = (select auth.uid())::text
);
