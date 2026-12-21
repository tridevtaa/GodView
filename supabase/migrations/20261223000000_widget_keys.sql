-- Home screen widgets (iPhone and Android) refresh on their own, without the
-- app open. Each phone gets a random key when Home loads; the widget sends it
-- to the widget function, which reads the figures as that person, under the
-- same rules as the app. Only a hash of the key is kept. Nobody reads this
-- table through the API: the function reaches it over its own connection.

create table public.widget_keys (
  key_hash text primary key,
  user_id uuid not null references auth.users (id) on delete cascade,
  school_id uuid not null references public.schools (id) on delete cascade,
  -- Parents: the child the widget shows. Staff: null.
  student_id uuid references public.students (id) on delete cascade,
  created_at timestamptz not null default now(),
  used_at timestamptz not null default now()
);

create index widget_keys_user on public.widget_keys (user_id);

alter table public.widget_keys enable row level security;
revoke all on public.widget_keys from anon, authenticated;
