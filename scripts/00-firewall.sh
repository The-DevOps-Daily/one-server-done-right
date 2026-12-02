#!/usr/bin/env bash
# Create the DigitalOcean Cloud Firewall for every droplet tagged $TAG.
# SSH from your IP only. HTTP and HTTPS from anywhere (Let's Encrypt needs port 80).
. "$(dirname "$0")/lib.sh"

doctl compute tag create "$TAG" >/dev/null 2>&1 || true

if doctl compute firewall list --format Name --no-header | grep -qx "$FIREWALL_NAME"; then
  log "firewall $FIREWALL_NAME exists"
  exit 0
fi

doctl compute firewall create \
  --name "$FIREWALL_NAME" \
  --tag-names "$TAG" \
  --inbound-rules "protocol:tcp,ports:22,address:$OPERATOR_IP/32 protocol:tcp,ports:80,address:0.0.0.0/0,address:::/0 protocol:tcp,ports:443,address:0.0.0.0/0,address:::/0 protocol:udp,ports:443,address:0.0.0.0/0,address:::/0 protocol:icmp,address:0.0.0.0/0,address:::/0" \
  --outbound-rules "protocol:tcp,ports:all,address:0.0.0.0/0,address:::/0 protocol:udp,ports:all,address:0.0.0.0/0,address:::/0 protocol:icmp,address:0.0.0.0/0,address:::/0" \
  --format ID,Name,Status --no-header | redact
