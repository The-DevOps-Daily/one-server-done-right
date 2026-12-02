#!/usr/bin/env bash
# Reboot the server N times. Each time, measure from the reboot command until the
# app answers over HTTPS again (probe every 0.25 s from this machine), then check
# that everything else came back too.
# usage: 50-reboot.sh <name> [times]
. "$(dirname "$0")/lib.sh"
NAME="${1:?name}"; N="${2:-5}"; target "$NAME"
OUT="$RESULTS/reboot-$NAME.json"
runs=()
for i in $(seq 1 "$N"); do
  old_boot=$(ssh_to "$IP" 'cat /proc/sys/kernel/random/boot_id')
  t0=$(now_ms)
  ssh_to "$IP" 'sudo systemctl reboot' >/dev/null 2>&1 || true
  t_down=""; t_up=""
  while [ -z "$t_up" ]; do
    tp=$(now_ms)   # probe start: a failed probe can take up to 2 s to give up
    code=$(curl -s -o /dev/null -m 2 -w '%{http_code}' "https://$HOST/healthz" || true)
    if [ "$code" != 200 ] && [ -z "$t_down" ]; then t_down=$tp; fi
    if [ "$code" = 200 ] && [ -n "$t_down" ]; then t_up=$(now_ms); fi
    [ $(( $(now_ms) - t0 )) -gt 600000 ] && { log "not back after 10 min"; exit 1; }
    sleep 0.25
  done
  until ssh_to "$IP" true 2>/dev/null; do sleep 1; done
  state=$(ssh_to "$IP" 'bash -s' <<'R'
pg=$(ls /etc/postgresql | sort -V | tail -1)
app_ready=$(sudo journalctl -b -u app -o short-monotonic --no-pager -q | grep -m1 '"listening"' | sed -E 's/^\[ *([0-9.]+)\].*/\1/')
jq -n --arg boot "$(cat /proc/sys/kernel/random/boot_id)" \
  --arg analyze "$(systemd-analyze 2>/dev/null | head -1)" \
  --arg app_ready "${app_ready:-}" \
  --arg failed "$(systemctl --failed --no-legend --plain | awk '{print $1}' | paste -sd' ' -)" \
  --arg active "$(for u in app caddy postgresql@$pg-main ssh ufw unattended-upgrades do-agent; do printf '%s=%s ' "$u" "$(systemctl is-active $u)"; done)" \
  --arg timers "$(for t in onebox-backup.timer apt-daily-upgrade.timer; do printf '%s=%s ' "$t" "$(systemctl is-active $t)"; done)" \
  --arg swap "$(swapon --show=NAME --noheadings | paste -sd' ' -)" \
  --arg ufw "$(sudo ufw status | head -1 | awk '{print $2}')" \
  --arg prev_journal "$(sudo journalctl -b -1 -n 1 --no-pager -q >/dev/null 2>&1 && echo yes || echo no)" \
  '{boot_id:$boot, systemd_analyze:$analyze, app_listening_s_after_kernel:(if $app_ready=="" then null else ($app_ready|tonumber) end),
    failed_units:$failed, active:$active, timers:$timers, swap:$swap, ufw:$ufw, previous_boot_journal:$prev_journal}'
R
)
  if [ "$(jq -r .boot_id <<<"$state")" = "$old_boot" ]; then log "boot id did not change"; exit 1; fi
  run=$(jq -c --argjson i "$i" --argjson t0 "$t0" --argjson d "$t_down" --argjson u "$t_up" \
    '{run:$i, s_reboot_to_serving:(($u-$t0)/1000), s_unavailable:(($u-$d)/1000)} + .' <<<"$state")
  log "$run"
  runs+=("$run")
  sleep 20
done
printf '%s\n' "${runs[@]}" | jq -s --argjson s "$(stamp "$IP")" --arg n "$NAME" \
  --arg size "$(doctl compute droplet get "$ID" --format SizeSlug --no-header)" \
  '$s + {name:$n, size:$size, runs:.}' > "$OUT"
log "saved $OUT"
