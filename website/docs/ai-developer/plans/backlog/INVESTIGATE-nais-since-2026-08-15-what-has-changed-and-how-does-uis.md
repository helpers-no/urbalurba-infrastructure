---
schema: urb-plan/1
kind: investigation
ref: nais-since-2026-08-15-what-has-changed-and-how-does-uis
status: backlog
owner: tor-agent
created: 2026-12-29
stage: rewritten
stage_since: 2026-12-29
---

# NAIS and UIS: how they compare today

**Raised:** the UIS owner, 2026-12-29: reopen the NAIS investigation and compare their updates with what UIS has today.

**In short:** NAIS is a platform for running your own *applications*. UIS is a platform for running ready-made *services* that applications use. NAIS is stronger at the developer's experience of shipping an app and at security defaults. UIS is stronger at running anywhere without a cloud account, with a broad set of installable services.

This updates [ANALYSIS-nais-uis](./ANALYSIS-nais-uis.md) (2026-08-15). UIS was read in the code at `0977a7e0`; nothing was run on a cluster. NAIS was read in public sources, and not every claim was re-read.

## Comparison

| Area | NAIS | UIS today |
|--|--|--|
| Where it runs | Google Cloud | Laptop or your own servers |
| Deploying your own app | One short file; the platform creates the rest | Kubernetes files for ArgoCD, or Epinio from source |
| Databases | Managed, requested in a file; own Postgres in preview | Installed on the cluster; `uis configure` for PostgreSQL and PostgREST |
| Secrets | Named secrets per app | One shared secret name |
| Network security | Blocked by default; apps declare who may talk to them | No network rules |
| Monitoring | Automatic instrumentation and Nais APM | Grafana, Prometheus, Loki, Tempo; apps instrumented by hand |
| Alerts | Teams define their own | A central set shipped with the platform |
| App status | Web console and `nais app status` | ArgoCD and Grafana |
| AI services | Not compared | Ollama, OpenWebUI, LiteLLM |
| Running without the cloud | No | Yes |

## What NAIS changed since 2026-08-15

"Read" means the page was read; "summary" means a tool's summary of it; "commit" means a commit title only. A sample, not a release audit.

- New deploy path: `nais apply` and a new manifest format sent to the Nais API, used first for Valkey and OpenSearch, which can no longer be created with `kubectl`. Old manifests still work. (summary, [log 09-21](https://nais.io/log/#2026-09-21-nye-mater-a-sette-opp-og-deploye-applikasjoner-i-nais))
- Handlebars templating and `VARS` files deprecated in favour of per-environment mixin files. (read, [templating](https://github.com/nais/doc/blob/main/docs/build/how-to/templating.md))
- Nais Postgres in preview: its own resource, PostgreSQL 18, point-in-time recovery, recommended for new services. (summary, [log 10-22](https://nais.io/log/#2026-10-22-nais-postgres-er-na-tilgjengelig-i-preview))
- Vulnerability scanning moved from Dependency-Track to Trivy. (summary, [log 12-10](https://nais.io/log/#2026-12-10-mer-presise-sarbarheter-i-nais))
- Nais APM with a browser SDK, pre-1.0. (read, [docs](https://github.com/nais/doc/tree/main/docs/observability/apm), [nais/apm](https://github.com/nais/apm))
- AI-agent support: an MCP server in the CLI (read; date added unknown), `llms.txt` (commit), [nais/pilot](https://github.com/nais/pilot).
- New OAuth server, [nais/sts](https://github.com/nais/sts). That it replaces tokendings is inferred.
- NAIS is used by organisations beyond NAV (commits, slide titles). That this is its direction is inferred.

## The August analysis's 13 ideas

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

- Idea 2: nothing in NAIS was found that checks secret values, so this rests on UIS's own defect.
- Idea 7: NAIS marks `runbook_url` optional. Requiring it would be a UIS choice.
- Idea 11: the `ownerReferences` detail was not re-checked.
- Idea 12: the NAIS mechanism it was modelled on is deprecated; per-environment mixin files replaced it.
- Idea 13: NAIS is moving to one resource per manifest, with databases separate from apps. UIS templates and `configure` already separate them (inferred).

Outdated in the old analysis: cert-manager is now a UIS service, and Epinio deploys from source without a kubeconfig. Also added since: multi-surface application templates, in-cluster Forgejo and runner, GitHub ARC runners, ESO and OpenBao, Garage, opt-in OTLP auth.

## Open question

**[Q3]** What should be worked on first? Not decided (asked 2026-12-29, answer: not sure).

- (a) validate secrets on deploy, and block `/metrics`-type paths on exposed routes (ideas 2 and 8)
- (b) default-deny network rules (idea 3)
- (c) separate secrets per application (idea 1)
- (d) nothing yet

It depends mostly on whether apps on UIS will soon be reachable from the internet or run by people who are not fully trusted. If so, (a) then (b); if not, (c) saves the most daily work. Recommendation while that is unknown: (a).

## Not known

- Whether the UIS findings behave as read when run on a cluster.
- NAIS authentication, ingress internals and secret rotation were not re-checked; the slide decks could not be read.
