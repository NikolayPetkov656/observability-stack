# Plan: replace Dozzle with real observability

**Dozzle shows live logs and forgets them.** We want to know that something broke, where, and why, even days later.

**In short:** the free Grafana tools, on one server, with Docker Compose. Every app server sends its data there. Nothing is open to the internet.

```
each app server            monitoring server
  apps → Alloy  ──────→  Loki (logs)          → Grafana (website)
        private network   Prometheus (metrics) → Alertmanager → Discord, email
                          Tempo (traces)
```

## What and why

| Need | Tool | Why this one |
|---|---|---|
| Collect | Alloy | One program for logs, metrics and traces |
| Logs | Loki | Cheap: indexes only labels, not every word |
| Metrics | Prometheus | The standard, most apps support it |
| Traces | Tempo | Cheap, and links to the logs in Grafana |
| Alerts | Alertmanager | Works even if Grafana is down |
| Look | Grafana | Everything in one place |
| Watch the watcher | healthchecks.io | Warns us if the whole server dies |

**Not chosen**

| Option | Why not |
|---|---|
| Paid service (Datadog, Grafana Cloud) | Less work, but the price grows with data, and logs leave our servers |
| Elasticsearch | Strong search, but needs much more memory |
| Kubernetes | Too much for one server |

## How long we keep data

| Data | Keep | Why |
|---|---|---|
| Logs | 30 days | Problems are often reported late |
| Traces | 14 days | Biggest per request, useful only when fresh |
| Metrics | 90 days, max 10 GB | Small, and show trends |

Each tool deletes its own old data.

## Storage space

Busiest moment of our test (3 small apps, about 1 request per second), as if it lasted all day:

| Data | Per day | For the whole period |
|---|---|---|
| Logs | 200 MB | 6 GB |
| Traces | 112 MB | 1.6 GB |
| Metrics | about 40 MB | about 3.5 GB |

Together about 11 GB, so a **50 GB disk** is plenty to start. Logs and traces are counted before compression. Metrics are calculated: 4,300 values every 15 s, about 1.5 bytes each.

**When we grow:** traces grow with visitors. At 100 times the traffic they alone need about 10 GB a day (measured: 9.5). Then we keep all errors and slow requests, but only some normal ones. Logs and traces move to S3 storage, which does not fill up. Alert at 85% disk.

## Updates

- Versions are fixed. Nothing updates by surprise.
- Once a month: read release notes → backup → change one version → check. Undo = old version number, or the backup.
- Prometheus: the long-support version.
- Linux security updates: automatic.
- Alerts pause for a few seconds during an update. Apps are not affected.

## Is anything open to the internet?

**No.**

| Door | Who can use it |
|---|---|
| Grafana | Only us. AWS: through AWS login. Hetzner: SSH tunnel, allowed only from our own address |
| Sending data | Only our app servers, over the private network |
| Everything else | Closed |

Outgoing only: Discord, email, healthchecks.io, updates. Docker access is read-only, because full access equals root.

## Works anywhere

Docker Compose runs on any Linux server. S3 storage exists at both AWS and Hetzner. Only the server setup and the login door differ.

**Cost on AWS:** about $38 a month (4 GB server, disks, address), before tax and traffic. To confirm before buying.

## Moving from Dozzle

1. Start the new stack next to Dozzle.
2. Use both for two weeks.
3. Everything found in the new one? Remove Dozzle.

## Weak points

| Risk | Answer |
|---|---|
| One monitoring server: if it dies, we are blind | Apps keep running, healthchecks.io warns us, restore from backup |
| More parts than Dozzle | Everything is in files, easy to rebuild |
| Traces need a small change in each app | Start with logs and metrics, they need little or none |

## Already proven

We built it on a PC to test the plan. **Works:** logs, metrics, traces, alerts, backup and restore, one update and undo, a second server, 100 requests a second, a full disk.
**Not built yet:** S3 storage, automatic backups and Linux updates. **Not tried:** a real AWS or Hetzner server.
