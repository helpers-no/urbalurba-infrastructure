---
schema: urb-plan/1
kind: plan
ref: a-developer-sees-their-own-app-and-only-that-nais-list-item
status: active
owner: tor-agent
created: 2027-01-01
work_items: [3091]
started: 2027-01-01
---

# A developer sees their own app, and only that (NAIS list item 3)

A developer, or an agent, reads the state and logs of their own app and restarts it, through a role in the app's ArgoCD project.

## What is wrong or wanted

Every ArgoCD login could read every app. Nobody can be given access to one app only.

## Phase 1: no access unless given

- [x] 1.1 No default role, and logs need a rule of their own

## Phase 2: a token for one app (agents first)

- [x] 2.1 One command gives access to one app, and one takes it away
- [x] 2.2 The token runs out by itself
- [x] 2.3 `remove` ends the access (an app cannot be registered again without it)
- [x] 2.4 A page in `website/docs/developing/` on the three things

## Phase 3: people, through Authentik groups

- [ ] 3.1 Reuse the group mapping that Epinio's login uses

## Later

- [ ] 4.1 Memory and CPU use beside the limit
- [ ] 4.2 Logs of pods that are gone

## Acceptance Criteria

- [x] With two apps, a token for one cannot see or restart the other, on a cluster (urb-agents#3130)
- [ ] An agent with only this access can say why a broken test app is down
