begin;
insert into storage.buckets(id, name, public) values ('attachments', 'attachments', true);
insert into storage.buckets(id, name, public) values ('attachments', 'attachments', false) on conflict(id) do nothing;
do $$ begin assert (select not public from storage.buckets where id='attachments'), 'Legacy migration leaves existing bucket public'; end; $$;
rollback;
