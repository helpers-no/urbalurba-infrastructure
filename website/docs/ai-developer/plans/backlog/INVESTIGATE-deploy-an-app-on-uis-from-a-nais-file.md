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

## Questions so far

- **[Q1]** Which real `nais.yaml` do we try first? Not chosen. Recommendation: a public one from NAV, unless the owner has one.
- **[Q2]** Where does the translation run? (a) a `uis` command that writes Kubernetes files the developer commits, for ArgoCD to deploy; (b) a `uis` command that applies them directly; (c) through Epinio. Recommendation: (a), since ArgoCD deploys and UIS provisions.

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

## Not known yet

- Which fields real NAIS files use most. The mapping above comes from general knowledge of the format, not from a field-by-field read of the reference.
- How database names and environment variables in a NAIS file (`gcp.sqlInstances` and the variables it injects) would map to `uis configure` output.
- Whether RabbitMQ or Redis streams work as set up in UIS.
