#!/usr/bin/env bash
# A second droplet in the same region that generates load with k6.
# It gets the same tag, so the Cloud Firewall lets only you SSH in.
. "$(dirname "$0")/lib.sh"
NAME="${1:-onebox-load}"; SIZE="${2:-s-2vcpu-4gb}"; K6_VERSION="${K6_VERSION:-v2.4.0}"
ud="$(mktemp)"; trap 'rm -f "$ud"' EXIT
cat > "$ud" <<UD
#!/bin/bash
set -e
curl -fsSL https://github.com/grafana/k6/releases/download/$K6_VERSION/k6-$K6_VERSION-linux-amd64.tar.gz \
  | tar -xz -C /usr/local/bin --strip-components=1 k6-$K6_VERSION-linux-amd64/k6
apt-get update -q && apt-get install -y -q jq
touch /root/k6-ready
UD
doctl compute droplet create "$NAME" --region "$REGION" --size "$SIZE" --image "$IMAGE" \
  --ssh-keys "$SSH_KEY_ID" --tag-name "$TAG" --user-data-file "$ud" --wait --format ID,Name,PublicIPv4 --no-header | redact
