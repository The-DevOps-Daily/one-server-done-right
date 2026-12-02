#!/usr/bin/env bash
# Steady traffic, and in the middle a job that needs SPIKE_MB of memory for ~40 s.
# usage: 45-spike.sh <name> <label> <spike_mb> [rate] [duration_s]
# Set SWAP=off to run it with swap turned off.
. "$(dirname "$0")/lib.sh"
NAME="${1:?name}"; LABEL="${2:?label}"; SPIKE_MB="${3:?spike MB}"; RATE="${4:-50}"; DUR="${5:-150}"
target "$NAME"; LOAD_IP=$(load_ip); export LOAD_IP
OUT="$RESULTS/spike-$NAME-$LABEL"; mkdir -p "$OUT"

scp -q "${SSH_OPTS[@]}" "$ROOT/scripts/remote/sampler.sh" "$ROOT/scripts/remote/spike.py" "$SSH_USER@$IP:/tmp/"
scp -q "${SSH_OPTS[@]}" "$ROOT/scripts/k6/notes.js" "root@$LOAD_IP:/root/notes.js"
ssh_to "$IP" 'sudo awk -F= "/^API_TOKEN=/{print \"API_TOKEN=\" \$2}" /etc/app/app.env' | ssh_load 'umask 077; cat > /root/k6.env'
MAX_FILE_ID=$(ssh_to "$IP" "sudo -u app psql -tA -d app -c 'SELECT coalesce(max(id),0) FROM files'")

if [ "${SWAP:-on}" = off ]; then ssh_to "$IP" 'sudo swapoff -a'; else ssh_to "$IP" 'sudo swapon -a'; fi
ssh_to "$IP" 'sudo sync; echo 1 | sudo tee /proc/sys/vm/drop_caches >/dev/null'
oom_before=$(ssh_to "$IP" "awk '/^oom_kill /{print \$2}' /proc/vmstat")
restarts_before=$(ssh_to "$IP" "systemctl show app -p NRestarts --value; systemctl show 'postgresql@*' -p NRestarts --value" | paste -sd, -)
spid=$(ssh_to "$IP" "nohup bash /tmp/sampler.sh /tmp/sampler-spike-$LABEL.csv 1 >/dev/null 2>&1 & echo \$!")

t_start=$(now_ms)
ssh_load "set -a; . /root/k6.env; set +a; rm -f /root/spike.csv.gz; nohup k6 run -q --no-color --summary-export /root/spike-summary.json \
  --out csv=/root/spike.csv.gz -e BASE_URL=https://$HOST -e RATE=$RATE -e DURATION=${DUR}s -e MAX_FILE_ID=$MAX_FILE_ID \
  /root/notes.js >/root/k6-spike.log 2>&1 & echo started"
sleep 30
t_spike=$(now_ms)
log "spike: $SPIKE_MB MB"
spike_out=$(ssh_to "$IP" "python3 /tmp/spike.py $SPIKE_MB; echo exit=\$?" 2>&1 || true)
t_spike_end=$(now_ms)
log "$spike_out"
until ! ssh_load 'pgrep -x k6 >/dev/null'; do sleep 3; done
t_end=$(now_ms)

ssh_to "$IP" "kill $spid"
oom_after=$(ssh_to "$IP" "awk '/^oom_kill /{print \$2}' /proc/vmstat")
restarts_after=$(ssh_to "$IP" "systemctl show app -p NRestarts --value; systemctl show 'postgresql@*' -p NRestarts --value" | paste -sd, -)
scp -q "${SSH_OPTS[@]}" "$SSH_USER@$IP:/tmp/sampler-spike-$LABEL.csv" "$OUT/sampler.csv"
scp -q "${SSH_OPTS[@]}" "root@$LOAD_IP:/root/spike-summary.json" "$OUT/k6-summary.json"
ssh_load 'zcat /root/spike.csv.gz | awk -F, "NR==1{for(i=1;i<=NF;i++)h[\$i]=i; next} \$h[\"metric_name\"]==\"http_req_duration\"{print \$h[\"timestamp\"] \",\" \$h[\"metric_value\"] \",\" \$h[\"status\"]}"' > "$OUT/requests.csv"
ssh_to "$IP" 'sudo journalctl -k --since "-15 min" --no-pager | grep -iE "out of memory|oom-kill|killed process" || true' > "$OUT/kernel-oom.txt"
ssh_to "$IP" 'sudo swapon -a'
jq -n --argjson s "$(stamp)" --arg n "$NAME" --arg l "$LABEL" --arg swap "${SWAP:-on}" --argjson mb "$SPIKE_MB" \
  --argjson rate "$RATE" --argjson a "$t_start" --argjson sp "$t_spike" --argjson spe "$t_spike_end" --argjson b "$t_end" \
  --arg out "$spike_out" --argjson o1 "$oom_before" --argjson o2 "$oom_after" --arg r1 "$restarts_before" --arg r2 "$restarts_after" \
  --arg size "$(doctl compute droplet get "$ID" --format Size --no-header)" \
  '$s + {name:$n, label:$l, size:$size, swap:$swap, spike_mb:$mb, rate:$rate, start_ms:$a, spike_start_ms:$sp, spike_end_ms:$spe, end_ms:$b,
         spike_output:$out, spike_exit:($out|capture("exit=(?<e>[0-9]+)").e|tonumber), oom_kills:($o2-$o1),
         restarts_before:$r1, restarts_after:$r2}' | tee "$OUT/run.json"
