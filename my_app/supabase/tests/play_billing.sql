-- Run only against a disposable/staging Supabase DB after migration; rolls back all fixtures.
begin;
insert into auth.users(id, email, raw_user_meta_data) values
 ('88888888-1111-4444-8888-111111111111', 'play-policy-test-1@example.invalid', '{}'),
 ('88888888-2222-4444-8888-222222222222', 'play-policy-test-2@example.invalid', '{}');
select set_config('request.jwt.claim.sub', '88888888-1111-4444-8888-111111111111', true);

do $$
declare result jsonb; first_request timestamptz; second_request timestamptz;
begin
  assert not has_table_privilege('authenticated', 'public.play_subscriptions', 'SELECT');
  assert not has_table_privilege('authenticated', 'public.play_subscriptions', 'INSERT');
  assert not has_function_privilege('authenticated', 'public.record_play_subscription(uuid,text,text,timestamptz,boolean,timestamptz)', 'EXECUTE');
  assert not has_function_privilege('anon', 'public.request_account_deletion()', 'EXECUTE');

  result := public.validate_or_start_subscription();
  assert result->>'plan' = 'trial';

  perform public.record_play_subscription(auth.uid(), 'fixture-token', 'premium', now()+interval '5 minutes', true, now());
  result := public.validate_or_start_subscription();
  assert result->>'plan' = 'google_play' and result->>'status' = 'active',
    'An active Play purchase must take precedence over a longer free trial';

  perform public.record_play_subscription(auth.uid(), 'fixture-token', 'premium', now()+interval '30 days', true, now());
  result := public.validate_or_start_subscription();
  assert result->>'plan' = 'google_play' and result->>'status' = 'active';

  -- Idempotent callback; older state cannot replace a more recent verification.
  perform public.record_play_subscription(auth.uid(), 'fixture-token', 'premium', now()+interval '30 days', true, now());
  perform public.record_play_subscription(auth.uid(), 'fixture-token', 'premium', now(), false, now()-interval '1 minute');
  assert (select count(*) from public.play_subscriptions where purchase_token='fixture-token') = 1;
  assert (select active from public.play_subscriptions where purchase_token='fixture-token');
  begin
    perform public.record_play_subscription('88888888-2222-4444-8888-222222222222', 'fixture-token', 'premium', now()+interval '30 days', true, now());
    raise exception 'Cross-account token accepted';
  exception when insufficient_privilege then null;
  end;

  update public.play_subscriptions set verified_at = now()-interval '4 minutes' where purchase_token='fixture-token';
  result := public.validate_or_start_subscription();
  assert result->>'plan' = 'trial';

  update public.subscriptions set plan='monthly', status='active', expires_at=now()+interval '60 days' where user_id=auth.uid();
  perform public.record_play_subscription(auth.uid(), 'fixture-token', 'premium', now()+interval '30 days', true, now());
  result := public.validate_or_start_subscription();
  assert result->>'plan' = 'monthly';

  first_request := public.request_account_deletion();
  second_request := public.request_account_deletion();
  assert first_request = second_request;
  assert (select count(*) from public.account_deletion_requests where user_id=auth.uid()) = 1;
end;
$$;

set local role authenticated;
select public.request_account_deletion();
select public.validate_or_start_subscription();
reset role;
select set_config('request.jwt.claim.sub', '', true);
do $$ begin
  begin
    perform public.request_account_deletion();
    raise exception 'Anonymous request accepted';
  exception when insufficient_privilege then null;
  end;
end; $$;
rollback;
