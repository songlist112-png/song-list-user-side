-- Run on a disposable Supabase database after applying migrations.
begin;
set local time zone 'Asia/Singapore';

insert into auth.users(id, email, raw_user_meta_data)
values ('88888888-3333-4444-8888-333333333333', 'trial-duration@example.invalid', '{}');
select set_config('request.jwt.claim.sub', '88888888-3333-4444-8888-333333333333', true);

set local role authenticated;
do $$
declare
  result jsonb;
  expiration timestamptz;
begin
  assert not has_function_privilege(current_user, 'public.validate_or_start_website_subscription()', 'EXECUTE');

  result := public.validate_or_start_subscription();
  assert result->>'status' = 'trial';
  expiration := (result->>'expires_at')::timestamptz;
  assert (expiration at time zone 'America/New_York') - (now() at time zone 'America/New_York')
    = interval '60 days', 'Trial must span 60 Eastern calendar days';

  result := public.validate_or_start_subscription();
  assert (result->>'expires_at')::timestamptz = expiration, 'Validation must preserve original expiry';
end;
$$;
rollback;
