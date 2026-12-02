#!/usr/bin/env bash
# Disaster drill: build a brand-new droplet with cloud-init, give it the backup
# settings over SSH, restore the latest backup of SOURCE_HOST and check it. Times
# every stage. The backup timer is turned on only after the restore passed.
# usage: 65-restore.sh <new-name> <size> <path to backup.env> <source hostname>
. "$(dirname "$0")/lib.sh"
NAME="${1:?name}"; SIZE="${2:-s-1vcpu-1gb}"; ENVF="${3:?backup.env}"; SOURCE_HOST="${4:?source hostname}"
t0=$(now_ms)
"$ROOT/scripts/10-create.sh" "$NAME" "$SIZE" >/dev/null
t_ready=$(now_ms)
target "$NAME"
# Stream the settings straight into a root-only file: never a world-readable copy in /tmp.
ssh_to "$IP" 'sudo sh -c "umask 077; rm -f /etc/app/backup.env; cat > /etc/app/backup.env"' < "$ENVF"
t_r0=$(now_ms)
set +e
restore_out=$(ssh_to "$IP" "sudo RESTORE_HOST=$SOURCE_HOST onebox-restore 2>&1")
restore_exit=$?
set -e
printf '%s\n' "$restore_out"
https=$(curl -s -o /dev/null -m 5 -w '%{http_code}' "https://$HOST/healthz")
tok=$(ssh_to "$IP" "sudo awk -F= '/^API_TOKEN=/{print \$2}' /etc/app/app.env")
api=$(curl -s -m 10 -H @<(printf 'Authorization: Bearer %s\n' "$tok") "https://$HOST/api/notes?limit=1" | jq -r '.[0].id // "none"')
t_r1=$(now_ms)   # the clock stops after the external checks
if [ "$restore_exit" -eq 0 ] && [ "$https" = 200 ] && [ "$api" != none ]; then
  ssh_to "$IP" 'sudo systemctl enable --now onebox-backup.timer >/dev/null 2>&1'
fi
jq -n --argjson s "$(stamp "$IP")" --arg n "$NAME" --arg size "$SIZE" --arg out "$restore_out" --arg https "$https" --arg api "$api" \
  --argjson t0 "$t0" --argjson tr "$t_ready" --argjson r0 "$t_r0" --argjson r1 "$t_r1" --argjson ex "$restore_exit" \
  '$s + {name:$n, size:$size, s_new_server_ready:(($tr-$t0)/1000), s_restore_and_checks:(($r1-$r0)/1000),
         s_total_zero_to_restored:(($r1-$t0)/1000), restore_exit:$ex, https_after_restore:$https,
         newest_note_id_via_api:$api, restore_output:$out,
         passed:($ex==0 and $https=="200" and $api!="none")}' \
  | redact | tee "$RESULTS/restore-$NAME.json"
[ "$restore_exit" -eq 0 ] && [ "$https" = 200 ] && [ "$api" != none ]
