---
schema: urb-plan/1
kind: plan
ref: tell-an-app-s-owner-when-it-is-in-trouble
status: active
owner: tor-agent
created: 2027-01-02
work_items: [3133]
started: 2027-01-02
---

# Tell an app's owner when it is in trouble

Whoever owns an app is told, on Telegram first, when it keeps failing or does not get ready.

## What is wrong or wanted

Alerts go only to whoever runs the server. The app's owner finds out by looking.

## Phase 1: rules and a person on Telegram

- [x] 1.1 A rule for a container stopped for lack of memory
- [x] 1.2 One fault, one message: group by namespace, and hold back the follow-on alerts
- [x] 1.3 `uis alerts owner set|list|remove` and `uis alerts test`
- [x] 1.4 A page in `website/docs/developing/`

## Phase 2

- [ ] ~~2.1 A GitHub issue instead of Telegram~~ overtaken: one fault must be one task that is closed (urb-agents#3134)
- [ ] 2.2 The agent bus

## Acceptance Criteria

- [ ] On a cluster, an app with too little memory reaches its owner's chat within 5 minutes, once
