---
schema: urb-plan/1
kind: investigation
ref: nais-since-2026-08-15-what-has-changed-and-how-does-uis
status: backlog
owner: tor-agent
created: 2026-12-29
stage: notes
stage_since: 2026-12-29
---

# NAIS since 2026-08-15: what has changed, and how does UIS compare today

What has NAIS changed since [ANALYSIS-nais-uis](./ANALYSIS-nais-uis.md) (2026-08-15), and how does UIS compare with it today?

**Raised:** the UIS owner, 2026-12-29: "reopen the NAIS investigation and compare with their updates and what we today have in UIS".

## Questions so far

- **[Q1]** What has NAIS changed since 2026-08-15, and do the old analysis's claims about it still hold?
- **[Q2]** Which of the old analysis's 13 ideas has UIS done since?
- **[Q3]** What should be worked on first? (a) the two small gaps: validate secrets on deploy (2) and block `/metrics`-type paths at the edge (8); (b) default-deny NetworkPolicy (3); (c) per-workload secrets (1); (d) nothing yet. Recommendation: (a).

## Notes

### 2026-12-29 — the UIS side, at `0977a7e0` (read in the code; nothing run on a cluster)

| # | Idea | Status | Evidence |
|--|--|--|--|
| 1 | Per-workload named secrets | Not done | `urbalurba-secrets` throughout `00-master-secrets.yml.template`; ESO/OpenBao store exists (`027-setup-bao.yml`), no service consumer found in `manifests/` |
| 2 | Validate secrets on `uis deploy` | Not done | `ensure_secrets_applied` (`first-run.sh`) generates without calling `validate_secrets` |
| 3 | Default-deny NetworkPolicy | Not done | no `kind: NetworkPolicy` found (control: `kind: IngressRoute` matches) |
| 4 | Finish or retract `SCRIPT_CONFIGURABLE` | Done | two services true, both with handlers; guarded by `test-configurable-has-a-handler.sh` |
| 5 | Platform sets `OTEL_*` for apps | Not done | no such variables or `kind: Instrumentation` found |
| 6 | `uis deploy --dry-run` | Not done | `template install --dry-run` exists, `cmd_deploy` has none |
| 7 | Alerts ship with the service, `runbook_url` | Partly | central rules in `030-prometheus-config.yaml`; no `runbook_url` |
| 8 | Block `/metrics` etc. on exposed routes | Not done | no such path matcher found |
| 9 | Rollout status back to developer | Partly | `argocd-register-app.yml` waits at registration only |
| 10 | Utilisation vs request dashboard | Not done | no `kube_pod_container_resource_requests` found |
| 11 | Platform-minted vs operator secrets | Partly | `managed-by=uis` label on configure-created secrets only |
| 12 | Per-environment variables in `.uis.extend/` | Not done (less sure) | none found; templates have install-time `--param` |
| 13 | UIS `Application` manifest | Partly | templates declare `requires`/`exports`; not a workload spec |

Claims in the old analysis that are now outdated (read in the code): cert-manager is now a service; Epinio gives source-to-URL deploys without kubeconfig.

Added since 2026-08-15 and relevant: Epinio, cert-manager, multi-surface application templates, in-cluster Forgejo and runner, GitHub ARC runners, ESO/OpenBao, Garage, opt-in OTLP auth, a single product version.

### 2026-12-29 — the NAIS side, 2026-08-15 to today (public sources; a sample, not a release audit)

"Read" = page read; "summary" = a tool's summary of the page; "commit" = commit title only.

- New deploy path: `nais apply` and a new manifest format sent to the Nais API, used first for Valkey and OpenSearch, which can no longer be created with `kubectl`. Old manifests still work. (summary, [log 09-21](https://nais.io/log/#2026-09-21-nye-mater-a-sette-opp-og-deploye-applikasjoner-i-nais))
- Handlebars templating and `VARS` files deprecated in favour of per-environment mixin files. (read, [templating](https://github.com/nais/doc/blob/main/docs/build/how-to/templating.md))
- Nais Postgres in preview: its own resource, PostgreSQL 18, point-in-time recovery, recommended for new services. (summary, [log 10-22](https://nais.io/log/#2026-10-22-nais-postgres-er-na-tilgjengelig-i-preview))
- Vulnerability scanning moved from Dependency-Track to Trivy. (summary, [log 12-10](https://nais.io/log/#2026-12-10-mer-presise-sarbarheter-i-nais))
- Nais APM with a browser SDK, pre-1.0. (read, [docs](https://github.com/nais/doc/tree/main/docs/observability/apm), [nais/apm](https://github.com/nais/apm))
- AI-agent support: an MCP server in the CLI (read; date added unknown), `llms.txt` (commit), [nais/pilot](https://github.com/nais/pilot).
- New OAuth server, [nais/sts](https://github.com/nais/sts). That it replaces tokendings is inferred.
- NAIS is used by organisations beyond NAV (commits, slide titles). That this is its direction is inferred.

### 2026-12-29 — the 13 ideas, both sides together

- Still valid as NAIS practice: 1, 3, 5, 6 (`nais apply --dry-run`), 8, 9, 10, 13.
- Idea 2: `nais validate` checks manifest shape; nothing found that checks secret values, so this rests on UIS's own defect.
- Idea 7: NAIS marks `runbook_url` optional. Requiring it would be a UIS choice, not something taken from NAIS.
- Idea 11: the two secret categories hold; the `ownerReferences` detail was not re-checked.
- Idea 12: the NAIS mechanism it was modelled on is deprecated. If done, mixin-style merge is the current model.
- Idea 13: NAIS is moving to one resource per manifest, with databases separate from apps. UIS's templates and `configure` already separate the two (inferred comparison).

## Not known yet

- NAIS: auth/Texas, ingress internals and secret rotation claims were not re-checked; the slide decks could not be read.
- Whether any of the UIS findings behave as read when run on a cluster.
