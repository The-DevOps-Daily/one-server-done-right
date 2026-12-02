#!/usr/bin/env bash
# Run the nightly backup once by hand and record its size and duration.
# usage: 60-backup.sh <name>
. "$(dirname "$0")/lib.sh"
NAME="${1:?name}"; target "$NAME"
ssh_to "$IP" 'bash -s' <<'R' | jq --argjson s "$(stamp "$IP")" --arg n "$NAME" '$s + {name:$n} + .' | tee "$RESULTS/backup-$NAME.json"
set -euo pipefail
t0=$(date +%s%3N)
sudo systemctl start onebox-backup.service   # same unit the timer runs
t1=$(date +%s%3N)
stats=$(sudo bash -c 'set -a; . /etc/app/backup.env; set +a; RESTIC_CACHE_DIR=/var/cache/restic restic stats --mode raw-data --json')
snaps=$(sudo bash -c 'set -a; . /etc/app/backup.env; set +a; RESTIC_CACHE_DIR=/var/cache/restic restic snapshots --json')
jq -n --argjson ms "$((t1 - t0))" --argjson stats "$stats" --argjson snaps "$snaps" \
  --arg db "$(sudo -u app psql -X -tA -d app -c "SELECT pg_database_size('app')")" \
  --arg up "$(sudo du -sb /var/lib/app/uploads | cut -f1)" \
  --arg result "$(systemctl show onebox-backup.service -p Result --value)" \
  '{s_backup:($ms/1000), unit_result:$result, db_bytes:($db|tonumber), uploads_bytes:($up|tonumber),
    repo_raw_bytes:$stats.total_size, snapshots:($snaps|length),
    latest:($snaps[-1] | {id: .short_id, tags, paths, summary: (.summary // {} | {total_bytes_processed, data_added, total_files_processed})})}'
R
