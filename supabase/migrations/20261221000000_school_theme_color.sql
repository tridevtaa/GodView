-- The school's colour in the phone app: buttons, the tab bar and the main
-- cards. Owners pick it from a fixed palette (Account, App colour); null is
-- the default, Iris. Everyone at the school reads it with the school row.

alter table public.schools
  add column theme_color text
  check (theme_color in ('iris', 'violet', 'orchid', 'berry', 'sunset', 'emerald', 'ocean', 'onyx'));

-- Only owners can update a school row ("owner edits school profile"), so
-- this lets owners, and no one else, change it.
grant update (theme_color) on public.schools to authenticated;
