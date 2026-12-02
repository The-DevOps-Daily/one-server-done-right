#!/usr/bin/env bash
# Check the hardening from three places: your machine, a stranger's machine
# (the load droplet, which is not on the SSH allowlist) and the server itself.
# usage: 20-checks.sh <name>
. "$(dirname "$0")/lib.sh"
NAME="${1:?name}"; target "$NAME"; LOAD_IP=$(load_ip); export LOAD_IP
rows=()
add() { rows+=("$(jq -cn --arg c "$1" --arg w "$2" --arg g "$3" '{check:$c, want:$w, got:$g, pass:($w==$g)}')"); }

# From your machine
out=$(ssh "${SSH_OPTS[@]}" "root@$IP" true 2>&1 || true)
add "root login over SSH" "denied" "$(grep -q 'Permission denied' <<<"$out" && echo denied || echo "$out")"
out=$(ssh -o StrictHostKeyChecking=accept-new -o UserKnownHostsFile="$ROOT/.known_hosts" -o ConnectTimeout=5 \
  -o PreferredAuthentications=password,keyboard-interactive -o PubkeyAuthentication=no -o NumberOfPasswordPrompts=0 \
  "deploy@$IP" true 2>&1 || true)
add "password login offered" "no (publickey only)" "$(grep -q 'Permission denied (publickey)' <<<"$out" && echo 'no (publickey only)' || echo "$out")"
add "deploy user login with key" "ok" "$(ssh_to "$IP" 'echo ok' 2>&1)"

# From a machine that is not on the allowlist
for port in 22 3000 5432 443; do
  r=$(ssh_load "timeout 5 bash -c '</dev/tcp/$IP/$port' >/dev/null 2>&1 && echo open || echo closed")
  want=closed; [ "$port" = 443 ] && want=open
  add "port $port from another droplet" "$want" "$r"
done
add "HTTPS certificate issuer" "Let's Encrypt" "$(echo | openssl s_client -connect "$IP:443" -servername "$HOST" 2>/dev/null | openssl x509 -noout -issuer 2>/dev/null | grep -q "Let's Encrypt" && echo "Let's Encrypt" || echo other)"
add "API without a token (from another droplet)" "401" "$(ssh_load "curl -s -o /dev/null -m 5 -w '%{http_code}' https://$HOST/api/notes")"
add "health check without a token" "200" "$(ssh_load "curl -s -o /dev/null -m 5 -w '%{http_code}' https://$HOST/healthz")"
add "HTTP redirects to HTTPS" "308" "$(curl -s -o /dev/null -m 5 -w '%{http_code}' "http://$HOST/healthz")"

# On the server
remote=$(ssh_to "$IP" 'bash -s' <<'R'
sshd=$(sudo sshd -T)
echo "sshd permitrootlogin|$(awk '$1=="permitrootlogin"{print $2}' <<<"$sshd")"
echo "sshd passwordauthentication|$(awk '$1=="passwordauthentication"{print $2}' <<<"$sshd")"
echo "ufw|$(sudo ufw status | head -1 | awk '{print $2}')"
echo "swap active|$(swapon --show=NAME --noheadings | head -1)"
echo "vm.swappiness|$(sysctl -n vm.swappiness)"
echo "listening on public interfaces|$(sudo ss -Htln | awk '{print $4}' | grep -vE '^(127\.|\[::1\]|127\.0\.0\.53|127\.0\.0\.54)' | sed -E 's/.*:([0-9]+)$/\1/' | sort -nu | tr '\n' ' ' | sed 's/ $//')"
echo "postgres TCP listener|$(sudo ss -Htln | grep -c ':5432 ' || true)"
echo "app restart policy|$(systemctl show app -p Restart --value)"
echo "postgres restart policy|$(systemctl show "postgresql@$(ls /etc/postgresql | sort -V | tail -1)-main" -p Restart --value)"
tok=$(sudo awk -F= '/^API_TOKEN=/{print $2}' /etc/app/app.env)
echo "upload over 5 MB|$(head -c 6000000 /dev/zero | curl -s -o /dev/null -w '%{http_code}' -H @<(printf 'Authorization: Bearer %s\n' "$tok") --data-binary @- http://127.0.0.1:3000/api/files)"
echo "app.env readable by others|$(stat -c %a /etc/app/app.env | grep -q '[1-7]$' && echo yes || echo no)"
echo "caddy restart policy|$(systemctl show caddy -p Restart --value)"
echo "app MemoryMax set|$( [ "$(systemctl show app -p MemoryMax --value)" != infinity ] && echo yes || echo no)"
deny=$(systemctl show app -p IPAddressDeny --value)
code=$(sudo systemd-run --wait --pipe -q -p User=app -p "IPAddressDeny=$deny" curl -s -m 3 -o /dev/null -w '%{http_code}' http://169.254.169.254/metadata/v1/id || true)
echo "app can reach metadata service|$([ "$code" = 200 ] && echo yes || echo "no (IPAddressDeny=$deny)")"
echo "metadata service without the deny rule|$(sudo systemd-run --wait --pipe -q -p User=app curl -s -m 3 -o /dev/null -w '%{http_code}' http://169.254.169.254/metadata/v1/id || true)"
echo "unattended-upgrades allows nodesource+caddy|$(sudo unattended-upgrade --dry-run -d 2>&1 | grep -m1 'Allowed origins' | grep -q 'deb.nodesource.com.*dl.cloudsmith.io' && echo yes || echo no)"
echo "automatic reboot|$(apt-config dump | awk -F'"' '/Unattended-Upgrade::Automatic-Reboot "/{print $2}')"
echo "automatic reboot time|$(apt-config dump | awk -F'"' '/Automatic-Reboot-Time/{print $2}')"
echo "journald persistent|$( [ -d /var/log/journal ] && echo yes || echo no)"
echo "journald cap|$(systemd-analyze cat-config systemd/journald.conf 2>/dev/null | awk -F= '/^SystemMaxUse/{v=$2}END{print v}')"
echo "backup timer|$(systemctl is-enabled onebox-backup.timer 2>/dev/null)"
echo "do-agent (metrics)|$(systemctl is-active do-agent 2>/dev/null)"
R
)
while IFS='|' read -r c g; do
  case "$c" in
    "sshd permitrootlogin") w=no;; "sshd passwordauthentication") w=no;; ufw) w=active;;
    "swap active") w=/swapfile;; vm.swappiness) w=10;; "listening on public interfaces") w="22 80 443";;
    "postgres TCP listener") w=0;; "app restart policy") w=on-failure;; "postgres restart policy") w=on-failure;;
    "app MemoryMax set") w=yes;; "caddy restart policy") w=on-failure;; "upload over 5 MB") w=413;; "app.env readable by others") w=no;; "app can reach metadata service") w="no (IPAddressDeny=169.254.169.254/32)";; "metadata service without the deny rule") w=200;;
    "unattended-upgrades allows nodesource+caddy") w=yes;; "automatic reboot") w=true;; "automatic reboot time") w=04:30;;
    "journald persistent") w=yes;; "journald cap") w=300M;; "backup timer") w="${WANT_BACKUP_TIMER:-enabled}";; "do-agent (metrics)") w=active;;
    *) w="?";;
  esac
  add "$c" "$w" "$g"
done <<<"$remote"

printf '%s\n' "${rows[@]}" | jq -s --argjson s "$(stamp "$IP")" --arg name "$NAME" \
  '$s + {name:$name, passed:(map(select(.pass))|length), total:length, checks:.}' | redact | tee "$RESULTS/checks-$NAME.json" \
  | jq -r '.checks[] | "\(if .pass then "PASS" else "FAIL" end)  \(.check): \(.got)"'
