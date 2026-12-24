---
title: Loki
sidebar_label: Loki
---

# Loki

Log aggregation and storage with label-based indexing.

| | |
|---|---|
| **Category** | Observability |
| **Deploy** | `./uis deploy loki` |
| **Undeploy** | `./uis undeploy loki` |
| **Depends on** | None |
| **Required by** | otel-collector, grafana |
| **Helm chart** | `grafana/loki` (unpinned) |
| **Default namespace** | `monitoring` |

## What It Does

Loki is the log aggregation backend for UIS observability. Unlike traditional log systems, Loki indexes only labels (not full text), making it lightweight and cost-effective. Logs are queried using LogQL.

UIS deploys 3 components:
- **Loki** — stores and indexes logs
- **Loki Canary** — synthetic log generator for health monitoring
- **Loki Gateway** — nginx-based entry point for log ingestion

Key capabilities:
- **LogQL** query language for filtering and aggregating logs
- **Label-based indexing** — fast queries on stream selectors
- **JSON field extraction** — parse structured logs at query time
- **24-hour retention** with automatic compaction
- **OTLP ingestion** — receives logs from the OpenTelemetry Collector

## Deploy

```bash
./uis deploy loki
```

No dependencies. Deploy before otel-collector and grafana.

## Verify

```bash
# Quick check
./uis verify loki

# Manual check
kubectl get pods -n monitoring -l app.kubernetes.io/name=loki

# Test readiness
kubectl exec -it -n monitoring loki-0 -- wget -qO- http://localhost:3100/ready
```

## Configuration

Loki configuration is in `manifests/032-loki-config.yaml`. Key settings:

| Setting | Value | Notes |
|---------|-------|-------|
| Retention | `24h` | Logs kept for 24 hours |
| Port | `3100` | Loki API |
| Mode | `SingleBinary` | All components in one process |
| Compaction | Enabled | Automatic log compaction |
| Self-metrics | Scraped | `prometheus.io/scrape` annotation on the Service — this cluster has no ServiceMonitor CRD (`urb-agents#2903` F5) |

### Key Files

| File | Purpose |
|------|---------|
| `manifests/032-loki-config.yaml` | Helm values (retention, storage, limits) |
| `ansible/playbooks/032-setup-loki.yml` | Deployment playbook |
| `ansible/playbooks/032-remove-loki.yml` | Removal playbook |

## Storage

Ships with a local-path PVC (`filesystem`) by default - unchanged by anything below.

🔵 **Design-and-test exploration, not a shipped feature yet**
(`urb-agents#2401`/`PLAN-system-loki-garage-storage-test`): `032-setup-loki.yml` also
accepts an opt-in Garage (S3) backend, to answer whether that's viable before it is
ever considered for a production observability build. There is no `uis deploy
loki --storage` flag - this is a raw playbook invocation, the same pattern this
repository already uses for a service's own one-off parameter before a CLI surface
is justified (see `uis-cli.sh`'s own comment on the GitHub Runner CLI gap):

```bash
ansible-playbook ansible/playbooks/032-setup-loki.yml \
  -e target_host=<host> -e loki_storage_backend=garage
```

Requires `./uis deploy garage` first, and `LOKI_GARAGE_ACCESS_KEY`/`SECRET_KEY` present
in `urbalurba-secrets` (`./uis secrets generate && ./uis secrets apply` picks up the
dev-default placeholder from `00-common-values.env.template`). The playbook imports a
**dedicated** Garage key for Loki's own `loki` bucket - never the account-wide
bootstrap key, which Garage's own setup denies create-bucket rights right after
deploy (see [Garage](../storage/garage.md)) - and the existing push→query validation
(already part of this playbook) proves ingestion and query against whichever backend
was actually configured.

## Retention override

(`urb-agents#2735`, moved into this repo via `#2921` after a plain redeploy silently
dropped it as an unmanaged overlay — `#2903`/`#2905`/`#2920`): `032-setup-loki.yml` also
accepts an opt-in longer retention for urb's own log records, off (`0`) by default — same
opt-in-overlay shape as the Garage backend above:

```bash
ansible-playbook ansible/playbooks/032-setup-loki.yml \
  -e target_host=<host> -e loki_urb_retention_days=30
```

Keeps `{service_name="urb"}` records for N days while everything else still ages out at
the global 24h `retention_period` above. Combines cleanly with the Garage backend option;
each is an independent Helm overlay file.

## Undeploy

```bash
./uis undeploy loki
```

Services that depend on Loki (otel-collector, grafana) will lose log data.

## Troubleshooting

**Pod won't start:**
```bash
kubectl describe pod -n monitoring -l app.kubernetes.io/name=loki
kubectl logs -n monitoring -l app.kubernetes.io/name=loki
```

**No logs appearing in Grafana:**
Check that the Loki datasource is configured and that OTLP Collector is forwarding logs:
```bash
kubectl logs -n monitoring -l app.kubernetes.io/name=opentelemetry-collector --tail=20
```

**Gateway returning 503:**
```bash
kubectl get pods -n monitoring -l app.kubernetes.io/component=gateway
kubectl logs -n monitoring -l app.kubernetes.io/component=gateway
```

## Learn More

- [Official Loki documentation](https://grafana.com/docs/loki/latest/)
- [LogQL query language](https://grafana.com/docs/loki/latest/query/)
- [Grafana dashboards](./grafana.md)
