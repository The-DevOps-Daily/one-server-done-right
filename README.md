# one-server-done-right

A small app (Node.js + Postgres + uploaded files) on one cheap DigitalOcean droplet,
set up the way you would want it in production, and then tested by breaking it:
reboots, `kill -9`, a memory spike with and without swap, a full restore onto a new
droplet, and an uptime check that has to notice the app is down.

Companion repo for the DevOps Daily post
[Your App on One $6 Droplet, Done Properly (2027 Edition)](https://devops-daily.com/posts/one-server-done-right-2027).

## Run it on your own droplet

Create an Ubuntu 26.04 droplet and paste [`deploy/cloud-init.yaml`](deploy/cloud-init.yaml)
into the user data field. It runs `deploy/setup.sh` from the `v1.0.0` tag as root, so read it first. Or, on an existing droplet:

```bash
git clone https://github.com/The-DevOps-Daily/one-server-done-right
cd one-server-done-right
sudo DOMAIN=app.example.com ACME_EMAIL=you@example.com ./deploy/setup.sh
```

Without `DOMAIN`, the server uses `<ip>.sslip.io`, so HTTPS works before you set up DNS.
Then copy your backup settings over SSH (never in user data) and turn on the timer:

```bash
chmod 600 backup.env
ssh deploy@<ip> 'sudo sh -c "umask 077; rm -f /etc/app/backup.env; cat > /etc/app/backup.env" && sudo systemctl enable --now onebox-backup.timer' < backup.env
```

`backup.env` holds `RESTIC_REPOSITORY`, `RESTIC_PASSWORD`, `AWS_ACCESS_KEY_ID` and
`AWS_SECRET_ACCESS_KEY` (see [`deploy/backup.env.example`](deploy/backup.env.example)).

Then work through [CHECKLIST.md](CHECKLIST.md).

## What `deploy/setup.sh` sets up

| Piece | How |
|---|---|
| Login | `deploy` user with your SSH key and sudo; root login and passwords off |
| Firewall | DigitalOcean Cloud Firewall in front, `ufw` on the box (22, 80, 443) |
| Updates | `unattended-upgrades` for Ubuntu security, NodeSource and Caddy; reboots at 04:30 UTC when needed |
| Swap | swap file, 2x RAM up to 2 GB, `vm.swappiness=10` |
| Database | Postgres 18 from Ubuntu, Unix socket only, plus a `Restart=on-failure` drop-in |
| App | systemd unit with `Restart=on-failure`, `MemoryMax`, sandboxing, no access to the metadata service |
| HTTPS | Caddy from its official apt repo, automatic Let's Encrypt certificates |
| Logs | journald, persistent, 300 MB and 30 days at most |
| Backups | restic to S3-compatible storage (Spaces), nightly timer, 7 daily / 4 weekly / 6 monthly |
| Restore | `onebox-restore` restores and checks row counts, a checksum of every note and every file |

The app needs a bearer token for `/api/*` (generated into `/etc/app/app.env`), limits
uploads to 5 MB and the total to 1 GB, and checks the quota under a database lock.

## The tests

The `scripts/` folder runs every test from your machine with `doctl`. Each writes
a JSON file to `results/`, stamped with the git revision.

```bash
cp .env.example .env              # SSH_KEY_ID, REGION
export DIGITALOCEAN_ACCESS_TOKEN=...
./scripts/00-firewall.sh          # Cloud Firewall: SSH from your IP only
./scripts/05-load-droplet.sh      # a second droplet that runs k6
./scripts/10-create.sh onebox-1gb s-1vcpu-1gb
./scripts/20-checks.sh onebox-1gb # hardening checks from 3 places
./scripts/30-seed.sh onebox-1gb   # 200,000 notes and 200 files
./scripts/40-load.sh onebox-1gb swap-on
SWAP=off ./scripts/40-load.sh onebox-1gb swap-off
./scripts/45-spike.sh onebox-1gb swap-on 768
SWAP=off ./scripts/45-spike.sh onebox-1gb swap-off 768
./scripts/50-reboot.sh onebox-1gb 5
./scripts/55-kill.sh onebox-1gb 5
./scripts/60-backup.sh onebox-1gb
./scripts/65-restore.sh onebox-restore s-1vcpu-1gb backup.env onebox-1gb
./scripts/70-uptime.sh onebox-1gb
python3 scripts/report.py
./scripts/90-destroy.sh           # deletes every droplet with the tag, the firewall, uptime checks
```

`app/break-quota-lock.sh` removes the quota lock and runs the tests again, to show
that the concurrency test can fail.

## Results

Recorded on 2 December 2026 in `fra1`, Ubuntu 26.04, on fresh droplets built from
commit `ff2f135` (`/etc/onebox-version` on each server). The `v1.0.0` tag has the same
server code plus one later fix: the upload-slot counter is now taken before any `await`
(no measurement used concurrent uploads). Full data in
[results/summary.md](results/summary.md) and the files next to it.

| Test | $6 droplet (1 GiB) | $4 droplet (512 MiB) |
|---|---|---|
| Create to HTTPS, incl. first-boot reboot | 5 min 55 s | 4 min 42 s |
| Hardening checks | 33 of 33 | 33 of 33 |
| Reboot to HTTPS 200 (5 runs) | 30.6 to 34.3 s | 26.0 to 26.5 s |
| `kill -9` app / Caddy / Postgres | 2.4-2.6 / 2.4-2.5 / 6.0-6.2 s | 2.3-2.5 / 2.2-2.4 / 5.7-7.7 s |
| Postgres and Caddy without our `Restart=` drop-in | stay down | stay down |
| p95 at 200 req/s | 49 ms | 53 ms |
| At 400 req/s | CPU at 97%, p95 1.17 s, 0% failed, 386 not started | heavy swapping, 147 good responses/s, 9,733 not started |
| 768 / 384 MiB job under load, no swap | job OOM-killed (exit 137), services fine | job OOM-killed, services fine |
| Same job with swap | finished in 82-83 s, app p95 58-62 ms over 90 s, 0 errors | finished in 49-53 s, app p95 33-302 ms over 90 s, 0 errors |
| Backup (70 MiB DB + 98 MiB files) | 13.1 s | - |
| New droplet to restored and verified | 6 min 7 s (restore itself 13.2 s) | - |
| Uptime check: app stopped to `DOWN` | 117 s | - |

Runs on earlier commits are kept in [results/earlier-revisions](results/earlier-revisions).
The `boots` field in `provision-onebox-1gb.json` and `provision-onebox-512mb.json` is one
too low (a counting bug fixed in 82ba464); both droplets did reboot once, which is what
`10-create.sh` waits for. Spend: [results/cost-2026-12-02.md](results/cost-2026-12-02.md);
cleanup check: [results/cleanup-2026-12-02.txt](results/cleanup-2026-12-02.txt).

## License

MIT
