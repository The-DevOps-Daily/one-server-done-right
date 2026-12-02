#!/usr/bin/env bash
# Runs on the droplet. Writes one CSV row per second: memory, swap, OOM kills, CPU,
# and memory per service (cgroup v2). Stop it with kill.
out="${1:?usage: sampler.sh out.csv [interval_s]}"
interval="${2:-1}"
cg=/sys/fs/cgroup/system.slice
mem() { cat "$cg/$1/memory.current" 2>/dev/null || echo 0; }
swp() { cat "$cg/$1/memory.swap.current" 2>/dev/null || echo 0; }
echo "ts_ms,mem_total_kb,mem_available_kb,swap_total_kb,swap_free_kb,pswpin,pswpout,pgmajfault,oom_kill,cpu_busy_jiffies,cpu_total_jiffies,app_b,app_swap_b,pg_b,pg_swap_b,caddy_b,caddy_swap_b,user_b" > "$out"
while :; do
  read -r mt ma st sf < <(awk '/^MemTotal/{a=$2}/^MemAvailable/{b=$2}/^SwapTotal/{c=$2}/^SwapFree/{d=$2}END{print a,b,c,d}' /proc/meminfo)
  read -r pi po mf ok < <(awk '/^pswpin /{a=$2}/^pswpout /{b=$2}/^pgmajfault /{c=$2}/^oom_kill /{d=$2}END{print a,b,c,d}' /proc/vmstat)
  read -r busy total < <(awk '/^cpu /{t=0; for(i=2;i<=NF;i++) t+=$i; print t-$5-$6, t}' /proc/stat)
  echo "$(date +%s%3N),$mt,$ma,$st,$sf,$pi,$po,$mf,$ok,$busy,$total,$(mem app.service),$(swp app.service),$(mem system-postgresql.slice),$(swp system-postgresql.slice),$(mem caddy.service),$(swp caddy.service),$(cat /sys/fs/cgroup/user.slice/memory.current 2>/dev/null || echo 0)" >> "$out"
  sleep "$interval"
done
