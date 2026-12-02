#!/usr/bin/env bash
# Disaster drill: build a brand-new droplet with cloud-init, give it the backup
# settings over SSH, restore the latest backup and check it. Times every stage.
# usage: 65-restore.sh <new-name> [size] <path to backup.env>
. "$(dirname "$0")/lib.sh"
NAME="${1:?name}"; SIZE="${2:-s-1vcpu-1gb}"; ENVF="${3:?backup.env}"
t0=$(now_ms)
"$ROOT/scripts/10-create.sh" "$NAME" "$SIZE" >/dev/null
t_ready=$(now_ms)
target "$NAME"
scp -q "${SSH_OPTS[@]}" "$ENVF" "$SSH_USER@$IP:/tmp/backup.env"
ssh_to "$IP" 'sudo install -m 600 /tmp/backup.env /etc/app/backup.env && rm /tmp/backup.env && sudo systemctl enable --now onebox-backup.timer >/dev/null 2>&1'
t_r0=$(now_ms)
restore_out=$(ssh_to "$IP" 'sudo onebox-restore 2>&1; echo "exit=$?"')
t_r1=$(now_ms)
printf '%s\n' "$restore_out"
https=$(curl -s -o /dev/null -m 5 -w '%{http_code}' "https://$HOST/healthz")
tok=$(ssh_to "$IP" "sudo awk -F= '/^API_TOKEN=/{print \$2}' /etc/app/app.env")
notes=$(curl -s -m 5 -H @<(printf 'Authorization: Bearer %s\n' "$tok") "https://$HOST/api/notes?limit=1" | jq -r '.[0].title // "none"')
jq -n --argjson s "$(stamp)" --arg n "$NAME" --arg size "$SIZE" --arg out "$restore_out" --arg https "$https" --arg note "$notes" \
  --argjson t0 "$t0" --argjson tr "$t_ready" --argjson r0 "$t_r0" --argjson r1 "$t_r1" \
  '$s + {name:$n, size:$size, s_new_server_ready:(($tr-$t0)/1000), s_restore_script:(($r1-$r0)/1000),
         s_total_zero_to_restored:(($r1-$t0)/1000), restore_exit:($out|capture("exit=(?<e>[0-9]+)").e|tonumber),
         https_after_restore:$https, newest_note_via_api:$note, restore_output:$out}' \
  | redact | tee "$RESULTS/restore-$NAME.json"
