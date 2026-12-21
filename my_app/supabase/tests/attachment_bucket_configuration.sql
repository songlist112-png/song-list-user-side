-- Disposable/staging database only; all fixtures and configuration changes roll back.
begin;
insert into storage.buckets(id, name, public, file_size_limit, allowed_mime_types)
values ('attachments', 'attachments', true, null, null)
on conflict(id) do update set public=true, file_size_limit=null, allowed_mime_types=null;
\ir ../migrations/20261118000000_enforce_existing_attachment_bucket_privacy.sql
\ir ../migrations/20261118000000_enforce_existing_attachment_bucket_privacy.sql
do $$ begin
  assert (select not public from storage.buckets where id='attachments');
  assert (select file_size_limit = 52428800 from storage.buckets where id='attachments');
  assert (select allowed_mime_types = array[
    'application/pdf', 'application/msword',
    'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
    'text/plain', 'image/jpeg', 'image/png'
  ] from storage.buckets where id='attachments');
end; $$;
rollback;
