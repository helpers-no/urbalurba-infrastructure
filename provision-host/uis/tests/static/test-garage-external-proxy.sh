#!/bin/bash
# test-garage-external-proxy.sh — Garage's own external-proxy shape, and the
# generalisation it needed from the existing postgres/minio convention.
#
# urb-agents#2407 (Terje, via ops): move Garage out of the cluster onto a
# ZFS-backed Proxmox guest for real durability, fronted the same way
# PostgreSQL and MinIO already are. test-external-proxy-contract.sh already
# guards the generic shim identity for every *-external-proxy.yml.j2 template
# on disk, including this one — this test guards what is NEW here instead:
# Garage's real in-cluster workload is a bare Deployment (047-garage-config.yaml),
# not a StatefulSet like postgres/minio. Reusing the proxy convention literally
# (proxy Deployment named "garage", same as the real one) would make
# `kubectl apply` PATCH the real object instead of standing it down — a
# strategic-merge patch on spec.template.spec.containers keeps fields the
# proxy doesn't mention, so the real server's container would survive the
# merge alongside the new socat sidecar, both claiming port 3900 in one pod.

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../lib/test-framework.sh"

REPO_ROOT="$(cd "$SCRIPT_DIR/../../../.." && pwd)"
TEMPLATE="$REPO_ROOT/ansible/playbooks/templates/047-garage-external-proxy.yml.j2"
GENERIC_PLAYBOOK="$REPO_ROOT/ansible/playbooks/900-external-service-proxy.yml"
SERVICE_DEPLOYMENT="$REPO_ROOT/provision-host/uis/lib/service-deployment.sh"

print_test_section "Garage's external proxy: named apart from the real Deployment"

start_test "the template is where this test thinks it is"
[[ -f "$TEMPLATE" ]] && pass_test || { fail_test "missing: $TEMPLATE"; print_summary; exit $?; }

start_test "🔴 the proxy's Deployment is NOT named 'garage' — that is the real Deployment's name"
if grep -qE '^\s*name:\s*garage-external-proxy\s*$' "$TEMPLATE"; then
    pass_test
else
    fail_test "no 'name: garage-external-proxy' line found" "if the proxy Deployment is named 'garage' too, applying it PATCHES the real object (same kind, same name) instead of standing it down - a merge, not a replace"
fi

start_test "...and nowhere does the Deployment's own metadata carry the bare name 'garage'"
# The Service legitimately carries 'name: garage' (that IS the shim identity
# consumers resolve) - only the DEPLOYMENT's metadata.name must avoid it.
_dep_block="$(awk '/^kind: Deployment$/{f=1} f{print} /^---$/{if(f)exit}' "$TEMPLATE")"
if grep -qE '^\s*name:\s*garage\s*$' <<< "$_dep_block"; then
    fail_test "Deployment metadata.name is 'garage'" "same collision this test exists to prevent"
else
    pass_test
fi

start_test "the Service still publishes the real name 'garage' (the shim identity consumers resolve)"
_svc_block="$(awk '/^kind: Service$/{f=1} f{print}' "$TEMPLATE")"
if grep -qE '^\s*name:\s*garage\s*$' <<< "$_svc_block"; then
    pass_test
else
    fail_test "Service metadata.name is not 'garage'" "consumers resolve garage.default.svc.cluster.local - if the Service isn't named that, nothing downstream can find it"
fi

start_test "only the S3 API port (3900) is actually proxied — one socat container"
if grep -qF 'TCP-LISTEN:3900,fork,reuseaddr' "$TEMPLATE" \
    && ! grep -qF 'TCP-LISTEN:3901' "$TEMPLATE"; then
    pass_test
else
    fail_test "expected exactly one socat listener, on 3900, and none on 3901" "RPC is out of scope - see the template's own header"
fi

start_test "🔴 no decorative exec-target container on the dxflrs/garage image (found live on the TEST cluster, urb-agents#2407: that image has no shell, no sleep — CrashLoopBackOff forever, taking the whole pod's readiness, and the Service's only endpoint, down with it)"
# Scoped to the YAML body, AFTER the Jinja comment block that explains the bug
# this guards against - that comment itself names "dxflrs/garage", and a naive
# whole-file grep would flag its own explanation as if it were still shipped.
_yaml_body="$(awk '/^-#\}$/{f=1; next} f' "$TEMPLATE")"
if grep -qF 'dxflrs/garage' <<< "$_yaml_body"; then
    fail_test "the dxflrs/garage image is still used by a container in the rendered manifest" "that image ships no shell and no 'sleep' binary - 'command: [sleep, infinity]' on it crashloops forever; pod readiness is AND-of-all-containers, so a crashing placeholder container takes socat-api's otherwise-healthy readiness down with it, and the Service ends up with zero endpoints"
else
    pass_test
fi

print_test_section "The stand-down generalisation: a Deployment, not just a StatefulSet"

start_test "control: 900-external-service-proxy.yml exists and still scales a StatefulSet"
pb="$(grep -v '^[[:space:]]*#' "$GENERIC_PLAYBOOK" 2>/dev/null)"
if [[ -z "$pb" ]]; then
    fail_test "missing or empty: $GENERIC_PLAYBOOK"
    print_summary
    exit 1
fi
if grep -qF 'kind: StatefulSet' <<< "$pb"; then
    pass_test
else
    fail_test "the existing StatefulSet stand-down is gone — has this file moved?"
fi

start_test "🔴 a pre-existing Deployment of the same name is ALSO found and scaled to zero"
if grep -qF 'register: _dep' <<< "$pb" \
    && grep -qF 'when: _dep.resources | default([]) | length > 0' <<< "$pb" \
    && [[ "$(grep -cE 'kind:\s*Deployment' <<< "$pb")" -ge 2 ]]; then
    pass_test
else
    fail_test "no distinct Deployment find+scale pair found (register: _dep, gated on _dep.resources, kind: Deployment appearing for both the lookup and the k8s_scale)" "without this, applying the Garage proxy PATCHes the real Deployment instead of standing it down - the exact collision this plan exists to avoid"
fi

start_test "the Deployment find-step is gated the same way as the StatefulSet one (failed_when: false, no crash on a clean install)"
_dep_find_block="$(grep -A8 'Find an in-cluster Deployment' <<< "$pb")"
if grep -qF 'failed_when: false' <<< "$_dep_find_block"; then
    pass_test
else
    fail_test "Deployment lookup not gated with failed_when: false" "a clean install (postgres/minio, which have no Deployment named after themselves) would error instead of no-op"
fi

print_test_section "The revert path: a Deployment scaled to 0 comes back, same as a StatefulSet does"

start_test "control: service-deployment.sh exists and still restores a StatefulSet to 1 replica"
sd="$(grep -v '^[[:space:]]*#' "$SERVICE_DEPLOYMENT" 2>/dev/null)"
if [[ -z "$sd" ]]; then
    fail_test "missing or empty: $SERVICE_DEPLOYMENT"
    print_summary
    exit 1
fi
if grep -qF 'kubectl scale statefulset "$service_id" --replicas=1' <<< "$sd"; then
    pass_test
else
    fail_test "the existing StatefulSet restore is gone — has this moved?"
fi

start_test "🔴 a Deployment scaled to 0 is ALSO restored to 1 replica on the way back in-cluster"
if grep -qF 'kubectl scale deployment "$service_id" --replicas=1' <<< "$sd"; then
    pass_test
else
    fail_test "no 'kubectl scale deployment ... --replicas=1' found" "removing garage's external-services.yaml entry would leave the real Deployment stuck at 0 replicas forever - uis deploy garage would report success while nothing runs"
fi

start_test "the Deployment restore check reads replicas via jsonpath and compares against 0, same as the StatefulSet one (not just existence)"
# Anchored on _dep_replicas specifically - "kubectl get deployment ... jsonpath=...replicas"
# and the bare jsonpath string both also appear in pre-existing, unrelated code
# (the StatefulSet restore, and the older "unmarked proxy" compat detection), so
# checking for either alone would pass even with this block deleted outright.
if grep -qF '_dep_replicas="$(kubectl get deployment' <<< "$sd" \
    && grep -qF 'jsonpath='"'"'{.spec.replicas}'"'"'' <<< "$sd" \
    && grep -qF '[[ "$_dep_replicas" == "0" ]]' <<< "$sd"; then
    pass_test
else
    fail_test "Deployment restore does not check .spec.replicas == 0" "restoring unconditionally (not just when ==0) could re-trigger a scale on every deploy, or silently no-op if the field is read wrong"
fi

print_summary
