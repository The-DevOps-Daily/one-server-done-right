#!/usr/bin/env bash
# Delete everything the test created: tagged droplets, the firewall, leftover uptime
# checks. With DELETE_BUCKET=1 and admin Spaces keys in the environment, also the bucket.
. "$(dirname "$0")/lib.sh"
for id in $(doctl compute droplet list --tag-name "$TAG" --format ID --no-header); do
  doctl compute droplet delete -f "$id" && log "deleted droplet $id"
done
for id in $(doctl monitoring uptime list --format ID,Name --no-header | awk '$2 ~ /^onebox-/{print $1}'); do
  doctl monitoring uptime delete -f "$id" && log "deleted uptime check $id"
done
fw=$(doctl compute firewall list --format ID,Name --no-header | awk -v n="$FIREWALL_NAME" '$2==n{print $1}')
[ -n "$fw" ] && doctl compute firewall delete -f "$fw" && log "deleted firewall $fw"
if [ "${DELETE_BUCKET:-0}" = 1 ]; then
  : "${BUCKET:?set BUCKET}"
  aws --endpoint-url "https://$REGION.digitaloceanspaces.com" --region us-east-1 s3 rb "s3://$BUCKET" --force --only-show-errors
  log "deleted bucket $BUCKET"
fi
log "left with tag $TAG: $(doctl compute droplet list --tag-name "$TAG" --format Name --no-header | wc -l) droplets"
