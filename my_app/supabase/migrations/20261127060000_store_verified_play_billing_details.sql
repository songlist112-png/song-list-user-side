begin;

alter table public.play_subscriptions
  add column billing_details jsonb
  check (billing_details is null or jsonb_typeof(billing_details) = 'object');

-- Reuse the original token ownership check, row lock and verification ordering.
create function public.record_play_subscription(
  p_user_id uuid, p_token text, p_product text, p_expiry timestamptz,
  p_active boolean, p_verified_at timestamptz, p_billing_details jsonb
) returns void language plpgsql security invoker set search_path = '' as $$
begin
  perform public.record_play_subscription(
    p_user_id, p_token, p_product, p_expiry, p_active, p_verified_at
  );
  update public.play_subscriptions
  set billing_details = p_billing_details
  where purchase_token = p_token and user_id = p_user_id and verified_at = p_verified_at;
end;
$$;

revoke all on function public.record_play_subscription(uuid,text,text,timestamptz,boolean,timestamptz,jsonb) from public, anon, authenticated;
grant execute on function public.record_play_subscription(uuid,text,text,timestamptz,boolean,timestamptz,jsonb) to service_role;

commit;
