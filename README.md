# one-server-done-right

A small app (Node.js + Postgres + uploaded files) on one cheap DigitalOcean droplet,
set up the way you would want it in production, and then tested by breaking it:
reboots, `kill -9`, a memory spike with and without swap, a full restore onto a new
droplet, and an uptime check that has to notice the app is down.

Companion repo for the DevOps Daily post
[Your app on one $6 droplet, done properly](https://devops-daily.com/posts/one-server-done-right-2027).

## Run it on your own droplet

Create an Ubuntu 26.04 droplet and paste [`deploy/cloud-init.yaml`](deploy/cloud-init.yaml)
into the user data field. Or, on an existing droplet:

```bash
git clone https://github.com/The-DevOps-Daily/one-server-done-right
cd one-server-done-right
sudo DOMAIN=app.example.com ACME_EMAIL=you@example.com ./deploy/setup.sh
```

Without `DOMAIN`, the server uses `<ip>.sslip.io`, so HTTPS works before you set up DNS.
Then copy your backup settings over SSH (never in user data) and turn on the timer:

```bash
scp backup.env deploy@<ip>:/tmp/backup.env
ssh deploy@<ip> 'sudo install -m 600 /tmp/backup.env /etc/app/backup.env && rm /tmp/backup.env \
  && sudo systemctl enable --now onebox-backup.timer'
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
./scripts/65-restore.sh onebox-restore s-1vcpu-1gb backup.env
./scripts/70-uptime.sh onebox-1gb
python3 scripts/report.py
./scripts/90-destroy.sh           # deletes every droplet with the tag, the firewall, uptime checks
```

`app/break-quota-lock.sh` removes the quota lock and runs the tests again, to show
that the concurrency test can fail.

## Results

See [results/summary.md](results/summary.md).

## License

MIT
