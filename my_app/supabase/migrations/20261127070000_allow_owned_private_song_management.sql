-- Allow regular users to manage unpublished songs in their own sets.
-- Restrictive policies still apply alongside all existing permissive policies.
do $$
declare
  relation text;
  operation text;
  policy_name text;
  elevated text := '(select private.is_admin((select auth.uid())))';
  song_owner constant text := $owner$
    created_by = (select auth.uid())
    and not is_published
    and exists (
      select 1 from public.columns c
      join public.boards b on b.id = c.board_id
      where c.id = songs.column_id
        and c.created_by = (select auth.uid())
        and b.created_by = (select auth.uid())
    )
  $owner$;
  predicate text;
begin
  if to_regprocedure('private.is_song_editor(uuid)') is not null then
    elevated := elevated || ' or (select private.is_song_editor((select auth.uid())))';
  end if;

  foreach relation in array array['songs', 'song_artists', 'song_labels', 'attachments'] loop
    if relation = 'songs' then
      predicate := song_owner;
    else
      predicate := format(
        'exists (select 1 from public.songs s where s.id = %I.song_id
           and s.created_by = (select auth.uid()) and not s.is_published)',
        relation
      );
      if relation = 'attachments' then
        predicate := 'created_by = (select auth.uid()) and ' || predicate;
      end if;
    end if;
    predicate := format('(%s or (%s))', elevated, predicate);

    foreach operation in array array['insert', 'update', 'delete'] loop
      policy_name := 'song_content_admin_' || operation;
      execute format('drop policy if exists %I on public.%I', policy_name, relation);
      execute format(
        'create policy %I on public.%I as restrictive for %s to authenticated%s%s',
        policy_name, relation, operation,
        case when operation in ('update', 'delete') then ' using (' || predicate || ')' else '' end,
        case when operation in ('insert', 'update') then ' with check (' || predicate || ')' else '' end
      );
    end loop;
  end loop;

  -- The older mobile owner policy rejects the soft-delete state.
  execute format(
    'create policy songs_update_own_private on public.songs for update to authenticated using (%s) with check (%s)',
    song_owner, song_owner
  );
end $$;

-- Uploads use {user_id}/{song_id}/{file_name}. Check the song as well as the
-- folder owner so a regular user cannot attach files under another song ID.
do $$
declare
  operation text;
  policy_name text;
  predicate constant text := $storage$
    bucket_id <> 'attachments'
    or (select private.is_admin((select auth.uid())))
    or (
      (storage.foldername(name))[1] = (select auth.uid())::text
      and exists (
        select 1 from public.songs s
        where s.created_by = (select auth.uid()) and not s.is_published
          and s.id::text = (storage.foldername(objects.name))[2]
      )
    )
  $storage$;
begin
  foreach operation in array array['insert', 'update', 'delete'] loop
    policy_name := 'song_attachment_admin_' || operation;
    execute format('drop policy if exists %I on storage.objects', policy_name);
    execute format(
      'create policy %I on storage.objects as restrictive for %s to authenticated%s%s',
      policy_name, operation,
      case when operation in ('update', 'delete') then ' using (' || predicate || ')' else '' end,
      case when operation in ('insert', 'update') then ' with check (' || predicate || ')' else '' end
    );
  end loop;
end $$;
