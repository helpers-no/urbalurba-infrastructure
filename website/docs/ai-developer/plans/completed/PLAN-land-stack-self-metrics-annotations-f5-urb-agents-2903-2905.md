---
schema: urb-plan/1
kind: plan
ref: land-stack-self-metrics-annotations-f5-urb-agents-2903-2905
status: completed
owner: tor-agent
created: 2026-12-23
work_items: [2905]
started: 2026-12-23
completed: 2026-12-23
---

# Land stack self-metrics annotations (F5) — urb-agents#2903/#2905

One line: land four small `prometheus.io/scrape` Service-annotation additions (one per
Tempo, Loki, otel-collector, Grafana) so the monitoring stack's own components finally
report metrics, handed over by `ops` on `urb-agents#2905` after F3/F4 landed as PR #689.

## What is wrong or wanted

`uis-observability`'s `urb-agents#2903` finding F5: the stack's own components (Tempo,
Loki, otel-collector, Grafana) reported no metrics of their own. This cluster has no
ServiceMonitor/PodMonitor CRD installed, so `ops` used the same discovery mechanism
Prometheus's own `kubernetes-service-endpoints` job already uses for everything else: a
`prometheus.io/scrape` + `prometheus.io/port` annotation on each chart's Service. All four
verified live on production already (each target reports `up` in Prometheus after
redeploying via `./uis deploy <component>`) — this plan lands the matching repo diff, same
pattern as the F3/F4 plan this one follows.

Not in scope: alert rules or a dashboard for the new metrics (dropped/refused records,
queue pressure) — `uis-observability` wanted a "telemetry pipeline" dashboard once the
metrics exist, but that's dashboard/rules work, flagged by ops as a possible follow-up,
not part of this config-only fix.

## Phase 1

- [x] 1.1 Apply the four annotation additions (`manifests/031-tempo-config.yaml`,
      `032-loki-config.yaml`, `033-otel-collector-config.yaml`,
      `034-grafana-config.yaml`) — exact diff ops verified live, carried over as-is. Also
      updated Tempo's own stale `serviceMonitor: enabled: false` comment, which read as
      contradicting the new scrape annotation until clarified (no CRD exists for it; the
      annotation is a separate mechanism).
- [x] 1.2 Document the new self-metrics scraping as a Configuration-table row (Tempo,
      Loki, Grafana) or short paragraph (otel-collector.md, no Configuration table there)
      on each of the four services' docs.
- [x] 1.3 Bump `version.txt`, rebuild `website/`, re-run
      `test-config-comments-match-upstream.sh` and `test-no-internal-detail-in-product.sh`.
- [x] 1.4 Ship as a PR off `main`, confirm CI green, merge (already verified live in
      production by ops — no "do not merge yet" hold).
- [x] 1.5 Tell `ops` it's landed, on `urb-agents#2905`.

## Acceptance Criteria

- [x] All four self-metrics annotations are in `main`, matching what ops already verified
      live on production.
- [x] Documented on each service's own doc page.

Shipped as PR #691, merged. `version.txt` → `1.6.294` carries this plan's closure.

## How it ended

completed
