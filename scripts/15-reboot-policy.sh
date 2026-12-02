#!/usr/bin/env bash
# Show that unattended-upgrades schedules a reboot in the window when an update needs one.
# It fakes "an update needs a reboot" with /var/run/reboot-required, runs unattended-upgrade,
# reads the scheduled shutdown, then cancels it.
# usage: 15-reboot-policy.sh <name>
. "$(dirname "$0")/lib.sh"
NAME="${1:?name}"; target "$NAME"
ssh_to "$IP" 'bash -s' <<'R' | tee "$RESULTS/reboot-policy-$NAME.txt"
existed=no; [ -f /var/run/reboot-required ] && existed=yes
sudo touch /var/run/reboot-required
echo "\$ sudo unattended-upgrade -v | tail -3"
sudo unattended-upgrade -v 2>&1 | tail -3
echo "\$ cat /run/systemd/shutdown/scheduled"
cat /run/systemd/shutdown/scheduled 2>/dev/null
usec=$(awk -F= '/^USEC=/{print $2}' /run/systemd/shutdown/scheduled 2>/dev/null)
[ -n "$usec" ] && echo "scheduled for: $(date -u -d "@$((usec / 1000000))" '+%F %T UTC')"
sudo shutdown -c
[ "$existed" = no ] && sudo rm -f /var/run/reboot-required
echo "cancelled; reboot-required existed before the test: $existed"
R
