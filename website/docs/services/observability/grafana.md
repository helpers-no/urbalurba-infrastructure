---
title: Grafana
sidebar_label: Grafana
---

# Grafana

Visualization and dashboards for metrics, logs, and traces.

| | |
|---|---|
| **Category** | Observability |
| **Deploy** | `./uis deploy grafana` |
| **Undeploy** | `./uis undeploy grafana` |
| **Depends on** | prometheus, loki, tempo, otel-collector |
| **Required by** | None |
| **Helm chart** | `grafana/grafana` (unpinned) |
| **Default namespace** | `monitoring` |

## Admin login

Log in as `admin` with your `DEFAULT_ADMIN_PASSWORD`. Before 1.6.303, Grafana was installed with a fixed password that is public in this repository, whatever you had chosen.

**On a server installed before 1.6.303, deploy Grafana again:** `./uis deploy grafana`. This replaces the stored password, including one you changed in the Grafana web page. If you never set `DEFAULT_ADMIN_PASSWORD`, it is the public default: set your own first, then run `./uis secrets generate && ./uis secrets apply`.

To change it later, do the same three commands.

## What It Does

Grafana is the visualization frontend for UIS observability. It connects to Prometheus (metrics), Loki (logs), and Tempo (traces) and provides a unified interface for exploring telemetry data.

Key capabilities:
- **Pre-configured datasources** — Prometheus, Loki, and Tempo connected automatically
- **Dashboard sidecar** — dashboards deployed as ConfigMaps are auto-loaded
- **Explore mode** — ad-hoc queries across all datasources
- **Correlation** — jump from metrics to logs to traces in a single workflow
- **Anonymous access** — enabled for development, no login required

UIS includes pre-built dashboards:
- **Test Suite Dashboard** — service health and deployment status
- **sovdev-metrics** — application-level metrics
- **sovdev-verification** — telemetry pipeline verification

## Deploy

```bash
# Deploy all observability dependencies first
./uis deploy prometheus
./uis deploy loki
./uis deploy tempo
./uis deploy otel-collector

# Deploy Grafana
./uis deploy grafana
```

Or use the observability stack:
```bash
./uis stack install observability
```

## Verify

```bash
# Quick check
./uis verify grafana

# Manual check
kubectl get pods -n monitoring -l app.kubernetes.io/name=grafana

# Test the UI
curl -s -o /dev/null -w "%{http_code}" http://grafana.localhost
# Expected: 200
```

Access the dashboard at [http://grafana.localhost](http://grafana.localhost).

## Configuration

Grafana configuration is in `manifests/034-grafana-config.yaml`. Key settings:

| Setting | Value | Notes |
|---------|-------|-------|
| Port | `3000` | Web UI |
| Anonymous access | Enabled | No login required for development |
| Dashboard sidecar | Enabled | Auto-loads dashboards from ConfigMaps |
| Datasource sidecar | Enabled | Auto-configures Prometheus, Loki, Tempo |
| Self-metrics | Scraped | `prometheus.io/scrape` annotation on the Service — this cluster has no ServiceMonitor CRD (`urb-agents#2903` F5) |

### Key Files

| File | Purpose |
|------|---------|
| `manifests/034-grafana-config.yaml` | Helm values (datasources, sidecar, anonymous access) |
| `manifests/034-grafana-dashboards-*.yaml` | Dashboard ConfigMaps (auto-loaded by sidecar) |
| `ansible/playbooks/034-setup-grafana.yml` | Deployment playbook |
| `ansible/playbooks/034-remove-grafana.yml` | Removal playbook |

## Undeploy

```bash
./uis undeploy grafana
```

This only removes the Grafana frontend. Backend services (Prometheus, Loki, Tempo) continue collecting data.

## Troubleshooting

**Pod won't start:**
```bash
kubectl describe pod -n monitoring -l app.kubernetes.io/name=grafana
kubectl logs -n monitoring -l app.kubernetes.io/name=grafana
```

**Datasource shows "No data":**
Check that the backend service is running:
```bash
kubectl get pods -n monitoring
```

**Dashboard not appearing:**
The sidecar watches for ConfigMaps with label `grafana_dashboard: "1"`. Check:
```bash
kubectl get configmap -n monitoring -l grafana_dashboard=1
```

**`http://grafana.localhost` returns nothing:**
Check that the IngressRoute exists:
```bash
kubectl get ingressroute -n monitoring | grep grafana
```

**`rate()`/`irate()` panels are empty or spiky on every dashboard, even
though the Prometheus datasource itself works:** Grafana assumes a 15s
scrape interval unless told otherwise. If the real interval is longer (this
platform's own Prometheus scrapes at 1m), set `jsonData.timeInterval` on
the datasource to match (`manifests/034-grafana-config.yaml`,
`urb-agents#2903` finding F3) rather than widening every panel's own rate
window as a workaround.

**`./uis deploy grafana`'s post-deploy datasource/query validation fails,
even though Grafana itself is healthy:** the chart's admin-password secret
is only seeded at first install, not on every upgrade — if the live admin
password has since drifted from what the secret holds (e.g. changed by
hand, or the secret regenerated), that validation step fails on every
future redeploy until the live password and the secret are reconciled.
Known gap, not yet fixed (`urb-agents#2903`/`#2905`).

**A `prometheus.io/scrape`-annotated target shows `down` with "connection
refused", even though the pod is healthy and listening:** this cluster's
scrape job (`kubernetes-service-endpoints`) discovers targets via
Kubernetes `endpointslice`, which hands Prometheus the **pod's** IP
directly — the `prometheus.io/port` annotation is applied straight to that
address, bypassing the Service's own port mapping entirely. Grafana's own
chart maps Service port `80` to container port `3000`
(`targetPort: 3000`); going through the Service that translation happens
automatically, but a direct pod-IP connection on `80` has nothing
listening there — Grafana itself only listens on `3000`. The annotation
must always name the container's real listening port, not the Service's
(`urb-agents#2903` finding F5, caught after the first attempt used `80`).

## Learn More

- [Official Grafana documentation](https://grafana.com/docs/grafana/latest/)
- [Prometheus metrics](./prometheus.md)
- [Loki logs](./loki.md)
- [Tempo traces](./tempo.md)
