#!/usr/bin/env bash
# Shared settings for the operator scripts. Source it, do not run it.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
[ -f "$ROOT/.env" ] && set -a && . "$ROOT/.env" && set +a

: "${DIGITALOCEAN_ACCESS_TOKEN:?set DIGITALOCEAN_ACCESS_TOKEN (doctl reads it from the environment)}"
: "${SSH_KEY_ID:?set SSH_KEY_ID to the ID or fingerprint of your SSH key in DigitalOcean}"
REGION="${REGION:-fra1}"
IMAGE="${IMAGE:-ubuntu-26-04-x64}"
TAG="${TAG:-do-onebox}"
FIREWALL_NAME="${FIREWALL_NAME:-do-onebox-fw}"
SSH_USER="${SSH_USER:-deploy}"
RESULTS="${RESULTS:-$ROOT/results}"
mkdir -p "$RESULTS"

# Your public IP. SSH is open to this address only. Kept out of every result file.
OPERATOR_IP="${OPERATOR_IP:-$(curl -fsS https://api.ipify.org)}"

SSH_OPTS=(-o StrictHostKeyChecking=accept-new -o UserKnownHostsFile="$ROOT/.known_hosts" -o ConnectTimeout=5 -o BatchMode=yes)

ssh_to() { local ip="$1"; shift; ssh "${SSH_OPTS[@]}" "$SSH_USER@$ip" "$@"; }
ssh_root() { local ip="$1"; shift; ssh "${SSH_OPTS[@]}" "root@$ip" "$@"; }

droplet_ip() { doctl compute droplet get "$1" --format PublicIPv4 --no-header; }
droplet_id() { doctl compute droplet list --tag-name "$TAG" --format ID,Name --no-header | awk -v n="$1" '$2==n{print $1}'; }

# Stamp every result with the code that produced it.
code_rev() { git -C "$ROOT" rev-parse --short HEAD 2>/dev/null || echo "uncommitted"; }
code_dirty() { git -C "$ROOT" status --porcelain -- app deploy scripts 2>/dev/null | grep -q . && echo true || echo false; }

# Replace the operator IP in anything that goes into results/.
redact() { sed "s/${OPERATOR_IP//./\\.}/OPERATOR_IP/g"; }

now_ms() { date +%s%3N; }
log() { printf '[%s] %s\n' "$(date -u +%H:%M:%S)" "$*" >&2; }
