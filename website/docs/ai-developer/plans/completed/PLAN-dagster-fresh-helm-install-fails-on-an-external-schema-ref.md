---
schema: urb-plan/1
kind: plan
ref: dagster-fresh-helm-install-fails-on-an-external-schema-ref
status: completed
owner: tor-agent
created: 2026-12-22
work_items: [2874]
started: 2026-12-22
completed: 2026-12-23
---

# dagster: fresh Helm install fails on an external schema $ref Helm 3.22 won't resolve

One line: bump the pinned Dagster Helm chart past the release that removed an external
schema `$ref` Helm 3.22.2+ refuses to resolve, so a fresh `./uis deploy dagster` works again.

## What is wrong or wanted

ops hit this standing up Atlas's backend on `frigg-k3s` (production) for the first time
(`urb-agents#2874`, unrelated to the Enonic Content Studio work on `#2809`): `uis deploy
dagster` fails on a **fresh install** at the Helm upgrade step with "external schema $ref
resolution is not supported" against a `yannh/kubernetes-json-schema` URL.

Root cause: the pinned chart, `1.13.25`, has its own `values.schema.json` reference
Kubernetes field definitions via 17 external `https://` `$ref`s, in both the `dagster` and
`dagster-user-deployments` subcharts. Helm 3.22.2 (confirmed in `uis-provision-host`)
deliberately stopped resolving any `http(s)`/`file` `$ref` during values-schema validation —
a security hardening, not a bug, and not specific to this chart version, cluster, or today's
deploy. No flag opts back into the old behavior for just this check (Helm does have
`--skip-schema-validation`, but Terje's call was to fix this for real rather than bypass
validation live on production).

## Phase 1

- [x] 1.1 Confirm the root cause is the Helm 3.22.2 hardening, not a connectivity/cache issue
      (ops already did: the URL itself is reachable, `helm repo update` ran clean).
- [x] 1.2 Find whether upstream already fixed this. Found commit `f483c0471` ("[helm] Inline
      Kubernetes definitions into values.schema.json", 2026-12-17) and confirmed chart
      `1.13.35` (released 2026-12-18) is the first release carrying it — downloaded both
      schema files directly and diffed: `1.13.25` has 17 external `$ref`s, `1.13.35` has zero,
      in both charts.
- [x] 1.3 Check the bump doesn't break anything else: every top-level values key this repo's
      `360-dagster-config.yaml` overrides is still present in `1.13.35`'s schema, and the
      `Concurrency`/`tagConcurrencyLimits` shape a comment in `360-setup-dagster.yml` depends
      on is byte-identical across `1.13.19`/`1.13.25`/`1.13.35`. Confirmed a same-major
      (`1.13.x`) patch bump stays inside Dagster's own documented gRPC compatibility guarantee
      for a tenant code-location's pinned `dagster~=X.Y` (scoped to major version only).
- [x] 1.4 Ship the bump: `dagster_chart_version` `1.13.25` -> `1.13.35`
      (`ansible/playbooks/360-setup-dagster.yml`), a matching Troubleshooting entry in
      `website/docs/services/analytics/dagster.md`, `version.txt` -> `1.6.272`. Existing
      dagster static tests re-run clean (tag-concurrency 7/7, pool-ceiling 7/7,
      config-comments-match-upstream 28/28), full static suite 195/195, no-internal-detail
      7/7, docs build clean. Shipped as PR #687
      (`fix/dagster-chart-version-external-schema-ref`, off `main`, separate from the Enonic
      branch). CI green.
- [x] 1.5 ops to pull PR #687 and retry the fresh `./uis deploy dagster` on `frigg-k3s`
      production that was blocked, confirming it completes past the schema-validation step.

### Confirmed in production (2026-12-23): fix is correct, task closed

ops pulled PR #687, `./uis build`, retried the fresh `./uis deploy dagster` on `frigg-k3s`
production (`urb-agents#2874`): Helm got past the schema-validation step cleanly — chart
`1.13.35` resolves with zero external `$ref`s, exactly as predicted.

One unrelated thing surfaced after that, not something this fix needed to account for:
`atlas-dagster-user-deployments-atlas-data` hit `CreateContainerConfigError` on a missing
secret (`atlas-database-db`) — the `atlas-data` code location's own direct DB-connection
secret, a separate prerequisite from both the chart's own metadata secret and postgrest's.
ops created it by hand matching `frigg-k3s-test`'s equivalent and restarted the deployment.
Not a chart-version issue; no action needed here.

Final state, verified end-to-end by ops: `uis verify dagster` all PASS — webserver GraphQL
API, 23 metadata tables, fresh daemon heartbeat, 1 code location loaded (not just
registered), image digests matching, handle fresh. Dagster has been running real scheduled
pipelines against production since. ops closed `urb-agents#2874` `completed`.
`version.txt` → `1.6.273` carries this plan's closure.

## Acceptance Criteria

- [x] A fresh `./uis deploy dagster` completes on `frigg-k3s` production without the
      schema-validation error, confirmed by ops.
- [x] No bypass flag (`--skip-schema-validation`, `--disable-openapi-validation`) is used in
      the shipped fix — the chart itself no longer has the problem. 

## How it ended

completed
