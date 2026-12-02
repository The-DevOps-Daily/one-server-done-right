#!/usr/bin/env bash
# Create a DigitalOcean Uptime check for /healthz, stop the app, and time how long
# until the check reports it down (and up again). Deletes the check at the end.
# usage: 70-uptime.sh <name>
. "$(dirname "$0")/lib.sh"
NAME="${1:?name}"; target "$NAME"
api() { curl -fsS -H @<(printf 'Authorization: Bearer %s\n' "$DIGITALOCEAN_ACCESS_TOKEN") "https://api.digitalocean.com/v2$1"; }
check_id=$(doctl monitoring uptime create "onebox-$NAME" --target "https://$HOST/healthz" --type https \
  --regions us_east,eu_west --format ID --no-header)
trap 'doctl monitoring uptime delete "$check_id" -f >/dev/null 2>&1 || true; ssh_to "$IP" "sudo systemctl start app" >/dev/null 2>&1 || true' EXIT
status() { api "/uptime/checks/$check_id/state" | jq -r '[.state.regions[]?.status] | unique | join(",")'; }
poll_until() { # $1 = wanted status; prints seconds since $2 (ms)
  while [ "$(status)" != "$1" ]; do
    [ $(( $(now_ms) - $2 )) -gt 1800000 ] && { log "no $1 after 30 min"; return 1; }
    sleep 10
  done
  echo "$(( ($(now_ms) - $2) / 1000 ))"
}
t0=$(now_ms); s_first_up=$(poll_until UP "$t0") || exit 1; log "check UP after ${s_first_up}s"
ssh_to "$IP" 'sudo systemctl stop app'
t_stop=$(now_ms); s_detect=$(poll_until DOWN "$t_stop") || exit 1; log "DOWN detected after ${s_detect}s"
ssh_to "$IP" 'sudo systemctl start app'
t_start=$(now_ms); s_recover=$(poll_until UP "$t_start") || exit 1; log "UP again after ${s_recover}s"
state=$(api "/uptime/checks/$check_id/state")
jq -n --argjson s "$(stamp "$IP")" --arg n "$NAME" --argjson a "$s_first_up" --argjson d "$s_detect" --argjson r "$s_recover" --argjson st "$state" \
  '$s + {name:$n, s_until_first_up:$a, s_app_stopped_to_down:$d, s_app_started_to_up:$r, final_state:$st, poll_interval_s:10}' \
  | tee "$RESULTS/uptime-$NAME.json"
