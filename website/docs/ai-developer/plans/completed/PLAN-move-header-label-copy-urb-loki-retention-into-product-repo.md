---
schema: urb-plan/1
kind: plan
ref: move-header-label-copy-urb-loki-retention-into-product-repo
status: completed
owner: tor-agent
created: 2026-12-24
work_items: [2921]
started: 2026-12-24
completed: 2026-12-24
---

# Move header-label-copy + urb Loki retention into product repo (regressed by F5 redeploy, #2920)

Two prod-only settings existed only as hand-applied Helm overlay files on the home repo
side, never in this repo; the F5 redeploys on `#2905` silently stripped both back off
because the playbooks didn't know they existed. Give both a real opt-in extra var here.

## What is wrong or wanted

`otel-collector-header-labels.yaml` and `loki-urb-retention.yaml`
(`platform/ansible/overrides/` in the home repo) were applied by hand, documented in
their own headers as "re-apply after any reinstall" — exactly what a plain
`./uis deploy otel-collector` / `./uis deploy loki` doesn't do. `033-setup-otel-collector.yml`
already has a proven shape for this (`otel_auth_token_secret`, `#2416`/`#2420`); so does
`032-setup-loki.yml` (`loki_storage_backend`, `#2401`). Follow the same shape for both:

1. otel-collector: opt-in `otel_header_labels=true` writes a second Helm overlay adding
   `resource/urb-headers` (copies `x-urb-agent`/`subscription`/`machine`/`fleet`/
   `harness-name` request headers into resource attributes, insert-only) + `include_metadata:
   true` on both OTLP receivers. Off by default — today's shipped pipelines are unchanged.
2. loki: opt-in `loki_urb_retention_days=N` writes a second Helm overlay adding a
   `retention_stream` entry keeping `{service_name="urb"}` for N days, while the global
   `retention_period` (24h) still applies to everything else. Off (`0`) by default.

Point 2 of the originating task (`otel_auth_token_secret` not being sticky across redeploys)
already has a mechanism — documented as a Troubleshooting/Configuration note, not a new var.

## Phase 1

- [x] 1.1 `033-setup-otel-collector.yml`: add `otel_header_labels` opt-in var + overlay-write
      task + conditional `-f` on the Helm install, same shape as `otel_auth_token_secret`.
- [x] 1.2 `032-setup-loki.yml`: add `loki_urb_retention_days` opt-in var + overlay-write task
      + conditional `-f` on the Helm install, same shape as `loki_storage_backend`.
- [x] 1.3 Document both opt-in vars (and the auth-not-sticky note) on `otel-collector.md` and
      `loki.md`.
- [x] 1.4 Bump `version.txt` (PATCH) in the same PR.

## Acceptance Criteria

- [x] Default behaviour (both vars unset) is byte-for-byte what ships today — neither
      overlay file is written, neither `-f` flag is added, confirmed by Jinja-rendering the
      off-case of both new conditionals standalone.
- [x] `ansible-playbook --syntax-check` passes on both edited playbooks.
- [x] `test-no-internal-detail-in-product.sh` passes (7/7).
- [x] `website/` builds clean with the new docs sections.

## How it ended

Shipped as PR #698, merged. version.txt → 1.6.300 carries this plan's closure.
