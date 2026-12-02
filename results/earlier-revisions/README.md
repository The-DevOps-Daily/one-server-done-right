# Runs from earlier revisions

Kept as evidence, not used in summary.md. They ran on code that later changed:

- `87e5f57`: first measured droplets. Found that Caddy's packaged unit does not restart
  after kill -9 (fixed in e1b9cbc). Its 200 req/s step held at p95 58 ms.
- `e1b9cbc`: Caddy restart drop-in added. A code review then found problems in the
  backup/restore scripts and the test scripts (superuser queries, non-atomic snapshots,
  restore that dropped the live database first). Its 200 req/s step fell over (p50 3.5 s).
  The load runs were cut short when the scripts were edited mid-run.

All final numbers come from fresh droplets built at the revision named in summary.md.
