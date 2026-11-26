begin;

-- Purchase tokens are credentials. Only the verification service can access them.
create table public.play_subscriptions (
  purchase_token text primary key check (char_length(purchase_token) between 1 and 4096),
  user_id uuid not null references auth.users(id) on delete cascade,
  product_id text not null,
  expires_at timestamptz not null,
  active boolean not null,
  verified_at timestamptz not null,
  created_at timestamptz not null default now()
);
create index play_subscriptions_user_idx on public.play_subscriptions(user_id, verified_at desc);
alter table public.play_subscriptions enable row level security;
revoke all on public.play_subscriptions from public, anon, authenticated;
grant select, insert, update, delete on public.play_subscriptions to service_role;

create function public.record_play_subscription(
  p_user_id uuid, p_token text, p_product text, p_expiry timestamptz,
  p_active boolean, p_verified_at timestamptz
) returns void language plpgsql security definer set search_path = '' as $$
declare token_owner uuid;
begin
  insert into public.play_subscriptions(purchase_token, user_id, product_id, expires_at, active, verified_at)
  values(p_token, p_user_id, p_product, p_expiry, p_active, p_verified_at)
  on conflict(purchase_token) do nothing;
  select user_id into token_owner from public.play_subscriptions
  where purchase_token = p_token for update;
  if token_owner is distinct from p_user_id then
    raise exception 'Purchase belongs to another account' using errcode = '42501';
  end if;
  update public.play_subscriptions set product_id = p_product, expires_at = p_expiry,
    active = p_active, verified_at = p_verified_at
  where purchase_token = p_token and verified_at <= p_verified_at;
end;
$$;
revoke all on function public.record_play_subscription(uuid,text,text,timestamptz,boolean,timestamptz) from public, anon, authenticated;
grant execute on function public.record_play_subscription(uuid,text,text,timestamptz,boolean,timestamptz) to service_role;

-- Preserve website/trial logic and its records; combine entitlements at read time.
alter function public.validate_or_start_subscription() rename to validate_or_start_website_subscription;
revoke all on function public.validate_or_start_website_subscription() from public, anon, authenticated;
create function public.validate_or_start_subscription()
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
  if found and (
    website->>'status' not in ('active', 'trial')
    or (website->>'expires_at' is not null and play.expires_at > (website->>'expires_at')::timestamptz)
  ) then
    return jsonb_build_object('plan', 'google_play', 'status', 'active',
      'expires_at', play.expires_at, 'last_validated_at', now());
  end if;
  return website;
end;
$$;
revoke all on function public.validate_or_start_subscription() from public, anon;
grant execute on function public.validate_or_start_subscription() to authenticated;

create table public.account_deletion_requests (
  user_id uuid primary key references auth.users(id) on delete cascade,
  requested_at timestamptz not null default now()
);
alter table public.account_deletion_requests enable row level security;
revoke all on public.account_deletion_requests from public, anon, authenticated;
grant select, delete on public.account_deletion_requests to service_role;
create function public.request_account_deletion()
returns timestamptz language plpgsql security definer set search_path = '' as $$
declare requested timestamptz;
begin
  if auth.uid() is null then
    raise exception 'Authentication required' using errcode = '42501';
  end if;
  insert into public.account_deletion_requests(user_id) values(auth.uid())
  on conflict(user_id) do nothing;
  select requested_at into requested from public.account_deletion_requests where user_id = auth.uid();
  return requested;
end;
$$;
revoke all on function public.request_account_deletion() from public, anon;
grant execute on function public.request_account_deletion() to authenticated;
commit;
