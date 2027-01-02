---
title: Be told when your app is in trouble
---

# Be told when your app is in trouble

The owner of an app can get a Telegram message when it keeps failing, instead of finding out by looking.

## For the owner

Write any message to the platform's Telegram bot (ask its name), and give whoever runs the platform your chat id. Telegram's `@userinfobot` tells you the number.

## For whoever runs the platform

Needs Prometheus with a Telegram bot configured.

```bash
./uis alerts owner set my-app --telegram 123456789   # my-app is its namespace
./uis alerts test my-app                             # a TEST message; "Recovered" follows some minutes later
./uis alerts owner list
./uis alerts owner remove my-app
```

`set` and `remove` deploy Prometheus again, which takes a few minutes. It also works for an app that was not added with ArgoCD.

## What the messages mean

| Message | Meaning | Comes after |
|---|---|---|
| was stopped: out of memory | The app used more memory than its limit. "Recovered" comes after two hours without it | a few minutes, also the first time |
| was stopped by force | Too much memory, or it failed its health check and did not stop when asked | a few minutes |
| is restarting repeatedly | It starts, fails and starts again | about 10 minutes |
| has been not-ready for 15m | It runs but never answers its health check, or cannot start | 15 to 20 minutes |
| has unavailable replicas | Fewer copies run than asked for | 15 to 20 minutes |
| failed | A job gave up | a minute or two |

One fault gives one message, repeated once a day while it lasts. A "Recovered" message follows.

An app without an owner sends none of the new messages to anybody; the alerts the server already had go to whoever runs it, as before. An app with an owner no longer sends these to whoever runs the server. Messages about disks, nodes and the platform still do.

## If the bot itself stops working

Nobody is told: the warning about failing messages goes through the same bot. Send a test now and then.

## Not covered

A push that ArgoCD cannot apply (the old version runs on), and an app that runs but does nothing. Whether an agent gets the same messages is not decided.
