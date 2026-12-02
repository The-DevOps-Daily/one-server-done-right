-- What a backup contains, in one line of JSON. Used at backup time (inside the same
-- snapshot as pg_dump) and after a restore, so the two can be compared.
-- md5 of each whole row (row::text quotes every field), then md5 of the ordered list:
-- unambiguous, covers every column, and holds only 32 bytes per row in memory.
SET TIME ZONE 'UTC';
SELECT json_build_object(
  'notes', (SELECT count(*) FROM notes),
  'notes_md5', (SELECT md5(coalesce(string_agg(md5(n::text), '' ORDER BY n.id), '')) FROM notes n),
  'files', (SELECT count(*) FROM files),
  'files_md5', (SELECT md5(coalesce(string_agg(md5(f::text), '' ORDER BY f.id), '')) FROM files f),
  'file_bytes', (SELECT coalesce(sum(bytes), 0) FROM files));
