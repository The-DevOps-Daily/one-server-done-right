#!/usr/bin/env bash
# One-server setup for Ubuntu 26.04 on a small DigitalOcean droplet.
# Run as root from a checkout of this repo:  sudo ./deploy/setup.sh
# Safe to run again: every step checks what is already there.
#
# Settings (environment variables, all optional except where noted):
#   DOMAIN          hostname for HTTPS. Default: <public-ip>.sslip.io
#   ACME_EMAIL      email for Let's Encrypt expiry notices
#   DEPLOY_USER     login user with sudo. Default: deploy
#   SWAP_SIZE       swap file size, e.g. 1G. Default: 2x RAM, at most 2G. 0 = no swap
#   NODE_MAJOR      Node.js major version from NodeSource. Default: 26
#   UPGRADE_TIME    when unattended-upgrades runs (UTC). Default: 04:00
#   REBOOT_TIME     when it reboots, if an update needs it (UTC). Default: 04:30
#   BACKUP_ENV_FILE file with RESTIC_REPOSITORY, RESTIC_PASSWORD,
#                   AWS_ACCESS_KEY_ID, AWS_SECRET_ACCESS_KEY (and optional HC_PING_URL).
#                   Without it, backups are installed but the timer stays off.
set -euo pipefail

[ "$(id -u)" -eq 0 ] || { echo "run as root (sudo)"; exit 1; }
HERE="$(cd "$(dirname "$0")" && pwd)"
REPO="$(cd "$HERE/.." && pwd)"
FILES="$HERE/files"

DEPLOY_USER="${DEPLOY_USER:-deploy}"
NODE_MAJOR="${NODE_MAJOR:-26}"
UPGRADE_TIME="${UPGRADE_TIME:-04:00}"
REBOOT_TIME="${REBOOT_TIME:-04:30}"
export DEBIAN_FRONTEND=noninteractive
step() { printf '\n==> %s\n' "$*"; }

PUBLIC_IP="$(curl -fsS -m 3 http://169.254.169.254/metadata/v1/interfaces/public/0/ipv4/address 2>/dev/null || hostname -I | awk '{print $1}')"
DOMAIN="${DOMAIN:-${PUBLIC_IP//./-}.sslip.io}"
RAM_MB="$(awk '/MemTotal/ {print int($2/1024)}' /proc/meminfo)"
VERSION="$(cat "$HERE/VERSION" 2>/dev/null || true)"
case "$VERSION" in *Format*|"") VERSION="$(git -C "$REPO" rev-parse --short HEAD 2>/dev/null || echo unknown)";; esac
echo "$VERSION" > /etc/onebox-version
echo "onebox version $VERSION"

step "Clock: UTC, so the update and reboot times below mean UTC"
timedatectl set-timezone Etc/UTC

step "Packages: update everything once, then install what we need"
apt-get update -q
apt-get -y -q -o Dpkg::Options::=--force-confold full-upgrade
apt-get install -y -q ca-certificates curl gnupg openssl ufw unattended-upgrades \
  postgresql restic rsync jq

step "Swap"
if [ "${SWAP_SIZE:-auto}" = "auto" ]; then
  # DigitalOcean's swap tutorial suggests about 2x RAM up to 2 GB of RAM.
  SWAP_MB=$(( RAM_MB * 2 > 2048 ? 2048 : RAM_MB * 2 ))
elif [ "$SWAP_SIZE" = "0" ]; then
  SWAP_MB=0
else
  SWAP_MB=$(numfmt --from=iec "$SWAP_SIZE" | awk '{print int($1/1048576)}')
fi
if [ "$SWAP_MB" -eq 0 ]; then
  if swapon --show=NAME --noheadings | grep -qx /swapfile; then swapoff /swapfile; fi
  rm -f /swapfile; sed -i '\|^/swapfile |d' /etc/fstab
elif ! swapon --show=NAME --noheadings | grep -qx /swapfile; then
  # Keep at least 3 GB of disk free after the swap file (upgrades, database, restores).
  FREE_MB=$(df -m --output=avail / | tail -1)
  if [ $(( FREE_MB - SWAP_MB )) -lt 3072 ]; then
    SWAP_MB=$(( FREE_MB - 3072 > 0 ? FREE_MB - 3072 : 0 ))
    echo "Not much disk: swap reduced to ${SWAP_MB} MB"
  fi
  if [ "$SWAP_MB" -gt 0 ]; then
    fallocate -l "${SWAP_MB}M" /swapfile
    chmod 600 /swapfile
    mkswap /swapfile >/dev/null
    swapon /swapfile
    grep -q '^/swapfile ' /etc/fstab || echo '/swapfile none swap sw 0 0' >> /etc/fstab
  fi
else
  echo "/swapfile already active ($(swapon --show=SIZE --noheadings | head -1)); to resize: SWAP_SIZE=0 then the new size"
fi
install -m 644 "$FILES/sysctl-onebox.conf" /etc/sysctl.d/60-onebox.conf
sysctl -q --system

step "Deploy user with your SSH keys"
if ! id "$DEPLOY_USER" >/dev/null 2>&1; then
  adduser --disabled-password --gecos "" "$DEPLOY_USER"
  usermod -aG sudo "$DEPLOY_USER"
fi
echo "$DEPLOY_USER ALL=(ALL) NOPASSWD:ALL" > "/etc/sudoers.d/90-$DEPLOY_USER"
chmod 440 "/etc/sudoers.d/90-$DEPLOY_USER"
install -d -m 700 -o "$DEPLOY_USER" -g "$DEPLOY_USER" "/home/$DEPLOY_USER/.ssh"
# Copy root's keys once. On later runs the deploy user's keys are yours to manage.
if [ ! -e "/home/$DEPLOY_USER/.ssh/authorized_keys" ] && [ -s /root/.ssh/authorized_keys ]; then
  install -m 600 -o "$DEPLOY_USER" -g "$DEPLOY_USER" /root/.ssh/authorized_keys "/home/$DEPLOY_USER/.ssh/authorized_keys"
fi
[ -s "/home/$DEPLOY_USER/.ssh/authorized_keys" ] || { echo "no SSH key for $DEPLOY_USER, stopping before SSH lockdown"; exit 1; }

step "SSH: keys only, no root login"
sed "s/__DEPLOY_USER__/$DEPLOY_USER/" "$FILES/sshd-onebox.conf" > /etc/ssh/sshd_config.d/10-onebox.conf
chmod 644 /etc/ssh/sshd_config.d/10-onebox.conf
sshd -t
systemctl reload ssh 2>/dev/null || systemctl restart ssh

step "Firewall on the box (the DigitalOcean Cloud Firewall sits in front of it)"
ufw default deny incoming >/dev/null
ufw default allow outgoing >/dev/null
ufw allow OpenSSH >/dev/null
ufw allow 80/tcp >/dev/null
ufw allow 443 >/dev/null
ufw --force enable >/dev/null
ufw status verbose | sed -n '1,4p'

step "Third-party apt repos: NodeSource (Node.js $NODE_MAJOR) and Caddy"
install -d -m 755 /etc/apt/keyrings
if [ ! -s /etc/apt/keyrings/nodesource.gpg ]; then
  curl -fsSL https://deb.nodesource.com/gpgkey/nodesource-repo.gpg.key | gpg --dearmor -o /etc/apt/keyrings/nodesource.gpg
fi
echo "deb [signed-by=/etc/apt/keyrings/nodesource.gpg] https://deb.nodesource.com/node_${NODE_MAJOR}.x nodistro main" \
  > /etc/apt/sources.list.d/nodesource.list
cat > /etc/apt/preferences.d/nodesource <<'EOF'
Package: nodejs
Pin: origin deb.nodesource.com
Pin-Priority: 600
EOF
if [ ! -s /etc/apt/keyrings/caddy.gpg ]; then
  curl -fsSL https://dl.cloudsmith.io/public/caddy/stable/gpg.key | gpg --dearmor -o /etc/apt/keyrings/caddy.gpg
fi
echo "deb [signed-by=/etc/apt/keyrings/caddy.gpg] https://dl.cloudsmith.io/public/caddy/stable/deb/debian any-version main" \
  > /etc/apt/sources.list.d/caddy.list
apt-get update -q
apt-get install -y -q nodejs caddy

step "Automatic security updates at $UPGRADE_TIME UTC, reboot at $REBOOT_TIME UTC if needed"
sed "s/__REBOOT_TIME__/$REBOOT_TIME/" "$FILES/52unattended-onebox" > /etc/apt/apt.conf.d/52unattended-onebox
install -d /etc/systemd/system/apt-daily-upgrade.timer.d
sed "s/__UPGRADE_TIME__/$UPGRADE_TIME/" "$FILES/apt-daily-upgrade-timer.conf" > /etc/systemd/system/apt-daily-upgrade.timer.d/10-onebox.conf

step "Journal: persistent, capped at 300 MB and 30 days"
install -d /etc/systemd/journald.conf.d
install -m 644 "$FILES/journald-onebox.conf" /etc/systemd/journald.conf.d/10-onebox.conf
systemctl restart systemd-journald

step "Postgres: local socket only, sized for a small box, restarts if it dies"
PG_VER="$(ls /etc/postgresql | sort -V | tail -1)"
SHARED_BUFFERS_MB=$(( RAM_MB / 8 ))
cat > "/etc/postgresql/$PG_VER/main/conf.d/60-onebox.conf" <<EOF
listen_addresses = ''
max_connections = 30
shared_buffers = ${SHARED_BUFFERS_MB}MB
work_mem = 4MB
maintenance_work_mem = 32MB
effective_cache_size = $(( RAM_MB / 2 ))MB
EOF
install -d /etc/systemd/system/postgresql@.service.d
install -m 644 "$FILES/postgresql-restart.conf" /etc/systemd/system/postgresql@.service.d/10-onebox.conf
systemctl daemon-reload
systemctl restart "postgresql@$PG_VER-main"
id app >/dev/null 2>&1 || useradd --system --home-dir /var/lib/app --shell /usr/sbin/nologin app
runuser -u postgres -- psql -q -tAc "SELECT 1 FROM pg_roles WHERE rolname='app'" | grep -q 1 \
  || runuser -u postgres -- createuser app
runuser -u postgres -- psql -q -tAc "SELECT 1 FROM pg_database WHERE datname='app'" | grep -q 1 \
  || runuser -u postgres -- createdb -O app app

step "App: code in /opt/app (owned by root), data in /var/lib/app (owned by app)"
install -d -m 755 /opt/app /etc/app
rsync -a --delete --exclude node_modules "$REPO/app/" /opt/app/
(cd /opt/app && npm ci --omit=dev --no-audit --no-fund --loglevel=error)
chown -R root:root /opt/app
[ -f /etc/app/app.env ] || install -m 640 -g app "$FILES/app.env" /etc/app/app.env
if ! grep -q '^API_TOKEN=.\{32,\}' /etc/app/app.env; then
  echo "API_TOKEN=$(openssl rand -hex 32)" >> /etc/app/app.env
  echo "Generated an API token in /etc/app/app.env (clients send it as a Bearer token)"
fi
chown root:app /etc/app/app.env
chmod 640 /etc/app/app.env
APP_MEM_MAX=$(( RAM_MB * 35 / 100 ))
sed "s/__MEMORY_MAX__/${APP_MEM_MAX}M/; s/__MEMORY_HIGH__/$(( APP_MEM_MAX * 85 / 100 ))M/" \
  "$FILES/app.service" > /etc/systemd/system/app.service
systemctl daemon-reload
systemctl enable app.service >/dev/null 2>&1
systemctl restart app.service

step "Caddy: HTTPS for $DOMAIN"
{
  if [ -n "${ACME_EMAIL:-}" ]; then printf '{\n\temail %s\n}\n\n' "$ACME_EMAIL"; fi
  sed "s/__DOMAIN__/$DOMAIN/" "$FILES/Caddyfile"
} > /etc/caddy/Caddyfile
caddy validate --config /etc/caddy/Caddyfile --adapter caddyfile 2>&1 | tail -1
install -d /etc/systemd/system/caddy.service.d
install -m 644 "$FILES/caddy-restart.conf" /etc/systemd/system/caddy.service.d/10-onebox.conf
systemctl daemon-reload
systemctl enable caddy >/dev/null 2>&1
systemctl reload-or-restart caddy

step "Backups: restic to S3-compatible storage, nightly"
install -m 755 "$FILES/onebox-backup" /usr/local/bin/onebox-backup
install -m 755 "$FILES/onebox-restore" /usr/local/bin/onebox-restore
install -d /usr/local/lib/onebox
install -m 644 "$FILES/manifest.sql" /usr/local/lib/onebox/manifest.sql
install -m 644 "$FILES/onebox-backup.service" /etc/systemd/system/onebox-backup.service
install -m 644 "$FILES/onebox-backup.timer" /etc/systemd/system/onebox-backup.timer
if [ -n "${BACKUP_ENV_FILE:-}" ] && [ -s "$BACKUP_ENV_FILE" ]; then
  install -m 600 "$BACKUP_ENV_FILE" /etc/app/backup.env
fi
systemctl daemon-reload
if [ -s /etc/app/backup.env ]; then
  systemctl enable --now onebox-backup.timer >/dev/null 2>&1
else
  echo "No backup settings. Put them in /etc/app/backup.env and run: systemctl enable --now onebox-backup.timer"
fi

step "Wait for the app to answer through Caddy"
for i in $(seq 1 60); do
  if curl -fsS -m 3 --resolve "$DOMAIN:443:127.0.0.1" "https://$DOMAIN/healthz" >/dev/null 2>&1; then
    echo "OK: https://$DOMAIN/healthz"
    break
  fi
  [ "$i" -eq 60 ] && { echo "app did not answer over HTTPS in 120 s"; journalctl -u caddy -u app -n 30 --no-pager; exit 1; }
  sleep 2
done

[ -f /var/run/reboot-required ] && echo "NOTE: a reboot is required to load the updated kernel"
echo "Done. Log in as: ssh $DEPLOY_USER@$PUBLIC_IP"
