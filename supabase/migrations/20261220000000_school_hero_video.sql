-- Each school's own film at the top of Home in the phone app, set by Godview
-- admins from /admin. Without one, the app plays its built-in film.
--
-- The video and a still from it (shown while the video loads) live in a
-- public bucket, under the school's id. Only Godview admins write there.

alter table public.schools
  add column if not exists hero_video_path text,
  add column if not exists hero_poster_path text;

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('school-videos', 'school-videos', true, 20971520, array['video/mp4', 'image/jpeg'])
on conflict (id) do nothing;

create policy "godview admins upload school videos" on storage.objects
  for insert to authenticated
  with check (bucket_id = 'school-videos' and public.is_godview_admin());

create policy "godview admins replace school videos" on storage.objects
  for update to authenticated
  using (bucket_id = 'school-videos' and public.is_godview_admin())
  with check (bucket_id = 'school-videos' and public.is_godview_admin());

create policy "godview admins remove school videos" on storage.objects
  for delete to authenticated
  using (bucket_id = 'school-videos' and public.is_godview_admin());

-- Set (both paths) or clear (both null) a school's film.
create function public.admin_set_hero(p_school uuid, p_video_path text, p_poster_path text) returns void
language plpgsql security definer set search_path = '' as $$
begin
  perform public.godview_admin_check();
  if (p_video_path is null) <> (p_poster_path is null) then
    raise exception 'A film needs its still' using errcode = '22023';
  end if;
  if p_video_path is not null and (split_part(p_video_path, '/', 1) <> p_school::text or split_part(p_poster_path, '/', 1) <> p_school::text) then
    raise exception 'That file belongs to another school' using errcode = '22023';
  end if;
  update public.schools set hero_video_path = p_video_path, hero_poster_path = p_poster_path where id = p_school;
  if not found then
    raise exception 'School not found' using errcode = 'P0002';
  end if;
end
$$;

revoke execute on function public.admin_set_hero(uuid, text, text) from public, anon;
grant execute on function public.admin_set_hero(uuid, text, text) to authenticated;

-- The list now carries each school's film.
drop function public.admin_schools();
create function public.admin_schools()
returns table (
  id uuid, name text, short_name text, slug text, logo_path text, plan text, join_code text,
  city text, created_at timestamptz, archived_at timestamptz,
  owners text[], staff bigint, students bigint, payments bigint, session text,
  hero_video_path text, hero_poster_path text
)
language plpgsql stable security definer set search_path = '' as $$
begin
  perform public.godview_admin_check();
  return query
  select s.id, s.name, s.short_name, s.slug, s.logo_path, s.plan, s.join_code, s.city, s.created_at, s.archived_at,
    coalesce((select array_agg(m.email order by m.email) from public.school_members m where m.school_id = s.id and m.role = 'owner'), '{}'),
    (select count(*) from public.school_members m where m.school_id = s.id),
    -- Active students in the latest session
    (select count(*) from public.student_enrolments e
      where e.school_id = s.id and e.status = 'active'
        and e.session_id = (select a.id from public.academic_sessions a where a.school_id = s.id order by a.starts_on desc limit 1)),
    (select count(*) from public.fee_payments p where p.school_id = s.id),
    (select a.name from public.academic_sessions a where a.school_id = s.id order by a.starts_on desc limit 1),
    s.hero_video_path, s.hero_poster_path
  from public.schools s
  order by s.archived_at is not null, s.created_at;
end
$$;

revoke execute on function public.admin_schools() from public, anon;
grant execute on function public.admin_schools() to authenticated;
