#!/usr/bin/env bash
# Steady traffic, and in the middle a job that needs SPIKE_MB of memory for ~40 s.
# usage: 45-spike.sh <name> <label> <spike_mb> [rate] [duration_s]
# Set SWAP=off to run it with swap turned off.
. "$(dirname "$0")/lib.sh"
NAME="${1:?name}"; LABEL="${2:?label}"; SPIKE_MB="${3:?spike MB}"; RATE="${4:-50}"; DUR="${5:-150}"
target "$NAME"; LOAD_IP=$(load_ip); export LOAD_IP
OUT="$RESULTS/spike-$NAME-$LABEL"; rm -rf "$OUT"; mkdir -p "$OUT"
RUN="spike-$LABEL-$(now_ms)"

scp -q "${SSH_OPTS[@]}" "$ROOT/scripts/remote/sampler.sh" "$ROOT/scripts/remote/spike.py" "$SSH_USER@$IP:/tmp/"
scp -q "${SSH_OPTS[@]}" "$ROOT/scripts/k6/notes.js" "root@$LOAD_IP:/root/notes.js"
ssh_to "$IP" 'sudo awk -F= "/^API_TOKEN=/{print \"API_TOKEN=\" \$2}" /etc/app/app.env' | ssh_load 'umask 077; cat > /root/k6.env'
MAX_FILE_ID=$(ssh_to "$IP" "sudo -u app psql -X -tA -d app -c 'SELECT coalesce(max(id),0) FROM files'")

cleanup() { ssh_to "$IP" 'sudo swapon -a; pkill -f "[s]ampler.sh /tmp/sampler" || true' >/dev/null 2>&1 || true; }
trap cleanup EXIT
if [ "${SWAP:-on}" = off ]; then ssh_to "$IP" 'sudo swapoff -a'; else ssh_to "$IP" 'sudo swapon -a'; fi
ssh_to "$IP" 'sudo sync; echo 1 | sudo tee /proc/sys/vm/drop_caches >/dev/null'
counters() { ssh_to "$IP" "awk '/^oom_kill /{print \$2}' /proc/vmstat; for u in app caddy 'postgresql@*'; do systemctl show \$u -p NRestarts --value; done" | paste -sd, -; }
before=$(counters)
spid=$(ssh_to "$IP" "nohup bash /tmp/sampler.sh /tmp/sampler-$RUN.csv 1 >/dev/null 2>&1 & echo \$!")

t_start=$(now_ms)
k6pid=$(ssh_load "set -a; . /root/k6.env; set +a; nohup k6 run -q --no-color --summary-export /root/$RUN.json \
  --out csv=/root/$RUN.csv.gz -e BASE_URL=https://$HOST -e RATE=$RATE -e DURATION=${DUR}s -e MAX_FILE_ID=$MAX_FILE_ID \
  /root/notes.js >/root/$RUN.log 2>&1 & echo \$!")
sleep 30
t_spike=$(now_ms)
log "spike: $SPIKE_MB MB"
spike_out=$(ssh_to "$IP" "python3 /tmp/spike.py $SPIKE_MB; echo exit=\$?" 2>&1 || true)
t_spike_end=$(now_ms)
log "$spike_out"
while ssh_load "kill -0 $k6pid 2>/dev/null"; do sleep 3; done
t_end=$(now_ms)
sleep 2
after=$(counters)

ssh_to "$IP" "kill $spid"
trap - EXIT; cleanup
scp -q "${SSH_OPTS[@]}" "$SSH_USER@$IP:/tmp/sampler-$RUN.csv" "$OUT/sampler.csv"
scp -q "${SSH_OPTS[@]}" "root@$LOAD_IP:/root/$RUN.json" "$OUT/k6-summary.json" || { log "no k6 summary"; exit 1; }
# One row per request: completion time (s), duration (ms), status. Start = completion - duration.
ssh_load "zcat /root/$RUN.csv.gz" | awk -F, 'NR==1{for(i=1;i<=NF;i++)h[$i]=i; next} $h["metric_name"]=="http_req_duration"{print $h["timestamp"] "," $h["metric_value"] "," $h["status"]}' > "$OUT/requests.csv"
ssh_to "$IP" 'sudo journalctl -k --since "-15 min" --no-pager | grep -iE "out of memory|oom-kill|killed process" || true' > "$OUT/kernel-oom.txt"
jq -n --argjson s "$(stamp "$IP")" --arg n "$NAME" --arg l "$LABEL" --arg swap "${SWAP:-on}" --argjson mb "$SPIKE_MB" \
  --argjson rate "$RATE" --argjson a "$t_start" --argjson sp "$t_spike" --argjson spe "$t_spike_end" --argjson b "$t_end" \
  --arg out "$spike_out" --arg c1 "$before" --arg c2 "$after" \
  --arg size "$(doctl compute droplet get "$ID" --format SizeSlug --no-header)" \
  '$s + {name:$n, label:$l, size:$size, swap:$swap, spike_mb:$mb, rate:$rate, start_ms:$a, spike_start_ms:$sp, spike_end_ms:$spe, end_ms:$b,
         spike_output:$out, spike_exit:($out|capture("exit=(?<e>[0-9]+)").e|tonumber),
         counters_before:$c1, counters_after:$c2, counters:"oom_kill,app_restarts,caddy_restarts,postgres_restarts",
         oom_kills_whole_run:(($c2|split(",")[0]|tonumber) - ($c1|split(",")[0]|tonumber))}' | tee "$OUT/run.json"
