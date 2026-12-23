---
title: OpenTelemetry Collector
sidebar_label: OpenTelemetry Collector
---

# OpenTelemetry Collector

Telemetry data collection and processing

| | |
|---|---|
| **Category** | Observability |
| **Deploy** | `./uis deploy otel-collector` |
| **Undeploy** | `./uis undeploy otel-collector` |
| **Depends on** | prometheus, loki, tempo |
| **Required by** | grafana |
| **Helm chart** | `open-telemetry/opentelemetry-collector` (unpinned) |
| **Default namespace** | `monitoring` |

## What It Does

The OpenTelemetry Collector offers a vendor-agnostic implementation to receive, process, and export telemetry data. It removes the need to run multiple agents/collectors.

## Deploy

```bash
# Prerequisites — deploy dependencies first
./uis deploy prometheus
./uis deploy loki
./uis deploy tempo

# Deploy OpenTelemetry Collector
./uis deploy otel-collector
```

## Verify

```bash
# Quick check
./uis verify otel-collector

# Manual check
kubectl get pods -n monitoring -l app.kubernetes.io/name=opentelemetry-collector
```

## Configuration

<!-- MANUAL: Service-specific configuration details -->
_No configuration documentation yet. Edit this section to add details about OpenTelemetry Collector settings, secrets, and customization options._

**Self-metrics**: the collector's own `otelcol_*` metrics (port `8888`) are scraped via a
`prometheus.io/scrape` annotation on the Service, not a ServiceMonitor CRD — this cluster
doesn't have that CRD installed (`urb-agents#2903` F5).

### Optional: bearer-token auth on the OTLP receivers

(`urb-agents#2420`): `033-setup-otel-collector.yml` also accepts an opt-in bearer-token
auth option on the OTLP receivers (grpc `:4317` and http `:4318`), off by default — same
opt-in-overlay shape as [Loki's Garage backend](loki.md#storage). There is no `uis deploy
otel-collector --auth` flag; this is a raw playbook invocation, the same pattern this
repository already uses for a service's own one-off parameter before a CLI surface is
justified:

```bash
ansible-playbook ansible/playbooks/033-setup-otel-collector.yml \
  -e target_host=<host> -e otel_auth_token_secret=<secret-name>
```

`otel_auth_token_secret` names an **existing** Kubernetes Secret in the `monitoring`
namespace, at key `token` by default (`otel_auth_token_secret_key` to use another key) —
this playbook reads it, it does not provision it. Provision it however fits the cluster
(an `ExternalSecret` from a secret store, or by hand); the playbook fails clearly if the
named Secret isn't there. Only the Secret's **name** reaches the Helm overlay this
playbook writes — the token's actual value never leaves Kubernetes, and this playbook
reads it only to carry it into its own existing end-to-end checks (so turning auth on
doesn't make `uis deploy otel-collector` fail its own pipeline validation). Once on,
every OTLP client (every fleet agent sending Claude Code telemetry, for example) must
present `Authorization: Bearer <token>` or get `401`.

## Undeploy

```bash
./uis undeploy otel-collector
```

## Troubleshooting

**Loki volume dominated by `otelcol` debug-exporter logs, with a wave of
false `error`-level lines.** The `debug` exporter's `verbosity: detailed`
setting dumps the full body of every record it sees, not just real errors —
on production this was ~645 MiB/day into Loki (roughly two thirds of Loki's
total volume) with ~110k false "error" lines/day. Set `verbosity: basic`
(`manifests/033-otel-collector-config.yaml`) instead — it still surfaces
real pipeline problems without the per-record dump (`urb-agents#2903`
finding F4).

## Learn More

- [Official OpenTelemetry Collector documentation](https://opentelemetry.io)
