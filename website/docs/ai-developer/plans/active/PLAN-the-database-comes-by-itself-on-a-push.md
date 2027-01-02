---
schema: urb-plan/1
kind: plan
ref: the-database-comes-by-itself-on-a-push
status: active
owner: tor-agent
created: 2027-01-02
work_items: [3091]
started: 2027-01-02
---

# The database comes by itself on a push

A project declares its database with a small ConfigMap, and UIS makes it after the push.

## What is wrong or wanted

Every app with a database needs a command from whoever runs the platform.

## Phase 1

- [x] 1.1 A loop in the UIS container runs the existing `configure postgresql` for a declared database
- [x] 1.2 Only for registered apps, named from the app; nothing is ever deleted
- [x] 1.3 The NAIS converter writes the declaration
- [x] 1.4 A page in `website/docs/developing/`

## Acceptance Criteria

- [ ] On a cluster, a pushed app with the declaration and no command run gets its database and starts
- [ ] Removing the declaration leaves the database and its data
