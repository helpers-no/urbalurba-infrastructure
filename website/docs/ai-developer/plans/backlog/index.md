---
# ⚠️ GENERATED FILE - DO NOT EDIT BY HAND.
# Rewritten in full by provision-host/uis/manage/uis-docs-plan-indexes.sh, which
# GitHub Actions runs on merge. Anything you add here is silently deleted on the
# next run - a note added to active/index.md on 2026-08-30 survived four minutes.
# Prose about what is being worked on belongs in plans/backlog/1PRIORITY.md, which
# is not generated. To change what these pages SAY, edit the generator.
title: Backlog
sidebar_position: 1
---

# Backlog

Investigations and plans waiting for implementation, sorted by last updated date.

| Document | Goal | Updated |
|----------|------|---------|
| [Plan: Epinio's Dex connector against this platform's identity providers](PLAN-service-epinio-003-identity.md) | wire Epinio's own bundled Dex to up to three identity providers (GitHub, | 2026-10-30 |
| [github-runner: scale-to-zero and capacity-aware scheduling](INVESTIGATE-service-github-runner-scale-and-scheduling.md) | — | 2026-10-30 |
| [INVESTIGATE backlog — priority view](1PRIORITY.md) | — | 2026-10-30 |
| [Plan: Epinio's S3 backend is this platform's own Garage, not bundled SeaweedFS](PLAN-service-epinio-004-object-storage.md) | replace the Epinio chart's bundled SeaweedFS object store with this platform's | 2026-10-29 |
| [Investigate: Traefik's ClusterIP doesn't present the right certificate for a direct in-cluster strict-TLS connection](INVESTIGATE-system-traefik-incluster-sni.md) | figure out how an in-cluster workload reaches another `HostRegexp`-routed | 2026-10-29 |
| [Plan: a generic external route for a pushed Epinio app](PLAN-service-epinio-005-external-route.md) | give an Epinio-pushed application a tunnel-reachable external route. Epinio's | 2026-10-27 |
| [Investigate: generic monitoring + patch/image-currency tracking for pod-based UIS services](INVESTIGATE-system-pod-service-health-and-currency.md) | Decide whether/how UIS should have a generic mechanism, analogous to | 2026-10-26 |
| [Investigate: sitespeed.io for page-speed testing, user journeys, CI gating and monitoring](INVESTIGATE-service-sitespeedio.md) | answer whether sitespeed.io (engine: Browsertime) fits UIS for four related but | 2026-10-26 |
| [Investigate: Epinio Deploy Path for UIS](INVESTIGATE-service-epinio-deploy-path.md) | Decide how UIS itself (CLI surface, service layout, docs) should incorporate | 2026-10-26 |
| [Investigate: Registry cache — a UIS cluster cannot currently restart without the internet](INVESTIGATE-system-registry-cache.md) | Give UIS a pull-through registry cache so a cluster can restart, | 2026-10-20 |
| [Plan: Registry cache — provision the cache itself (zot, not registry:2)](PLAN-system-registry-cache-001-provision.md) | Provision a single zot instance as UIS's pull-through registry cache — the | 2026-10-05 |
| [Plan: this repository is public and names one installation's private network](PLAN-system-public-repo-internal-detail.md) | Decide what a public repository may say about the installation it was | 2026-10-05 |
| [INVESTIGATE: Platform Provisioning Layer](INVESTIGATE-system-platform-provisioning-layer.md) | — | 2026-10-05 |
| [Investigate: should a service bring its own availability probe, and can Uptime Kuma accept one?](INVESTIGATE-system-monitor-definitions-with-services.md) | Decide how the external watchdog's monitors get created and stay in | 2026-10-05 |
| [Investigate: migrate `hosts-to-be-deleted/*` to `platforms/*` (or formally retire)](INVESTIGATE-system-migrate-hosts-to-platforms.md) | — | 2026-10-05 |
| [Investigate: a context-aware fleet inventory, and what "patch" means once a service is a container](INVESTIGATE-system-fleet-inventory-and-patching.md) | Decide whether UIS should have a single inventory tool that reports | 2026-10-05 |
| [Investigate: Backup and scheduling — UIS deploys stateful services it cannot back up](INVESTIGATE-system-backup-and-scheduling.md) | Give UIS (a) a backup capability for the stateful services it deploys, | 2026-10-05 |
| [Investigate: an external watchdog — does Uptime Kuma overlap the observability stack?](INVESTIGATE-service-uptime-kuma.md) | Decide whether UIS needs an availability watchdog that runs *outside* | 2026-10-05 |
| [Investigate: SemaphoreUI as a UIS service](INVESTIGATE-service-semaphore.md) | Make [SemaphoreUI](https://semaphoreui.com) — a web UI and API for running | 2026-10-05 |
| [Investigate: OpenBao — deployable on a laptop, and the same interface in production](INVESTIGATE-service-openbao.md) | — | 2026-10-05 |
| [Investigate: Dagster Orchestration Platform for UIS](INVESTIGATE-service-dagster.md) | UIS today has no data-pipeline orchestrator. Applications that need to ingest, transform, and catalogue data have three options — each with drawbacks: | 2026-10-05 |
| [Plan: stop failed Ansible tasks printing the credentials in their command](PLAN-secrets-ansible-credentials-in-output.md) | — | 2026-10-01 |
| [Investigate: a live Loki (and possibly Tempo) instance stores data in MinIO, which UIS does not ship pointed there and cannot reinstall](INVESTIGATE-system-loki-tempo-minio-dependency.md) | — | 2026-10-01 |
| [Investigate: should UIS replace MinIO with Garage as its object store?](INVESTIGATE-service-minio-to-garage.md) | — | 2026-10-01 |
| [Plan: `uis undeploy <service> --purge`](PLAN-undeploy-purge-verb.md) | — | 2026-09-29 |
| [Investigate: a declarative `Provision`, applied by ArgoCD, for every UIS service](INVESTIGATE-provisioning-declaration.md) | — | 2026-09-29 |
| [Investigate: a merge to `main` that publishes no image, and says nothing](INVESTIGATE-merges-that-build-nothing.md) | — | 2026-09-29 |
| [PLAN — an application should declare the extensions it needs](PLAN-declared-postgres-extensions.md) | an application declares the PostgreSQL extensions it needs, and `uis configure postgresql` installs them — from an allowlist — so a rebuild reproduces them. | 2026-09-24 |
| [PLAN — a secret change must reach the running pod](PLAN-secret-version-propagation.md) | nine pod templates read `urbalurba-secrets` through a `secretKeyRef` and carry nothing that changes when that secret does. Give them the same treatment oauth2-proxy and PostgREST already have — or a better, single mechanism. | 2026-09-23 |
| [PLAN — an install should say when it left a schedule disarmed](PLAN-install-reports-disarmed-schedules.md) | — | 2026-09-23 |
| [PLAN — an API should point at its own documentation](PLAN-api-docs-link-header.md) | `uis` emits `Link: <docs>; rel="help"` on an application's API routes, from a value the application declares. | 2026-09-23 |
| [PLAN — two Postgres defaults, so they are always set](PLAN-postgres-observability-and-blast-radius.md) | two settings in the UIS PostgreSQL default, so that an installation has them without anyone remembering to apply them. | 2026-09-21 |
| [PLAN — a service is not public unless it says so](PLAN-service-exposure-opt-in.md) | Make public reachability a property a service **declares**, instead of a | 2026-09-19 |
| [PLAN — oauth2-proxy as a UIS service](PLAN-service-oauth2-proxy.md) | Ship `oauth2-proxy` as an ordinary UIS service — `uis enable | 2026-09-18 |
| [Investigate: exposure is a property of the tunnel, not of the service — and exactly one service has a login](INVESTIGATE-service-exposure-and-auth.md) | Decide how a UIS service becomes reachable from the internet, and what | 2026-09-18 |
| [Plan: a command that loads the data, and a command that reports on it](PLAN-cli-load-and-report-on-application-data.md) | — | 2026-09-14 |
| [Plan: one deliberate pass over the error paths](PLAN-system-error-paths-audit.md) | Every path that runs only when something has already failed is | 2026-09-12 |
| [Plan: the definition is pinned by digest, the code that runs is not](PLAN-dagster-code-location-digest.md) | `uis template install` must record, print, and — if the chart allows | 2026-09-12 |
| [Plan: `uis undeploy` exits 0 and keeps the data](PLAN-cli-undeploy-leaves-state.md) | after an undeploy, an operator must know exactly what still exists — | 2026-09-12 |
| [Plan: the install verifies the IngressRoute was created, not that it routes](PLAN-cli-ingress-verifies-creation-not-routing.md) | an install must not report a working URL for a route that cannot serve | 2026-09-12 |
| [Plan: `uis dagster run` launches duplicates silently](PLAN-cli-dagster-run-duplicate-guard.md) | launching a job that is already running must be a deliberate act, not | 2026-09-12 |
| [Plan: what UIS's workflows would need from a self-hosted runner, and why they should not move yet](PLAN-system-ci-self-hosted-runner-readiness.md) | If UIS's CI ever moves to self-hosted runners, the three properties | 2026-09-11 |
| [Plan: pin and verify the binaries the image installs](PLAN-system-pin-provisioned-binaries.md) | — | 2026-09-10 |
| [Plan: four dependency alerts on the docs site, and why bumping does not clear them](PLAN-docs-website-dependency-alerts.md) | The repository's open dependency alerts are either cleared or | 2026-09-10 |
| [Plan: an unmarked proxy and no StatefulSet is the one revert that warns nothing](PLAN-cli-unmarked-proxy-silent-overlay.md) | `uis deploy <svc>` cannot roll out an in-cluster workload on top of a | 2026-09-10 |
| [Plan: UIS assumes its Postgres Service is its own, and cannot tell if it is not](PLAN-cli-postgresql-target-tenancy.md) | UIS knows whether the Postgres server it is about to write to is a | 2026-09-10 |
| [Plan: "leaves the database alone" is not what a failed `init:` does](PLAN-cli-init-file-partial-apply.md) | When an `init:` fails part-way through on a database that already | 2026-09-10 |
| [Plan: `configure postgresql --purge`, or an honest refusal](PLAN-cli-configure-postgresql-purge.md) | A per-app database, its owning role, and the Secret written by | 2026-09-10 |
| [Plan: install an application from the catalogue, in one command](PLAN-templates-002-application-catalogue.md) | `./uis template install <application>` installs an application on any UIS | 2026-09-09 |
| [Monitor the components that are not in the cluster](PLAN-system-observability-004-external-targets.md) | The parts of a production install that live outside Kubernetes — the | 2026-09-09 |
| [Ship a dashboard with the service](PLAN-system-observability-003-service-dashboards.md) | `uis deploy <service>` on a cluster with Grafana yields a dashboard for | 2026-09-09 |
| [Baseline alert rules, and somewhere for them to go](PLAN-system-observability-002-alert-baseline.md) | `uis stack install observability` produces a platform that **tells you | 2026-09-09 |
| [Ship container logs to Loki](PLAN-system-observability-001-log-collection.md) | Logs from every pod are searchable in Grafana, automatically, so that | 2026-09-09 |
| [Ship the monitor pipeline as part of the service](PLAN-service-uptime-kuma-005-ship-the-pipeline.md) | `uis deploy uptime-kuma` gives a watchdog that is **already monitoring | 2026-09-09 |
| [Make the watchdog able to wake someone — and watch itself](PLAN-service-uptime-kuma-003-alerting.md) | An alert reaches a human away from home, and the watchdog's own death | 2026-09-09 |
| [Define what the watchdog watches](PLAN-service-uptime-kuma-002-monitors.md) | — | 2026-09-09 |
| [Deploy Uptime Kuma as an external watchdog](PLAN-service-uptime-kuma-001-deploy.md) | — | 2026-09-09 |
| [Plan: The Grafana deploy gate reports the stack, not the race](PLAN-service-grafana-deploy-gate-fix.md) | Make `uis deploy grafana` succeed deterministically on a healthy stack, | 2026-09-09 |
| [Plan: reject a valid `config:` key on the wrong service, at parse time](PLAN-templates-config-keys-per-service.md) | A template declaring a supported `config:` key on a service that does | 2026-09-08 |
| [One flaky third-party download fails the entire image build](PLAN-ci-third-party-download-fails-the-whole-image-build.md) | — | 2026-09-08 |
| [Investigate: install an application that spans several services, from one declaration](INVESTIGATE-templates-multi-surface-application.md) | Let one declaration install an application that needs *several* platform | 2026-09-08 |
| [Declare external dependencies as shim Services](PLAN-system-dependencies-shim-services.md) | Every dependency UIS has on something outside the cluster is declared | 2026-09-07 |
| [Ship neko as an optional add-on — the honest case for and against](PLAN-service-neko-001-optional-addon.md) | — | 2026-09-07 |
| [The launcher and the image are versioned independently, and nothing notices](INVESTIGATE-system-launcher-image-version-drift.md) | — | 2026-08-31 |
| [A workflow's `paths:` filter and what the job actually depends on drift apart, silently](INVESTIGATE-system-workflow-paths-filter-drift.md) | Decide how a workflow's declared `paths:` can be kept honest against what its job really | 2026-08-30 |
| [`uis deploy` reports one exit code for two different outcomes](INVESTIGATE-cli-deploy-revert-exit-code.md) | An operator or a script can tell "the topology change failed" apart from "the topology | 2026-08-30 |
| [Investigate: a green UIS test run must not depend on the development topology](INVESTIGATE-system-topology-coverage.md) | — | 2026-08-26 |
| [Remove playbooks tell operators to exec into a pod that may not exist](PLAN-docs-remove-playbooks-name-a-pod-that-may-not-exist.md) | — | 2026-08-25 |
| [`external-services` is undiscoverable — no user-facing documentation](PLAN-docs-external-services-has-no-user-facing-documentation.md) | — | 2026-08-25 |
| [Verify assertions cannot distinguish "could not ask" from "answered wrongly"](INVESTIGATE-system-assertions-cannot-distinguish-could-not-ask.md) | — | 2026-08-25 |
| [`PodNotReady` alerts forever on pods that have finished](PLAN-observability-podnotready-ignores-finished-pods.md) | — | 2026-08-24 |
| [Service-category taxonomy — mixed axes, and where orchestrators belong](INVESTIGATE-system-service-category-taxonomy.md) | — | 2026-08-24 |
| [How does an existing installation pick up a new service's secret keys?](INVESTIGATE-system-secrets-new-keys-on-existing-installs.md) | — | 2026-08-24 |
| [Fix: the provisioning rules teach the `kubectl run --rm -i` idiom that loses output](PLAN-docs-provisioning-unsafe-test-idiom.md) | Stop the platform's own rules document from recommending a test idiom | 2026-08-23 |
| [Plan: Registering a verify command is a three-place change](PLAN-cli-verify-registration-fix.md) | Make every registered verify playbook reachable from both invocation | 2026-08-23 |
| [`./uis docs` writes outside the repo and reports success](PLAN-cli-uis-docs-writes-outside-repo.md) | — | 2026-08-23 |
| [Fix: `configure postgrest` cannot tell "configured" from "was configured once"](PLAN-service-postgrest-configure-drift-detection.md) | A PostgREST instance whose database no longer carries its grants is | 2026-08-22 |
| [Review: bring Alloy in line with how other services are deployed and verified](PLAN-service-alloy-convention-review.md) | — | 2026-08-22 |
| [Investigate: Alloy and the OTel Collector — the consequences nobody scheduled](INVESTIGATE-system-observability-alloy-collector-overlap.md) | Act on the consequences the Alloy decision recorded and nobody followed | 2026-08-22 |
| [Fix: the provision-host ships a Kubernetes client 12 major versions too old](PLAN-system-k8s-client-version-pin.md) | The Ansible layer talks to the cluster with a client the collection | 2026-08-21 |
| [Fix: 16 of 24 Helm-based services take whatever the chart repo serves that day](PLAN-system-helm-chart-version-pinning.md) | Every `helm upgrade --install` in UIS names the chart version it was | 2026-08-21 |
| [Fix: 21 playbooks declare a variable named `namespace`, which Ansible reserves](PLAN-system-ansible-reserved-var-names.md) | No playbook shadows an Ansible reserved name. | 2026-08-21 |
| [Fix: `test-all` hides work in `--dry-run` and skips a service permanently](PLAN-cli-test-all-coverage-and-dry-run.md) | `test-all` reports what it will do and what it did not do. | 2026-08-21 |
| [Plan: one constructor for a monitor, not two](PLAN-cli-monitors-unify-constructors.md) | `provision-host/uis/lib/monitors.py` builds a monitor object in **one** | 2026-08-21 |
| [INVESTIGATE: Verification Playbooks Usage and Coverage](INVESTIGATE-system-verification-playbooks-usage.md) | The `ansible/playbooks/utility/` folder contains a mix of verification playbooks, task includes, setup helpers, and one-off utilities. Several of these files appear to have no active caller in the current repo. | 2026-08-21 |
| [Analysis: NAIS and UIS — what transfers, what doesn't, and what UIS already does better](ANALYSIS-nais-uis.md) | — | 2026-08-21 |
| [Investigate: services that run outside the cluster in production, and inside it on a laptop](INVESTIGATE-system-external-or-in-cluster-services.md) | Make every UIS service deployable on a developer's laptop, including the | 2026-08-14 |
| [Investigate: a secret that works in dev, and what happens to it in production](INVESTIGATE-secrets-dev-to-production.md) | — | 2026-08-14 |
| [Plan: AKS Manual Setup — variable-by-variable runbook for first-run provisioning](PLAN-platform-aks-001b-manual-setup.md) | Provide a self-contained runbook for the first manual run-through of `platforms/azure-aks/` against an Azure subscription. Explains every config variable (what it is, where to find it, what changes if you change it), every authentication step, and every script in the order it must run. Companion to [PLAN-001-aks-step1-verification.md](../completed/PLAN-001-aks-step1-verification.md) — that plan's Phase 2 lists the eight scripts to run; this plan is the detailed *how* and *why* for someone doing it for the first time. | 2026-08-13 |
| [Investigate: Metabase Internal BI / Data Exploration for UIS](INVESTIGATE-service-metabase.md) | Deploy Metabase as the internal data-exploration and validation tool for UIS-hosted applications, providing visual SQL exploration, ad-hoc questions, and dashboards for development teams — starting with Atlas, with reusability for future apps. | 2026-08-13 |
| [Investigate: DCT One-Command ArgoCD Deployment](INVESTIGATE-service-argocd-dct-deploy.md) | Enable a developer to deploy their current project to the UIS Kubernetes cluster from inside the DCT devcontainer with a single command. | 2026-08-13 |
| [Investigate: `./uis deploy <service>` semantics for services without a playbook](INVESTIGATE-cli-deploy-no-playbook-semantics.md) | Decide what `./uis deploy <service>` should do when the target service has `SCRIPT_PLAYBOOK=""` (and `SCRIPT_MANIFEST=""`) — the "metadata-only" case introduced when [`service-postgrest.sh`](https://github.com/helpers-no/urbalurba-infrastructure/blob/main/provision-host/uis/services/integration/service-postgrest.sh) shipped without a playbook (PLAN-001 documentation gate; PLAN-002 will add the playbook). | 2026-08-13 |
| [Investigate: UIS Connect Commands for All Services](INVESTIGATE-cli-connect-add.md) | Build a generic `uis service connect <service> [arg]` surface that opens an interactive client into any deployed service. Replaces the per-service-verb framing (`uis connect postgresql …`) with a single umbrella verb under `uis service <verb>` (alongside future `uis service logs`, `uis service describe`, etc.). | 2026-08-13 |
| [Ship an availability probe with every service](PLAN-system-observability-006-service-probes.md) | `uis deploy <service>` results in that service being monitored by the | 2026-08-09 |
| [Plan: Grafana runs with only the datasources that exist](PLAN-service-grafana-optional-datasources.md) | Make Grafana deployable with Prometheus alone, provisioning Loki and | 2026-08-07 |
| [Investigate: Observability — the stack deploys, but the signals don't arrive](INVESTIGATE-system-observability.md) | Make a UIS deployment actually observable. The observability stack | 2026-08-07 |
| [Investigate: a stack installs the same way on a laptop and a server](INVESTIGATE-cli-stack-profiles.md) | Give UIS a way to express *how much* of a stack to install and *how | 2026-08-07 |
| [Fix: default LiteLLM config only works on Docker Desktop](PLAN-service-litellm-004-config-portability.md) | A first-time `uis deploy litellm` should produce a usable model list on | 2026-08-06 |
| [Feature: let `uis undeploy` remove the database it created](PLAN-service-litellm-003-undeploy-purge.md) | Make a genuinely clean reinstall possible, so install bugs cannot hide | 2026-08-06 |
| [Fix: pin the LiteLLM chart and image to reproducible versions](PLAN-service-litellm-002-version-pinning.md) | Two installs of the same UIS revision must deploy the same LiteLLM. | 2026-08-06 |
| [Investigate: `uis deploy litellm` reports success on a broken install](INVESTIGATE-service-litellm-install-reliability.md) | Make `uis deploy litellm` produce a working install every time from a | 2026-08-06 |
| [INVESTIGATE: Top-level UIS CLI doc + keeping command examples in sync](INVESTIGATE-cli-top-level-doc.md) | Two related issues: | 2026-05-20 |
| [INVESTIGATE: Harmonise the UIS CLI grammar — `uis <noun> <verb> [target]` everywhere](INVESTIGATE-cli-grammar-harmonization.md) | — | 2026-05-20 |
| [Investigate: First UIS Stack Template](INVESTIGATE-templates-first-uis-template.md) | Decide which UIS stack template to create first, then build it as the reference implementation for `uis template`. | 2026-05-15 |
| [INVESTIGATE: Version Pinning for Helm Charts and Container Images](INVESTIGATE-system-version-pinning.md) | Everything works today, but 18 of 21 Helm charts and several container images have no version pinning. Any upstream release — intentional or accidental — can break the system without warning. A single `./uis deploy` could pull a new chart version with breaking changes. | 2026-05-15 |
| [Investigate: Version Metadata in Service Scripts](INVESTIGATE-system-service-version-metadata.md) | Decide how service scripts should expose version information for docs generation and CLI display | 2026-05-15 |
| [INVESTIGATE: Remote Deployment Targets & Target Management](INVESTIGATE-system-remote-deployment-targets.md) | — | 2026-05-15 |
| [INVESTIGATE: Provision-Host Tools and Provider Authentication](INVESTIGATE-system-provision-host-tools-and-auth.md) | — | 2026-05-15 |
| [Notes for installing EspoCRM in UIS](INVESTIGATE-service-espocrm.md) | — | 2026-05-15 |
| [Investigate: Enonic Deployment (apps + content)](INVESTIGATE-service-enonic-deployment.md) | Design how artefacts get into the Enonic XP instance running in UIS. Two related artefact types: | 2026-05-15 |
| [Investigate: Add an email/SMTP capability to UIS](INVESTIGATE-service-email-smtp.md) | Provide a single, project-wide way to send email from UIS-deployed services. Today no UIS service can send email because there is no SMTP relay deployed in the cluster and no shared `SMTP_*` configuration in the secrets layer. This blocks user-onboarding flows in several services we already ship (and several we plan to add). Decide whether to host an SMTP relay inside UIS (dev-only catcher, prod-ish relay) or to point all services at an external provider via shared SMTP credentials, then wire up the chosen pattern once so every service consumes it the same way. | 2026-05-15 |
| [Investigate: Backstage Enhancements](INVESTIGATE-service-backstage-enhancements.md) | Evaluate and prioritize additional Backstage features beyond the initial deployment (PLAN-002) | 2026-05-15 |
| [Investigate: Backstage Authentik OIDC Authentication](INVESTIGATE-service-backstage-auth.md) | Investigate adding Authentik OIDC authentication to Backstage (replacing guest access) | 2026-05-15 |
| [INVESTIGATE: Authentik User Config Migration](INVESTIGATE-service-authentik-user-config.md) | User-configurable Authentik data (test users, domains, protected services, OAuth apps) is hardcoded in `manifests/` where users shouldn't be editing files. This data should live in `.uis.extend/` so users can customize their setup without touching infrastructure code. | 2026-05-15 |
| [INVESTIGATE: Tailscale as cross-cluster backbone](INVESTIGATE-network-tailscale-cross-cluster-backbone.md) | — | 2026-05-15 |
| [Investigate: Surface in-cluster service port on `services.json`](INVESTIGATE-docs-services-in-cluster-port.md) | Add the primary in-cluster Kubernetes Service port to each service entry in `website/src/data/services.json` so that downstream consumers (documentation generators, template tooling, dashboards) can render accurate `<service>.<namespace>.svc.cluster.local:<port>` references without hardcoding per-service ports or guessing from conventions. | 2026-05-15 |
| [Investigate: Docs Markdown Generator Update Logic](INVESTIGATE-docs-markdown-update-logic.md) | Add logic to `uis-docs-markdown.sh` to update metadata-driven sections of existing markdown pages without overwriting manually written content | 2026-05-15 |
| [Investigate: customer onboarding flow for "I need a database for my app"](INVESTIGATE-docs-customer-onboarding-database.md) | — | 2026-05-15 |
| [INVESTIGATE: `uis network export/import <provider>` for portable provider state](INVESTIGATE-cli-network-export-import.md) | — | 2026-05-15 |
| [Investigate: `./uis deploy <svc>` should auto-regenerate stale `kubernetes-secrets.yml`](INVESTIGATE-cli-deploy-auto-regen-secrets.md) | Decide whether (and how) `./uis deploy <svc>` should detect a stale generated `kubernetes-secrets.yml` and either regenerate it automatically or refuse to deploy until the user does. Today, edits to `default-secrets.env`, `00-common-values.env.template`, or `00-master-secrets.yml.template` silently no-op for any service that's already deployed unless the user remembers to run `./uis secrets generate && ./uis secrets apply` between the template edit and the next deploy. | 2026-05-15 |
| [Investigate: Make `00-common-values.env.template` defaults visibly sourced from `default-secrets.env`](INVESTIGATE-secrets-template-defaults-clarity.md) | Eliminate the silent-overwrite confusion in the secrets-template flow. A reader of `provision-host/uis/templates/secrets-templates/00-common-values.env.template` should see, at the line where a `DEFAULT_*` value is defined, that the value is auto-populated from `provision-host/uis/templates/default-secrets.env` at init time. Today the template ships with placeholder values (e.g. `DEFAULT_ADMIN_PASSWORD=TestPassword@123`) that are sed-overwritten by the seven canonical values from `default-secrets.env` during `init_secrets()` — the substitution is invisible to a contributor reading either file in isolation. | 2026-05-07 |
