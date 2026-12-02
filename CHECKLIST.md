# One server, done properly: checklist

Tick each line on your own server. Every item has a command that proves it.
`deploy/setup.sh` does all of the "Set up" items; the "Prove it" items are yours.

## Set up

- [ ] **Cloud Firewall** on the droplet: SSH (22) from your IP only, 80 and 443 from anywhere.
      `doctl compute firewall list`
- [ ] **ufw** on the box as a second layer: `sudo ufw status` shows `active`, 22/80/443 only.
- [ ] **A non-root user** with your SSH key and sudo; you log in as that user.
- [ ] **SSH keys only, no root login**: `sudo sshd -T | grep -E 'permitrootlogin|passwordauthentication'` prints `no` twice.
- [ ] **Swap file** (2x RAM, up to 2 GB) with `vm.swappiness=10`: `swapon --show`, `sysctl vm.swappiness`.
- [ ] **Automatic security updates** with a reboot window:
      `apt-config dump | grep -E 'Automatic-Reboot|Origins-Pattern'` and `systemctl list-timers apt-daily-upgrade.timer`.
- [ ] **Third-party repos are patched too** (Node.js, Caddy):
      `sudo unattended-upgrade --dry-run -d | grep 'Allowed origins'` lists them.
- [ ] **The app runs under systemd** with `Restart=on-failure`, `MemoryMax` and sandboxing:
      `systemctl show app -p Restart -p MemoryMax`.
- [ ] **Postgres restarts if it dies** (the packaged unit does not):
      `systemctl show 'postgresql@*' -p Restart` prints `on-failure`.
- [ ] **Only Caddy and SSH listen on public interfaces**: `sudo ss -tln` shows the app on 127.0.0.1 and no Postgres TCP port.
- [ ] **HTTPS from Caddy**, HTTP redirects to HTTPS: `curl -I http://your-domain` returns 308.
- [ ] **The API needs a token**, uploads have a size limit and a total quota (`/etc/app/app.env`).
- [ ] **Journal is persistent and capped**: `journalctl --disk-usage`, `journalctl -b -1` shows the previous boot.
- [ ] **Nightly backups** of the database and the uploaded files to object storage:
      `systemctl list-timers onebox-backup.timer`.
- [ ] **A copy of the restic password** is somewhere that is not this server.
- [ ] **Uptime check** on `/healthz` with an alert to your email or Slack.
- [ ] **Metrics agent** for memory and disk graphs and alerts: `systemctl is-active do-agent`.

## Prove it

- [ ] **Reboot test**: `sudo reboot`, then the site answers again without you touching anything.
- [ ] **Kill test**: `sudo kill -9 $(systemctl show -p MainPID --value app)`, then `/healthz` is back within seconds.
- [ ] **Restore test**: build a new droplet, copy `backup.env`, run `sudo onebox-restore`. It must print `restore finished` with no `FAIL` lines.
- [ ] **Alert test**: `sudo systemctl stop app` and wait for the uptime alert. Then start it again.
- [ ] **Do it again** every few months, and after any big change.

## Know the limits

- [ ] One server is one point of failure. Write down how long a restore takes (your restore test) and decide if that is acceptable.
- [ ] Swap is a safety net, not more RAM. If the box keeps swapping in and out during normal traffic (`vmstat 1`, columns si and so), resize it.
- [ ] Move to a managed database or App Platform when you need failover, point-in-time recovery or zero-downtime deploys.
