#!/usr/bin/env bash
# Put realistic data on the server: 200,000 notes and 200 uploaded files
# (random bytes, 20 KB to 1 MB, so they do not compress). Sizes are seeded.
# usage: 30-seed.sh <name> [notes] [files]
. "$(dirname "$0")/lib.sh"
NAME="${1:?name}"; NOTES="${2:-200000}"; FILES="${3:-200}"; target "$NAME"
ssh_to "$IP" "NOTES=$NOTES FILES=$FILES bash -s" <<'R' | tee "$RESULTS/seed-$NAME.txt"
set -euo pipefail
sudo -u app psql -q -d app -c "
  INSERT INTO notes (title, body, created_at)
  SELECT 'seed note ' || g, repeat(md5(g::text), 6), now() - make_interval(secs => g)
  FROM generate_series(1, $NOTES) g;"
tok=$(sudo awk -F= '/^API_TOKEN=/{print $2}' /etc/app/app.env)
awk -v n="$FILES" 'BEGIN { srand(42); for (i = 1; i <= n; i++) print int(20480 + rand() * (1048576 - 20480)) }' |
while read -r size; do
  head -c "$size" /dev/urandom | curl -fsS -o /dev/null -H @<(printf 'Authorization: Bearer %s\n' "$tok") \
    -H "x-filename: seed-$size.bin" --data-binary @- http://127.0.0.1:3000/api/files
done
sudo -u app psql -tA -d app -c "SELECT 'notes=' || count(*) FROM notes"
sudo -u app psql -tA -d app -c "SELECT 'files=' || count(*) || ' bytes=' || sum(bytes) FROM files"
sudo -u app psql -tA -d app -c "SELECT 'db_size=' || pg_size_pretty(pg_database_size('app'))"
echo "uploads_dir=$(sudo du -sh /var/lib/app/uploads | cut -f1)"
R
