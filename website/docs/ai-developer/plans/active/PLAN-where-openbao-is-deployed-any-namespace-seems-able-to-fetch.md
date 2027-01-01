---
schema: urb-plan/1
kind: plan
ref: where-openbao-is-deployed-any-namespace-seems-able-to-fetch
status: active
owner: tor-agent
created: 2027-01-01
work_items: [3088]
started: 2027-01-01
---

# Where OpenBao is deployed, any namespace seems able to fetch the platform's own secrets

One line: what this plan delivers.

## What is wrong or wanted

The `openbao` ClusterSecretStore had no `conditions`, so any namespace could read everything in it (urb-agents#3088).

## Phase 1

- [x] 1.1 All three playbooks restrict the store to named namespaces.
- [x] 1.2 They stop, before changing the store, if an existing ExternalSecret would be cut off.
- [x] 1.3 Docs, a static test checked against the old code, `version.txt`.

## Acceptance Criteria

- [x] Static tests, syntax checks and website build pass.
- [ ] On a cluster: an ExternalSecret outside the list is refused by the store, and one inside works.
