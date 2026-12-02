#!/usr/bin/env bash
# kill -9 the app, Postgres and Caddy, and time how long until /healthz answers again.
# Also shows what happens to Postgres without the Restart= drop-in from setup.sh.
# usage: 55-kill.sh <name> [times]
. "$(dirname "$0")/lib.sh"
NAME="${1:?name}"; N="${2:-5}"; target "$NAME"
stamp "$IP" | jq -c . > "$RESULTS/kill-$NAME.jsonl"
ssh_to "$IP" "N=$N bash -s" <<'R' | tee -a "$RESULTS/kill-$NAME.jsonl"
set -euo pipefail
pg="postgresql@$(ls /etc/postgresql | sort -V | tail -1)-main"
# If this script stops half way, put the restart drop-ins back and start everything.
restore_state() {
  [ -f /root/pg-restart.conf.off ] && sudo mv /root/pg-restart.conf.off /etc/systemd/system/postgresql@.service.d/10-onebox.conf
  [ -f /root/caddy-restart.conf.off ] && sudo mv /root/caddy-restart.conf.off /etc/systemd/system/caddy.service.d/10-onebox.conf
  sudo systemctl daemon-reload
  sudo systemctl start "$pg" caddy app
}
trap restore_state EXIT
ms() { date +%s%3N; }
wait_healthy() { # prints ms until healthy, or "timeout" after $1 ms
  local t0=$2
  while :; do
    curl -fs -m 1 -o /dev/null http://127.0.0.1:3000/healthz && { echo $(( $(ms) - t0 )); return; }
    [ $(( $(ms) - t0 )) -gt "$1" ] && { echo timeout; return; }
    sleep 0.05
  done
}
for unit in app caddy "$pg"; do
  for i in $(seq 1 "$N"); do
    pid=$(systemctl show -p MainPID --value "$unit")
    if [ "$pid" = 0 ]; then
      printf '{"unit":"%s","run":%d,"ms_to_healthy":"not running before the kill","restarts":%s}\n' "$unit" "$i" "$(systemctl show -p NRestarts --value "$unit")"
      sudo systemctl start "$unit"; sleep 3; continue
    fi
    t0=$(ms); sudo kill -9 "$pid"
    if [ "$unit" = caddy ]; then
      # Caddy is not on the localhost:3000 path; time HTTPS through it instead.
      host=$(sudo awk 'NF && $1 !~ /^[{}#]/ && $2=="{" {print $1; exit}' /etc/caddy/Caddyfile)
      took=timeout
      while [ $(( $(ms) - t0 )) -lt 60000 ]; do
        if curl -fs -m 1 -o /dev/null --resolve "$host:443:127.0.0.1" "https://$host/healthz"; then took=$(( $(ms) - t0 )); break; fi
        sleep 0.05
      done
    else
      # Count it as back only when systemd runs a new main process and /healthz answers.
      while :; do
        np=$(systemctl show -p MainPID --value "$unit")
        if [ "$(systemctl is-active "$unit" || true)" = active ] && [ "$np" != 0 ] && [ "$np" != "$pid" ]; then break; fi
        [ $(( $(ms) - t0 )) -gt 60000 ] && break
        sleep 0.05
      done
      took=$(wait_healthy 60000 "$t0")
    fi
    new=$(systemctl show -p MainPID --value "$unit")
    printf '{"unit":"%s","run":%d,"ms_to_healthy":"%s","old_pid":%s,"new_pid":%s,"restarts":%s}\n' \
      "$unit" "$i" "$took" "$pid" "$new" "$(systemctl show -p NRestarts --value "$unit")"
    sleep 3
  done
done
# Without the drop-ins, the packaged Postgres and Caddy units stay dead.
for unit in caddy; do
  sudo mv /etc/systemd/system/caddy.service.d/10-onebox.conf /root/caddy-restart.conf.off
  sudo systemctl daemon-reload
  pid=$(systemctl show -p MainPID --value caddy); sudo kill -9 "$pid"; sleep 30
  printf '{"unit":"caddy","variant":"packaged unit, no Restart= drop-in","ms_to_healthy":"n/a","state_after_30s":"%s","restarts":%s}\n' \
    "$(systemctl is-active caddy || true)" "$(systemctl show -p NRestarts --value caddy)"
  sudo mv /root/caddy-restart.conf.off /etc/systemd/system/caddy.service.d/10-onebox.conf
  sudo systemctl daemon-reload
  sudo systemctl start caddy
done
sudo mv /etc/systemd/system/postgresql@.service.d/10-onebox.conf /root/pg-restart.conf.off
sudo systemctl daemon-reload
pid=$(systemctl show -p MainPID --value "$pg"); t0=$(ms); sudo kill -9 "$pid"
took=$(wait_healthy 60000 "$t0")
printf '{"unit":"%s","variant":"packaged unit, no Restart= drop-in","ms_to_healthy":"%s","state_after_60s":"%s","app_healthz":"%s"}\n' \
  "$pg" "$took" "$(systemctl is-active "$pg" || true)" "$(curl -s -o /dev/null -w '%{http_code}' http://127.0.0.1:3000/healthz)"
sudo mv /root/pg-restart.conf.off /etc/systemd/system/postgresql@.service.d/10-onebox.conf
sudo systemctl daemon-reload
sudo systemctl start "$pg"
trap - EXIT
R
