---
schema: urb-plan/1
kind: plan
ref: system-garage-production-durability
status: active
owner: tor-agent
---

# Plan: move Garage out of the cluster for production durability

> **IMPLEMENTATION RULES:** Before implementing this plan, read and follow:
> - [WORKFLOW.md](../../WORKFLOW.md) - The implementation process
> - [PLANS.md](../../PLANS.md) - Plan structure and best practices

**Goal**: give Garage the same outside-the-cluster + ZFS-backup-tier treatment
this platform already gives PostgreSQL and MinIO, so Loki's object storage
(`PLAN-system-loki-garage-storage-test`, `#670`/`#671`) stops swapping one
single point of failure (a PVC on one node) for another (one Garage pod on
one node) without ever gaining the durability object storage is normally for.

**Directive**: `urb-agents#2407` — Terje's follow-on decision after `#2406`:
take Loki-on-Garage "the rest of the way to production ready, not just the
bytes land."

**Last Updated**: 2026-12-03

**Related**:
[PLAN-system-loki-garage-storage-test](../completed/PLAN-system-loki-garage-storage-test.md)
— the integration this makes durable; its config does not change at all, it
keeps talking to `garage.default.svc.cluster.local:3900` either way.
[PLAN-system-external-services-001-proxy-convention](../completed/PLAN-system-external-services-001-proxy-convention.md)
— the proven mechanism this translates, not redesigns.

---

## Why this plan exists instead of designing Garage HA

Before treating "multi-node replication vs. backup" as two options to weigh,
I read what this repository already does for every other outside-the-cluster
stateful service, and it changed the question. The real root cause isn't
"Garage has no HA" — it's that UIS's in-cluster Garage (`047-setup-garage.yml`)
sits on `local-path` storage, and `website/docs/production/proxmox.md`'s own
storage-tiering table already says `local-path` is "scratch only — not
snapshotted." That's the platform's own documented policy, not a Garage-
specific gap, and this platform already has the fix for it, proven twice:
`platforms/proxmox/ansible/roles/garage` (a guest, outside the cluster, on the
ZFS "data" tier) and the external-service-proxy convention (PostgreSQL,
MinIO) that makes an outside-the-cluster service indistinguishable in-cluster.

**Decision, confirmed by Terje via `ops` (2026-12-03, `#2407`): reuse the
existing pattern — move Garage to an external guest, front it with a proxy.
Not pursuing true multi-node Garage replication** — nothing in this fleet has
ever run Garage multi-node, and `garage.md`'s own "What was left out" section
already explains why UIS avoids Garage's official Helm chart specifically
(a CRD, manual `layout assign`/`apply`, two PVCs per replica — built for a
real geo-distributed cluster, not this platform).

## What's confirmed, by `ops`, on the real guest (not assumed)

- The real guest (CT 407, Proxmox host `odin`) already existed, built
  2026-11-19 for a different tenant (`atlas`'s platform) — Garage is
  multi-tenant by design, confirmed safe to carry Loki as a second tenant.
- The "4 backup layers" `proxmox.md` describes do **not** all apply to this
  specific guest, checked live: no ZFS snapshots on `odin` (sanoid is
  `frigg`-only), off-box `restic` retired fleet-wide 2026-10-14. What's
  actually there: nightly `vzdump` → `pbs-tor-usb`, 7 daily + 3 weekly — a
  24h RPO, not continuous snapshots. A whole-guest/node loss costs up to 24h
  of Loki's own log history, bounded and known. That tradeoff is `ops`'s/
  Terje's to accept, not mine to soften by overstating what the backup tier
  gives here.
- A live failure-mode test already ran: 4 concurrent S3 clients, 441 writes,
  the real `garage` systemd service restarted mid-write-burst (confirmed via
  `journalctl` — a genuine SIGTERM, not a no-op). Zero writes lost, zero
  corruption, final object count matched exactly. A process/service restart
  is a non-event; a whole-guest loss is the 24h-RPO restore above.

## What I built: `garage-external-proxy.yaml`

Same convention as `040-postgresql-external-proxy.yml.j2` and
`045-minio-external-proxy.yml.j2` — `uis deploy garage` renders this instead
of the real in-cluster Deployment when `.uis.extend/external-services.yaml`
declares `garage:`. Consumers keep resolving
`garage.default.svc.cluster.local:3900`; nothing downstream can tell the
difference.

**One real difference from postgres/minio, worked through rather than
assumed**: Garage's real in-cluster workload (`047-garage-config.yaml`) is
*also* a bare Deployment, not a StatefulSet. Naming the proxy "garage" too —
matching the existing convention literally — would make `kubectl apply` PATCH
the real object instead of standing it down: a Deployment's
`spec.template.spec.containers` is a strategic-merge list keyed by container
name, so an apply that never mentions the real container's fields would leave
them in place, with the new socat sidecar merged in *alongside* the running
server — one pod, two half-identities, port 3900 claimed twice. Postgres and
MinIO never hit this because their real resource is a StatefulSet: a
different *kind* object of the same name, not the same object, so there is
nothing to merge onto.

So the proxy's Deployment is named `garage-external-proxy` (a genuinely
separate object, nothing to collide with) while the Service keeps the real
name `garage` and gets repointed by label, same as every other proxy.
`900-external-service-proxy.yml`'s existing "stand the real workload down or
the proxy is decoration" step only checked for a StatefulSet — generalised it
to also scale a same-named Deployment to zero first (tasks 3e/3f/3g), a no-op
for postgres/minio (neither has a Deployment named after itself) and the
actual fix for Garage. `service-deployment.sh`'s revert path got the
symmetric restore (scale back to 1 on the way back in-cluster), mirroring the
StatefulSet restore it already had.

### Tasks

- [x] 1.1 `ansible/playbooks/templates/047-garage-external-proxy.yml.j2` — S3
      API only (port 3900); RPC (3901) declared on the Service for shape-
      parity with the real manifest but not backed by a listener — no
      consumer needs cross-node RPC today, and proxying it would need a
      `garage.toml` carrying the remote node's own `GARAGE_RPC_SECRET`, which
      this template does not attempt to provide.
- [x] 1.2 `ansible/playbooks/900-external-service-proxy.yml` — generalised
      the StatefulSet stand-down to also cover a Deployment of the same name.
- [x] 1.3 `provision-host/uis/lib/service-deployment.sh` — symmetric
      Deployment-restore-to-1 on the revert path.
- [x] 1.4 `website/docs/production/proxmox.md` — topology table's `minio` row
      renamed to `garage` (stale since the MinIO→Garage replacement;
      `garage.md` had the same class of stale note, fixed for `#670`).
- [x] 1.5 `website/docs/services/storage/garage.md` — new "Running it outside
      the cluster" section, cross-linking the proxy template and its limits.
- [x] 1.6 New static test, `test-garage-external-proxy.sh`: the proxy
      Deployment is **not** named `garage` (the merge-collision this plan
      exists to avoid); both stand-down generalisations (900-playbook and the
      revert path) exist and are gated the same way the StatefulSet case is;
      the template publishes the shim identity
      (`test-external-proxy-contract.sh` picks it up automatically, since it
      discovers templates from disk — confirmed, not assumed, by running it).
      Mutation-tested against each assertion.

## Bug found live by `ops` on the TEST cluster (`urb-agents#2407`), fixed

`ops` wired the real guest's address into `.uis.extend/external-services.yaml`,
deployed against `proxmox-test`, created the `loki` bucket on the real guest,
imported Loki's *existing* access key into it, granted RW, and pushed a real
log line through `loki-gateway` with a forced flush — the actual end-to-end
test, not just "the deploy's own `ok`".

**The proxy pod never went Ready, so the `garage` Service had zero
endpoints** — the flush had nowhere to go; the real bucket stayed at 0
objects throughout. `kubectl describe` showed the decorative first container
(`dxflrs/garage:v2.3.0`, `command: [sleep, infinity]`) crash-looping:
`exec: "sleep": executable file not found in $PATH`. That image is minimal -
confirmed separately on the real guest's own container too - and ships
nothing but the `/garage` binary itself: no shell, no `sleep`, no `ls`, no
`which`. Pod readiness is AND-of-all-containers, so even though `socat-api`
(the only container that actually matters) was healthy, the whole pod - and
therefore the Service - never went Ready.

**Fixed by dropping the decorative container entirely**, rather than hunting
for an image with a working shell: it never provided a genuinely functional
exec target anyway (admin commands need RPC reachability this proxy doesn't
provide, as the template's own header already said) - it was decoration that
turned out to be actively harmful, not merely useless. The proxy now ships
only the `socat-api` sidecar. Confirmed this is specific to Garage's minimal
image, not latent in postgres/minio's own proxies too, as `ops` suggested
checking: `postgres:18` and `minio/mc` are full images with real shells and
coreutils, so `sleep infinity` on them works as intended.

New static assertion added (`test-garage-external-proxy.sh`, 11→12),
mutation-tested against the exact failure: re-introducing the
`dxflrs/garage`+`sleep infinity` container fails it, scoped to the rendered
YAML body so the template's own explanatory comment (which names
`dxflrs/garage` to describe the bug) doesn't trigger a false positive.

Separately flagged, not fixed here (`ops`'s own words: "a separate small
gap"): `047-remove-garage.yml` only deletes resources defined in
`047-garage-config.yaml` by name - it does not know about
`garage-external-proxy`, so `./uis undeploy garage` while externally declared
would not clean up the proxy Deployment. Out of scope for this round, same as
Epinio's non-idempotent task 8k was flagged-not-fixed in
`PLAN-system-loki-garage-storage-test`.

Shipped: `#675` (version bumped in the same PR).

## What's not mine to build

- **The real guest's address, and wiring it into `external-services.yaml`** —
  that file lives per-installation; `ops` hands over the real address once
  this proxy exists (already offered, 2026-12-03) and wires it in themselves.
- **Admin exec against the external node** (key/bucket management for a
  *future* second Garage tenant, via `kubectl exec` into the proxy) — out of
  scope for this round, same as I told `ops` before building: only the S3
  data-plane traffic existing consumers depend on is proxied. Loki's own key/
  bucket were already provisioned directly on the real guest by whoever
  manages it, the same way Epinio's tenant was — not through `kubectl exec`
  into a cluster pod that no longer runs the real server.
- **One more end-to-end push/query confirmation against the real path**,
  once `ops` wires the real address in — `ops` already said they'll do this.

## Acceptance Criteria

- [x] `./uis deploy garage` with no external declaration is provably
      unchanged — no existing file was edited to make this gate on anything
      but `.uis.extend/external-services.yaml`'s own existing contract
- [x] New static test passes and is mutation-tested
- [x] `ansible-playbook --syntax-check` passes on the changed playbook
- [x] `test-external-proxy-contract.sh` (the generic, template-discovering
      contract test) passes for `garage` with no edits to that test itself
- [ ] `ops` confirms the real address wired in and one more live push/query
      against the real, external path (reported back on `#2407`)

## Files to Modify

- `ansible/playbooks/templates/047-garage-external-proxy.yml.j2` (new)
- `ansible/playbooks/900-external-service-proxy.yml`
- `provision-host/uis/lib/service-deployment.sh`
- `provision-host/uis/tests/static/test-garage-external-proxy.sh` (new)
- `website/docs/production/proxmox.md`
- `website/docs/services/storage/garage.md`
