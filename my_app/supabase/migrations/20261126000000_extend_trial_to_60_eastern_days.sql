begin;

create or replace function public.validate_or_start_website_subscription()
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
    current_user_id uuid := auth.uid();
    subscription_record public.subscriptions%rowtype;
begin
    if current_user_id is null then
        raise exception 'Authentication required' using errcode = '42501';
    end if;

    insert into public.subscriptions (
        user_id,
        plan,
        status,
        started_at,
        expires_at,
        last_validated_at
    )
    values (
        current_user_id,
        'trial',
        'trial',
        now(),
        ((now() at time zone 'America/New_York') + interval '60 days')
            at time zone 'America/New_York',
        now()
    )
    on conflict (user_id) do nothing;

    update public.subscriptions
    set status = case
            when status in ('trial', 'active')
                 and expires_at is not null
                 and expires_at <= now()
            then 'expired'
            else status
        end,
        last_validated_at = now()
    where user_id = current_user_id
    returning * into subscription_record;

    return jsonb_build_object(
        'plan', subscription_record.plan,
        'status', subscription_record.status,
        'expires_at', subscription_record.expires_at,
        'last_validated_at', subscription_record.last_validated_at
    );
end;
$$;

-- Extend active trials without shortening an existing extension.
update public.subscriptions
set expires_at = ((started_at at time zone 'America/New_York') + interval '60 days')
    at time zone 'America/New_York'
where plan = 'trial'
    and status = 'trial'
    and expires_at > now()
    and expires_at < ((started_at at time zone 'America/New_York') + interval '60 days')
        at time zone 'America/New_York';

commit;
