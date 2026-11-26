create schema auth;
create table auth.users(id uuid primary key, email text, raw_user_meta_data jsonb);
create function auth.uid() returns uuid language sql stable as $$
  select nullif(current_setting('request.jwt.claim.sub', true), '')::uuid
$$;
grant usage on schema auth to authenticated, anon, service_role;
create schema storage;
create table storage.buckets(id text primary key, name text, public boolean, file_size_limit bigint, allowed_mime_types text[]);
\ir ../../../my_app/supabase/migrations/20260723183152_subscription.sql
\ir ../../../my_app/supabase/migrations/20260811000000_secure_subscription_validation.sql
\ir ../../../my_app/supabase/migrations/20260822010000_extend_trial_to_14_days.sql
\ir ../../../my_app/supabase/migrations/20261117000000_play_billing_and_account_requests.sql
