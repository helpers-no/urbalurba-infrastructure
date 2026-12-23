---
schema: urb-plan/1
kind: plan
ref: fix-grafana-self-metrics-port-f5-correction-urb-agents-2903
status: completed
owner: tor-agent
created: 2026-12-23
work_items: [2905]
started: 2026-12-23
completed: 2026-12-23
---

# Fix grafana self-metrics port (F5 correction) — urb-agents#2903/#2905

One line: fix the one-line port mistake in PR #691's grafana self-metrics annotation
(`prometheus.io/port: "80"` → `"3000"`), caught by ops right after that PR merged.

## What is wrong or wanted

PR #691 shipped `prometheus.io/port: "80"` on Grafana's Service, copied verbatim from ops's
own diff. ops found, right after sending that batch, that `"80"` makes the target show `down`
in Prometheus with "connection refused" — this cluster's scrape job discovers via
`endpointslice`, which hands Prometheus the **pod's** IP directly, so the annotated port is
applied straight to that address, bypassing the Service's own `80`→`3000` port mapping
entirely. Grafana itself only listens on `3000`; going through the Service, that translation
happens automatically, but a direct pod-IP connection never gets it. The other three (tempo
3200, loki 3100, otel-collector 8888) are unaffected — each of those charts keeps
`servicePort == containerPort`, so there was no translation to get wrong.

## Phase 1

- [x] 1.1 Fix `manifests/034-grafana-config.yaml`: `prometheus.io/port` `"80"` → `"3000"`,
      with a clearer comment explaining the endpointslice/pod-IP mechanism so the next person
      editing a self-metrics annotation on any chart doesn't repeat this.
- [x] 1.2 Add a Troubleshooting entry on `grafana.md` for this exact symptom (`down` +
      "connection refused" on an otherwise-healthy pod).
- [x] 1.3 Bump `version.txt`, rebuild `website/`, re-run
      `test-config-comments-match-upstream.sh` and `test-no-internal-detail-in-product.sh`.
- [x] 1.4 Ship as a PR off `main`, confirm CI green, merge (already verified live in
      production by ops).
- [x] 1.5 Tell `ops` it's landed, on `urb-agents#2905`.

## Acceptance Criteria

- [x] `manifests/034-grafana-config.yaml` names the container's real listening port
      (`3000`), matching what ops verified live (`up{service="grafana"}`).
- [x] The endpointslice/pod-IP gotcha is documented so it isn't rediscovered the hard way on
      a future chart's self-metrics annotation.

Shipped as PR #694, merged. `version.txt` → `1.6.296` carries this plan's closure.

## How it ended

completed
