-- Apply before releasing an app build that selects or writes this column.
alter table public.user_preferences
add column if not exists show_labels boolean not null default true;
