#!/usr/bin/env bash
# Memory at idle: the whole box and each service (cgroup v2 memory.current includes page cache).
# usage: 25-idle.sh <name>
. "$(dirname "$0")/lib.sh"
NAME="${1:?name}"; target "$NAME"
ssh_to "$IP" 'bash -s' <<'R' | jq --argjson s "$(stamp "$IP")" --arg n "$NAME" '$s + {name:$n} + .' | tee "$RESULTS/idle-$NAME.json"
cg=/sys/fs/cgroup/system.slice
mb() { echo $(( $(cat "$cg/$1/memory.current" 2>/dev/null || echo 0) / 1048576 )); }
anon() { awk '/^anon /{print int($2/1048576)}' "$cg/$1/memory.stat" 2>/dev/null || echo 0; }
read -r total used avail < <(free -m | awk '/^Mem:/{print $2, $3, $7}')
read -r stotal sused < <(free -m | awk '/^Swap:/{print $2, $3}')
jq -n --argjson t "$total" --argjson u "$used" --argjson a "$avail" --argjson st "$stotal" --argjson su "$sused" \
  --argjson app "$(mb app.service)" --argjson app_anon "$(anon app.service)" \
  --argjson pg "$(mb system-postgresql.slice)" --argjson pg_anon "$(anon system-postgresql.slice)" \
  --argjson caddy "$(mb caddy.service)" --argjson caddy_anon "$(anon caddy.service)" \
  --argjson agent "$(( $(mb do-agent.service) + $(mb droplet-agent.service) ))" \
  --arg kernel "$(uname -r)" --arg node "$(node --version)" --arg pg_ver "$(psql --version | awk '{print $3}')" \
  --arg caddy_ver "$(caddy version | awk '{print $1}')" --arg restic "$(restic version | awk '{print $2}')" \
  '{mem_total_mb:$t, mem_used_mb:$u, mem_available_mb:$a, swap_total_mb:$st, swap_used_mb:$su,
    service_mb:{app:$app, postgres:$pg, caddy:$caddy, do_agents:$agent},
    service_anon_mb:{app:$app_anon, postgres:$pg_anon, caddy:$caddy_anon},
    versions:{kernel:$kernel, node:$node, postgres:$pg_ver, caddy:$caddy_ver, restic:$restic}}'
R
