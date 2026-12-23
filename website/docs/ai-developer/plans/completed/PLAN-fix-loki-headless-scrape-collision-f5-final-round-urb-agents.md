---
schema: urb-plan/1
kind: plan
ref: fix-loki-headless-scrape-collision-f5-final-round-urb-agents
status: completed
owner: tor-agent
created: 2026-12-23
work_items: [2905]
started: 2026-12-23
completed: 2026-12-23
---

# Fix loki-headless scrape collision (F5, final round) — urb-agents#2903/#2905

One line: fix the last standing-down target from F5 — `loki-headless` and its sibling-pod
collision — found and verified live by ops, landed by tor-agent. Third and final round on
this one finding.

## What is wrong or wanted

Round 1 of F5 (PR #691) put `prometheus.io/scrape` on `loki`'s top-level `serviceAnnotations`,
which the chart applies to every Service it creates (main, headless, canary, gateway) with no
values key to separate them — 6 spurious `down` targets. Round 2 (PR #694, actually a
different service — grafana's port) didn't touch this. ops then root-caused it properly by
reading the chart source directly (`templates/single-binary/service-headless.yaml`):
`loki-headless`'s annotations render from the exact same `.Values.loki.serviceAnnotations` as
the main `loki` Service, AND its selector (`app.kubernetes.io/name: loki`,
`app.kubernetes.io/instance: loki`) also matches `loki-canary`/`loki-gateway` pods from the
same release — so even scoping the annotation to just the real `loki` Service (not attempted
yet at this point) wouldn't be enough on its own, because `loki-headless` catches those sibling
pods under its own selector regardless.

No values key exists inside the chart to fix this. Fixed on two sides together, confirmed live
by ops (`/api/v1/targets`: zero down targets, not just loki's):
1. Scope the self-metrics annotation to the real `loki` Service only —
   `singleBinary.service.annotations` instead of the chart-wide `loki.serviceAnnotations`
   (`manifests/032-loki-config.yaml`).
2. Drop `loki-headless` from Prometheus's own `kubernetes-service-endpoints` job via
   `server.scrapeConfigs.<job>.post_relabel_configs`, since its selector still catches
   `loki-canary`/`loki-gateway` regardless of (1) (`manifests/030-prometheus-config.yaml`).

## Phase 1

- [x] 1.1 Apply both fixes, exact diff ops verified live, carried over as-is.
- [x] 1.2 Document the scoped-relabel-drop pattern on `prometheus.md` Troubleshooting, so a
      future chart-annotation collision has a documented fix shape to reach for instead of
      being re-diagnosed from scratch.
- [x] 1.3 Bump `version.txt`, rebuild `website/`, re-run
      `test-config-comments-match-upstream.sh` and `test-no-internal-detail-in-product.sh`.
- [x] 1.4 Ship as a PR off `main`, confirm CI green, merge (already verified live in
      production by ops).
- [x] 1.5 Tell `ops` it's landed, on `urb-agents#2905`.

## Acceptance Criteria

- [x] `manifests/032-loki-config.yaml` and `manifests/030-prometheus-config.yaml` match what
      ops verified live (zero down targets across the whole monitoring stack).
- [x] The scoped-relabel-drop pattern is documented for reuse on a future collision.

Shipped as PR #696, merged. `version.txt` → `1.6.298` carries this plan's closure.

## How it ended

completed
