-- Keep existing read policies and require admin access for song mutations,
-- including writes from older clients and security-invoker RPCs.
do $$
declare
  relation regclass;
  admin_check constant text := '(select private.is_admin((select auth.uid())))';
begin
  foreach relation in array array[
    'public.songs'::regclass,
    'public.song_artists'::regclass,
    'public.song_labels'::regclass,
    'public.attachments'::regclass,
    'public.user_song_edits'::regclass
  ] loop
    execute format(
      'create policy song_content_admin_insert on %s as restrictive
       for insert to authenticated with check (%s)', relation, admin_check
    );
    execute format(
      'create policy song_content_admin_update on %s as restrictive
       for update to authenticated using (%s) with check (%s)',
      relation, admin_check, admin_check
    );
    execute format(
      'create policy song_content_admin_delete on %s as restrictive
       for delete to authenticated using (%s)', relation, admin_check
    );
  end loop;
end $$;

create policy song_attachment_admin_insert on storage.objects as restrictive
for insert to authenticated with check (
  bucket_id <> 'attachments' or (select private.is_admin((select auth.uid())))
);

create policy song_attachment_admin_update on storage.objects as restrictive
for update to authenticated using (
  bucket_id <> 'attachments' or (select private.is_admin((select auth.uid())))
) with check (
  bucket_id <> 'attachments' or (select private.is_admin((select auth.uid())))
);

create policy song_attachment_admin_delete on storage.objects as restrictive
for delete to authenticated using (
  bucket_id <> 'attachments' or (select private.is_admin((select auth.uid())))
);
