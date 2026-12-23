---
schema: urb-plan/1
kind: plan
ref: land-2-prod-monitoring-config-fixes-otel-verbosity-grafana
status: completed
owner: tor-agent
created: 2026-12-23
work_items: [2905]
started: 2026-12-23
completed: 2026-12-23
---

# Land 2 prod monitoring config fixes (otel verbosity, grafana datasource interval) — urb-agents#2903 F3/F4

One line: land two small, already-production-verified config fixes from `urb-agents#2903`
(findings F3/F4) into the product repo, handed over by `ops` on `urb-agents#2905`.

## What is wrong or wanted

`uis-observability` reviewed the production monitoring stack (`urb-agents#2903`) and found,
among five issues, two one-liner config problems. `ops` fixed and verified both live on
production via a local checkout, then handed the diff to `tor-agent` (`urb-agents#2905`)
to land in the repo rather than pushing directly, since this repo's maintenance is tor-agent's.

1. **otel-collector's `debug` exporter at `verbosity: detailed`** was shipping ~645 MiB/day
   into Loki (~2/3 of Loki's total volume), including ~110k false "error" lines/day — the
   exporter's own full-record dump, not real errors.
2. **Grafana's Prometheus datasource had no `jsonData.timeInterval` set**, so Grafana assumed
   its own default (15s) instead of the real scrape interval (1m), making every `rate()`/
   `irate()` panel in every dashboard come out empty or spiky.

Both fixes are config one-liners (plus a `jsonData.timeInterval` nested key), already live on
production — this plan's job is making the repo match what's already deployed, not deploying
anything new.

## Phase 1

- [x] 1.1 Apply both config changes: `manifests/033-otel-collector-config.yaml` (`verbosity`
      `detailed` → `basic`) and `manifests/034-grafana-config.yaml` (add
      `jsonData.timeInterval: "1m"` to the Prometheus datasource) — exact diff ops verified
      live, carried over as-is.
- [x] 1.2 Document both as Troubleshooting entries on the relevant service docs
      (`otel-collector.md`, `grafana.md`), plus the separate admin-password-drift gap ops
      flagged (not fixed here, documented as a known gap).
- [x] 1.3 Bump `version.txt`, rebuild `website/`, re-run the relevant static tests
      (`test-config-comments-match-upstream.sh`, `test-otel-collector-bearer-auth.sh`,
      `test-no-internal-detail-in-product.sh`).
- [x] 1.4 Ship as a PR off `main`, confirm CI green, merge (both changes already verified
      live in production by ops — no "do not merge yet" hold on this one).
- [x] 1.5 Tell `ops` it's landed, on `urb-agents#2905`.

## Acceptance Criteria

- [x] Both config fixes are in `main`, matching what ops already verified live on production.
- [x] Both documented as Troubleshooting entries so a future reader hits the doc, not a
      re-diagnosis.

Shipped as PR #689, merged. `version.txt` → `1.6.292` carries this plan's closure.

## How it ended

completed
