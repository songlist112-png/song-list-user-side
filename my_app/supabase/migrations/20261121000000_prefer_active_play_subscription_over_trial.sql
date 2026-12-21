begin;

create or replace function public.validate_or_start_subscription()
returns jsonb language plpgsql security definer set search_path = '' as $$
declare website jsonb; play public.play_subscriptions%rowtype;
begin
  if auth.uid() is null then
    raise exception 'Authentication required' using errcode = '42501';
  end if;
  website := public.validate_or_start_website_subscription();
  select * into play from public.play_subscriptions
  where user_id = auth.uid() and active and expires_at > now()
    and verified_at > now() - interval '3 minutes'
  order by expires_at desc limit 1;

  -- A free trial must not hide an active paid subscription.
  if found and (
    website->>'status' <> 'active'
    or (website->>'expires_at' is not null and play.expires_at > (website->>'expires_at')::timestamptz)
  ) then
    return jsonb_build_object('plan', 'google_play', 'status', 'active',
      'expires_at', play.expires_at, 'last_validated_at', now());
  end if;
  return website;
end;
$$;

commit;
