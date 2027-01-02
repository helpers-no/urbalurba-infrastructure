---
schema: urb-plan/1
kind: investigation
ref: deploy-an-app-on-uis-from-a-nais-file
status: backlog
owner: tor-agent
created: 2026-12-29
stage: notes
stage_since: 2026-12-29
---

# Deploy an app on UIS from a NAIS file

Can a developer's `nais.yaml` be used to deploy their app on UIS?

**Raised:** the UIS owner, 2026-12-29: "can we adopt their config file and use it to deploy on UIS?", then "yes write up the NAIS file investigation". Comes from [the NAIS comparison](./INVESTIGATE-nais-since-2026-08-15-what-has-changed-and-how-does-uis.md).

## Decided by the owner, 2026-12-29

| # | Parts of the file | Decision |
|--|--|--|
| 1 | Image, port, replicas, environment variables, resources, health checks | Do |
| 2 | Web addresses, secrets, metrics, database | Do |
| 3 | Network access rules | Postponed; mostly a production concern |
| 4 | Vendor-specific services | Not used. Database: PostgreSQL. Bucket: Garage. Login: Authentik. |

- **Q1, which file first:** a public `nais.yaml` from NAV. The file itself is not picked yet.
- **Q2, how it deploys:** d1. The NAIS file is converted to UIS definition files; `uis` sets up what the app needs; ArgoCD runs the app.
- PostgreSQL is shared and already running, so the database step creates a database, not a server.

## Decided by the owner, 2027-01-02: templates and NAIS files

- **B:** one template in NAIS style, where the developer edits only `.nais/app.yaml`, beside the ordinary templates. Not chosen now: NAIS files for every template, or for none.
- **First** the broken templates are repaired: on a first-day test, one of eight reached a running app.
- NAIS's example apps are a test that such apps run on UIS, not entries in the template menu. Their repository is archived.

### The flow to build

1. First time, someone with cluster access runs `uis template install` (creates the database) and `uis argocd register`.
2. After that, a push or merge deploys by itself. The pipeline must build the image, write the new version into the manifest, and rerun the conversion.
3. Adding a new database, bucket or login needs `uis` run again. Doing that automatically on push is a possible later step.

## Questions so far

- **[Q6]** Will developers mostly run UIS on their own laptop, or deploy to a shared server? Not answered. It decides how much the manual `uis` step matters.

## Notes

### 2026-12-29 — proposals, not decided

- Support a stated subset and refuse anything else by name. Never skip a field silently.
- Do not run Naiserator; it is built around the NAIS platform.
- Kafka: not supported, and UIS has none. Point to RabbitMQ; the app's code would have to change.

### 2026-12-29 — what UIS has to build on (read in the code; nothing run)

- Database: `uis configure` handles PostgreSQL (`configure-postgresql.sh`).
- Bucket: Garage is a service; no per-app bucket setup was found.
- Login: Authentik blueprints are written per app; no generic per-app command was found.
- Deploy: `uis argocd register` deploys manifests the app brings.
- Azure: `platforms/azure-aks/` creates the cluster; services are then deployed by UIS as elsewhere. It creates no managed databases or buckets.

### 2026-12-29 — what d1 needs that was not found (read in the code and docs; nothing run)

- `uis template install` sets up a database from a definition, but only pulls published, pinned packages. Installing from a local folder is new, and must not weaken those checks.
- No way found for a definition to run a web app with a web address.
- No per-app bucket or login setup found.

### 2026-12-29 — secrets (proposal, not decided)

- NAIS uses plain Kubernetes secrets referenced by name (`envFrom: secret`); the file never holds values. That copies straight across.
- A developer needs a way to set their own secret without a web console: a `uis` command (suggested first), or OpenBao with External Secrets.

## Not known yet

- Whether the current templates' pipeline already writes the new image version into the manifest.

- Which fields real NAIS files use most. The mapping above comes from general knowledge of the format, not from a field-by-field read of the reference.
- How database names and environment variables in a NAIS file (`gcp.sqlInstances` and the variables it injects) would map to `uis configure` output.
- Whether RabbitMQ or Redis streams work as set up in UIS.
