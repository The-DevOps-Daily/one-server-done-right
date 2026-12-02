#!/usr/bin/env bash
# Create a droplet with deploy/cloud-init.yaml and time each stage until it serves HTTPS.
# usage: 10-create.sh <name> [size]
. "$(dirname "$0")/lib.sh"
NAME="${1:?name}"; SIZE="${2:-s-1vcpu-1gb}"
ud="$(mktemp)"; trap 'rm -f "$ud"' EXIT
if [ -n "${ONEBOX_TARBALL:-}" ]; then
  url="${ONEBOX_TARBALL//&/\\&}"   # & means "the match" in a sed replacement
  sed "s|^      ONEBOX_TARBALL=.*|      ONEBOX_TARBALL=\"$url\"|" "$ROOT/deploy/cloud-init.yaml" > "$ud"
else
  cp "$ROOT/deploy/cloud-init.yaml" "$ud"
fi

t0=$(now_ms)
id=$(doctl compute droplet create "$NAME" --region "$REGION" --size "$SIZE" --image "$IMAGE" \
  --ssh-keys "$SSH_KEY_ID" --tag-name "$TAG" --enable-monitoring --user-data-file "$ud" \
  --wait --format ID --no-header)
t_active=$(now_ms)
ip=$(droplet_ip "$id")
host="${ip//./-}.sslip.io"
log "$NAME id=$id ip=$ip active after $(( (t_active - t0) / 1000 )) s"

t_first=""
until [ -n "$t_first" ]; do
  code=$(curl -s -o /dev/null -m 3 -w '%{http_code}' "https://$host/healthz" || true)
  [ "$code" = 200 ] && t_first=$(now_ms) || sleep 2
  [ $(( $(now_ms) - t0 )) -gt 1200000 ] && { log "no HTTPS after 20 min"; exit 1; }
done
log "first HTTPS 200 after $(( (t_first - t0) / 1000 )) s"

# cloud-init reboots once if the upgrade installed a kernel. Wait until it is done.
until ssh_to "$ip" 'cloud-init status 2>/dev/null | grep -q "status: done" && [ ! -f /var/run/reboot-required ]' 2>/dev/null \
  && [ "$(curl -s -o /dev/null -m 3 -w '%{http_code}' "https://$host/healthz")" = 200 ]; do
  sleep 2
done
t_ready=$(now_ms)
log "ready (after first-boot reboot) at $(( (t_ready - t0) / 1000 )) s"

boots=$(ssh_to "$ip" "sudo journalctl --list-boots --no-pager -q | grep -c '^ *-\\?[0-9]'")
ssh_to "$ip" 'sudo cat /var/log/onebox-setup.log' > "$RESULTS/setup-log-$NAME.txt" 2>/dev/null || true
jq -n --arg name "$NAME" --arg size "$SIZE" --arg image "$IMAGE" --arg region "$REGION" \
  --arg id "$id" --arg host "$host" --arg rev "$(code_rev)" --arg dirty "$(code_dirty)" \
  --argjson t0 "$t0" --argjson active "$t_active" --argjson first "$t_first" --argjson ready "$t_ready" \
  --argjson boots "$boots" --arg srv "$(ssh_to "$ip" 'cat /etc/onebox-version')" \
  '{name:$name,size:$size,image:$image,region:$region,droplet_id:$id,host:$host,code_rev:$rev,code_dirty:($dirty=="true"),server_rev:$srv,
    started_at:($t0/1000|todate),
    s_to_active:(($active-$t0)/1000), s_to_first_https:(($first-$t0)/1000), s_to_ready:(($ready-$t0)/1000), boots:$boots}' \
  | tee "$RESULTS/provision-$NAME.json"
