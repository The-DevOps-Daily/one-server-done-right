#!/usr/bin/env bash
# Step load test from the load droplet, with a 1-second memory sampler on the server.
# usage: 40-load.sh <name> <label> ["25 50 100 200"] [step duration]
# Set SWAP=off to run it with swap turned off.
. "$(dirname "$0")/lib.sh"
NAME="${1:?name}"; LABEL="${2:?label}"; RATES="${3:-25 50 100 200}"; STEP="${4:-60s}"
target "$NAME"; LOAD_IP=$(load_ip); export LOAD_IP
OUT="$RESULTS/load-$NAME-$LABEL"; mkdir -p "$OUT"

scp -q "${SSH_OPTS[@]}" "$ROOT/scripts/remote/sampler.sh" "$SSH_USER@$IP:/tmp/sampler.sh"
scp -q "${SSH_OPTS[@]}" "$ROOT/scripts/k6/notes.js" "root@$LOAD_IP:/root/notes.js"
ssh_to "$IP" 'sudo awk -F= "/^API_TOKEN=/{print \"API_TOKEN=\" \$2}" /etc/app/app.env' | ssh_load 'umask 077; cat > /root/k6.env'
MAX_FILE_ID=$(ssh_to "$IP" "sudo -u app psql -tA -d app -c 'SELECT coalesce(max(id),0) FROM files'")

# Whatever happens, turn swap back on and stop the sampler.
cleanup() { ssh_to "$IP" 'sudo swapon -a; pkill -f "[s]ampler.sh /tmp/sampler" || true' >/dev/null 2>&1 || true; }
trap cleanup EXIT
if [ "${SWAP:-on}" = off ]; then ssh_to "$IP" 'sudo swapoff -a'; else ssh_to "$IP" 'sudo swapon -a'; fi
ssh_to "$IP" 'sudo sync; echo 1 | sudo tee /proc/sys/vm/drop_caches >/dev/null'
spid=$(ssh_to "$IP" "nohup bash /tmp/sampler.sh /tmp/sampler-$LABEL.csv 1 >/dev/null 2>&1 & echo \$!")
sleep 10

steps=()
for rate in $RATES; do
  log "$NAME $LABEL: $rate req/s for $STEP"
  t_start=$(now_ms)
  run="$LABEL-$rate-$t_start"
  k6_exit=$(ssh_load "rm -f /root/s-$run.json; set -a; . /root/k6.env; set +a; k6 run -q --no-color --summary-export /root/s-$run.json \
    -e BASE_URL=https://$HOST -e RATE=$rate -e DURATION=$STEP -e MAX_FILE_ID=$MAX_FILE_ID /root/notes.js >/dev/null 2>&1; echo \$?")
  t_end=$(now_ms)
  scp -q "${SSH_OPTS[@]}" "root@$LOAD_IP:/root/s-$run.json" "$OUT/k6-$rate.json" || { log "no k6 summary for $rate"; exit 1; }
  steps+=("$(jq -cn --argjson r "$rate" --argjson a "$t_start" --argjson b "$t_end" --argjson e "$k6_exit" '{rate:$r,start_ms:$a,end_ms:$b,k6_exit:$e}')")
  sleep 15
done

ssh_to "$IP" "kill $spid"
trap - EXIT; cleanup
scp -q "${SSH_OPTS[@]}" "$SSH_USER@$IP:/tmp/sampler-$LABEL.csv" "$OUT/sampler.csv"
ssh_to "$IP" 'sudo journalctl -k --since "-30 min" --no-pager | grep -iE "out of memory|oom-kill|killed process" || true' > "$OUT/kernel-oom.txt"
printf '%s\n' "${steps[@]}" | jq -s --argjson s "$(stamp "$IP")" --arg n "$NAME" --arg l "$LABEL" --arg swap "${SWAP:-on}" \
  --arg size "$(doctl compute droplet get "$ID" --format Size --no-header)" \
  '$s + {name:$n, label:$l, swap:$swap, size:$size, steps:.}' > "$OUT/run.json"
log "saved $OUT"
