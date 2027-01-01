---
schema: urb-plan/1
kind: plan
ref: argocd-s-controller-gets-enough-memory-and-says-when-it-is
status: completed
owner: tor-agent
created: 2027-01-01
work_items: [3123]
started: 2027-01-01
completed: 2027-01-01
---

# ArgoCD's controller gets enough memory, and says when it is down

Give ArgoCD's controller enough memory, and tell the developer when it is down.

## What is wrong or wanted

With 256 Mi the controller was killed at every start on a test cluster, so no push reached any app, and nothing said why. With 512 Mi it stayed up.

## Phase 1

- [x] 1.1 Raise the controller's limits in `manifests/220-argocd-config.yaml`
- [x] 1.2 `uis deploy argocd` replaces a controller stuck on the old settings
- [x] 1.3 `uis argocd list` and `register` warn when the controller is not running
- [x] 1.4 The ArgoCD page says how to see and raise the memory

## Acceptance Criteria

- [x] On a real cluster, `uis deploy argocd` leaves the controller running with the new limit (tried on a controller that already had it; a stuck one was not)

## How it ended

completed
