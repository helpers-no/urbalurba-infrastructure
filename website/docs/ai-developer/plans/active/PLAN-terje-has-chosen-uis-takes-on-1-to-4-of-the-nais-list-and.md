---
schema: urb-plan/1
kind: plan
ref: terje-has-chosen-uis-takes-on-1-to-4-of-the-nais-list-and
status: active
owner: tor-agent
created: 2027-01-01
work_items: [3091]
started: 2027-01-01
---

# Terje has chosen: UIS takes on 1 to 4 of the NAIS list, and you may begin with keeping each app to its own area

One line: what this plan delivers.

## What is wrong or wanted

The owner chose items 1 to 4 of the NAIS list, in order (urb-agents#3091). Keeping each application to its own area may begin at once.

## Phase 1: each application to its own area

- [x] 1.1 The openbao store is limited to named namespaces (1.6.304).
- [x] 1.2 A project per application, and pod security on its namespace (1.6.305).
- [ ] 1.3 Say which existing applications reach outside their namespace, and how each is moved.
- [x] 1.4 Guards in `uis configure postgresql` (1.6.306).
- [ ] 1.5 The shared default logins: Epinio, ArgoCD, Authentik's printed hint.

## Later phases

- [ ] 2.1 The first application comes up, or UIS says why (health checks go to `dev-templates`).
- [ ] 3.1 A developer sees their own application, and only that.
- [ ] 4.1 The database comes by itself on a push.

## Acceptance Criteria

- [ ] On a cluster: an application cannot create objects outside its namespace.
