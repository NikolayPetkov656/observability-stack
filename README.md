# Observability stack

Shows what our servers and apps are doing, and why they break. Replaces Dozzle. The design and the reasons: [PLAN.md](PLAN.md).

**Status:** logs ✅ metrics ✅ alerts ✅ traces ✅ backups and limits ✅ | AWS: files ready, nothing created yet

## How it works

```
apps and server → Alloy → Loki (logs)          → Grafana (website)
                        → Prometheus (numbers) →
                        → Tempo (traces)       →

Prometheus → Alertmanager → Discord, email
```

| Part | Job | Keeps data |
|---|---|---|
| Alloy | Collects everything, runs on each server | - |
| Loki | Stores logs | 30 days |
| Prometheus | Stores numbers | 90 days or 10 GB |
| Tempo | Stores traces: the path of one request | 14 days |
| Alertmanager | Sends alerts | - |
| Grafana | Shows it all | - |
| docker-proxy | Lets us read Docker, not control it | - |
| container-metrics | Measures each container | - |
| demo-app, demo-catalog, demo-payment | Fake shop with errors on purpose | - |

## Start it

In Ubuntu, inside this folder:

```bash
sudo ./scripts/install-docker.sh $USER   # first time only, then reopen Ubuntu
cp .env.example .env                     # first time only, then fill it in
docker compose up -d --build             # start
docker compose ps                        # check
docker compose down                      # stop, data is kept
```

Open http://localhost:3000/d/overview (user `admin`, password in `.env`).

⚠️ `docker compose down -v` deletes all data.

**Add an app:** logs work by themselves. For numbers, give the app a `/metrics` page, the label `metrics.port: "8000"` and the `apps` network. For traces, use OpenTelemetry and send to `http://alloy:4318` (example: `demo-app/telemetry.py`).

**Add a server** (settings: last part of `.env.example`):

1. Monitoring server: set `COMPOSE_FILE` and `PRIVATE_IP` in `.env`, then `docker compose up -d`
2. New server: set the four addresses in `.env`, then `docker compose -f compose.app-server.yaml up -d --build`

⚠️ These doors have no password. The firewall must allow only our app servers.

**Test with many visitors:** `VISITORS=100 docker compose up -d demo-app`

## Find a problem in 3 steps

1. **Numbers:** something is wrong (dashboard or alert).
2. **Traces:** which step? Click a Trace ID in "Slow or failed requests".
3. **Logs:** why? Click "Related logs" in the trace.

Example: a checkout took 2.4 s. The payment provider took 2.37 s of it.

## Alerts

Rule: only alert when a person must act.

| Alert | When | Sent to |
|---|---|---|
| App down | No copy alive for 2 min | 🔴 Discord + email |
| Many failures | Over 10% for 5 min | 🔴 |
| Disk almost full | Over 85% for 5 min | 🔴 |
| Monitoring broken | A part is down, or a server does not report its disk, for 3 min | 🔴 |
| App slow | p95 over 3 s for 10 min | 🟡 Discord |
| Memory almost full | Over 90% for 10 min | 🟡 |
| App keeps crashing | 3 restarts in 15 min | 🟡 |

**Who watches the watcher?** We send "I'm alive" every 4 min to healthchecks.io. If it stops, they warn us.

- Rules: `prometheus/alerts.yml`. New app: add it to the `AppDown` rule.
- After changing rules: `docker compose restart prometheus`
- After changing secrets in `.env`: `docker compose up -d --force-recreate alertmanager`
- Test the rules: `docker compose exec prometheus promtool test rules /etc/prometheus/tests/alerts.test.yml`

## Check the files

```bash
./scripts/check.sh   # about 30 s, starts nothing
```

Checks all settings, alert rules and AWS files. GitHub does it after every upload.

## Backup and restore

```bash
./scripts/backup.sh                        # save, about 15 s, nothing is lost
./scripts/restore.sh backups/<date> test   # try it in a separate copy
./scripts/restore.sh backups/<date>        # real restore, replaces current data
```

- `.env` is **not** in the backup. Keep its passwords in a password manager.
- Backups are on the same PC. Copy them somewhere else.

## Update

1. Read the release notes and make a backup.
2. Change **one** version number in `compose.yaml`.
3. `docker compose up -d`, then check the dashboard.

**Undo:** put the old number back and run step 3 again. If the data is broken, restore the backup.

Prometheus: stay on 3.13 (long support, until July 2027).

## AWS

`aws/` describes the server in files (OpenTofu). **Nothing is created yet.**

| Part | Why |
|---|---|
| One server, 4 GB (`t4g.medium`) | We use about 1.2 GB now |
| Separate 50 GB data disk | Replace the server, keep the data |
| Firewall: nobody can connect in | We enter through AWS login instead, no SSH |
| Everything encrypted | Lost disk = no lost data |
| Cost warning by email | It warns, it does not stop spending |

Cost: about $38 a month (server 28, disks 7, internet address 4), before tax and traffic.

```bash
./scripts/tofu.sh init   # first time only
./scripts/tofu.sh test   # check with a fake AWS, free
./scripts/tofu.sh plan   # show what would be created, free
./scripts/tofu.sh apply  # create it, COSTS MONEY
```

Still to build: copy our stack and passwords to the server, backups to S3.

## Security

- Only Grafana can be opened, and only from this PC.
- Nobody but docker-proxy touches Docker, and it can only read.
- Every container has a memory limit. A greedy one is restarted, the rest keep running.
- Passwords are only in `.env`. Never put that file in git.
- New Grafana password: `docker compose exec grafana grafana cli admin reset-admin-password NEW` (changing `.env` is not enough).

## Choices

| Choice | Why |
|---|---|
| Servers push their data | New servers need no setup |
| Docker Compose | Runs on any Linux server |
| Fixed versions | No surprise updates |
| Alertmanager, not Grafana alerts | Short rules, testable, works if Grafana is down |
| No alert for high CPU | Busy is fine if customers are fine |
| Grafana open only to this PC | Nothing on the internet |
| Own container-metrics | The usual tool (cAdvisor) wanted too much power |
| Settings and dashboards in files | Easy to rebuild |
| AWS login, not Tailscale | One less company to trust |
| OpenTofu for AWS | The server is a file too: easy to rebuild or remove |

## Problems we hit

| Problem | Cause | Fix |
|---|---|---|
| New containers found late | Alloy checked too rarely | Check every 5 s |
| CPU showed 54%, really 1% | New server had little data | Compare with measured time only |
| New secrets ignored | Docker does not notice secret changes | `--force-recreate` |
| Alert bar red with no alerts | Only tested with an alert on | Show green "None" |
| Unreadable AWS disk would be formatted | Same code for "empty" and "unreadable" | Read it first (found in a test) |
| Disk alarm could be dead without anyone knowing | No disk numbers = nothing to compare | "Monitoring broken" now also warns about this |
| Dashboard did not load | WSL misses Windows file changes | Check on a timer |

## Tested

- New app copy: measured after 19 s.
- Loki restart: logs kept.
- Prometheus down for 34 s: gap filled afterwards.
- Shop stopped: alarm after 2 min 51 s, "fixed" message after restart (fake Discord and mailbox).
- Real test alert: accepted by Discord, Gmail and healthchecks.io.
- One failed checkout followed through all 3 services, with its logs.
- Tempo restart: traces kept.
- Backup restored into a copy: same number of logs and metrics as the original.
- Prometheus updated to 3.17 and back in the copy: data kept.
- Program asking for 500 MB with a 128 MB limit: stopped.
- Proxy refused a "stop container" command.
- Fresh download on an empty server: everything runs after 42 s.
- Second server: logs, numbers and traces arrive by themselves. Removed again: no false alarm.
- 100 visitors at once (100 requests a second, 3 min): nothing refused, no restarts.
- Disk filled to 91%: alarm after 5.5 min, "fixed" message 1 min after freeing it.
- Disk 100% full for 75 s: nothing crashed, it recovered by itself.
- 7 mistakes made on purpose in the settings: `check.sh` found all 7.
- PC off for 14 hours: everything started again by itself.
- healthchecks.io warned us when the monitoring was off.
- AWS files checked with a fake AWS. Opening the firewall on purpose: test fails, as it should.
- First-boot script: formats an empty disk, keeps a used one, stops if it cannot read it.

## Known risks

| Risk | Plan |
|---|---|
| Backups are manual and on the same PC | Automatic and in S3 on AWS |
| Restarting Alloy leaves a gap of up to 1 min in the numbers | Accepted |
| One monitoring server: if it dies, we are blind | Outside check warns us (warning received) |
| Loki has no size limit, only 30 days | Disk alert |
| While the disk is 100% full, new log lines are lost | Act on the alert at 85% |
| We keep every trace: 100 requests a second make 9.5 GB a day | Keep only some, decide on AWS |
| The newest versions still contain known weaknesses (scanned with Grype), most in `docker-proxy` | None on the "attacked right now" list, nothing open to the internet. Scan again at each monthly update |
| Very short containers (a few seconds) can be missed | Accepted |
| Deleting old data not seen yet | Check after 30 days |
| AWS files never ran on the real AWS | First `plan`, then `apply` together |
| Updates are manual | Check once a month |
