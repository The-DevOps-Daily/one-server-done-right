#!/usr/bin/env bash
# Prove the quota test can fail: run it N times against a copy of server.js with the
# advisory lock removed. Needs the same PG* environment as `npm test`, and a scratch database.
set -euo pipefail
cd "$(dirname "$0")"
N="${1:-5}"
cp server.js /tmp/server.with-lock.js
trap 'cp /tmp/server.with-lock.js server.js' EXIT
sed -i '/pg_advisory_xact_lock/d' server.js
fails=0
for i in $(seq 1 "$N"); do
  psql -q -c 'DROP TABLE IF EXISTS files, notes'
  if node --test test.mjs >/tmp/break-$i.log 2>&1; then echo "run $i: passed"; else echo "run $i: FAILED"; fails=$((fails + 1)); fi
done
echo "without the lock: $fails of $N runs failed"
