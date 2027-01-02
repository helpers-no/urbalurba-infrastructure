#!/usr/bin/env python3
"""Turn a NAIS application file into the files UIS deploys.

    nais-convert.py --app-dir <folder with .nais/app.yaml> --image <image> --out <folder>

Every field is either made, left out and said why, or refused. If anything is
refused, nothing is written and the exit code is 1. Needs PyYAML only: no cluster.
"""
import argparse
import os
import re
import sys

import yaml

SKIP_TEMPLATES = ("app.yaml",)
NAME = re.compile(r"^[a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?$")


class Refused(Exception):
    pass


def render(text, variables):
    """The part of Handlebars the NAIS files use: {{name}} and {{#each}}."""
    def each(match):
        name, alias, body = match.group(1), match.group(2) or "this", match.group(3)
        items = variables.get(name)
        if not isinstance(items, list):
            raise Refused("{{#each %s}}: '%s' is not a list in the variables" % (name, name))
        return "".join(re.sub(r"\{\{\s*%s\s*\}\}" % re.escape(alias), lambda _: str(item), body)
                       for item in items)

    text = re.sub(r"[ \t]*\{\{#each\s+(\w+)(?:\s+as\s+\|(\w+)\|)?\s*\}\}\n?(.*?)[ \t]*\{\{/each\}\}\n?",
                  each, text, flags=re.S)

    def value(match):
        name = match.group(1).strip()
        if name not in variables:
            raise Refused("{{%s}} has no value; give --var %s=..." % (name, name))
        return str(variables[name])

    return re.sub(r"\{\{([^{}]*)\}\}", value, text)


def probe(spec, port):
    extra = set(spec) - {"path", "port", "initialDelay", "timeout", "periodSeconds", "failureThreshold"}
    if extra:
        raise Refused("probe fields not supported: " + ", ".join(sorted(extra)))
    out = {"httpGet": {"path": spec["path"], "port": spec.get("port", port)}}
    for ours, theirs in (("initialDelaySeconds", "initialDelay"), ("timeoutSeconds", "timeout"),
                         ("periodSeconds", "periodSeconds"), ("failureThreshold", "failureThreshold")):
        if theirs in spec:
            out[ours] = spec[theirs]
    return out


def convert(doc, beside, image):
    """doc: the Application. beside: the other documents in .nais/."""
    notes = []
    refused = []
    meta = doc.get("metadata") or {}
    name = str(meta.get("name", ""))
    if not NAME.match(name):
        raise Refused("metadata.name '%s' cannot be used as a name" % name)
    spec = dict(doc.get("spec") or {})
    if meta.get("labels"):
        notes.append("metadata.labels left out: %s." % ", ".join(sorted(meta["labels"])))
    if meta.get("namespace") and meta["namespace"] != name:
        notes.append("metadata.namespace '%s' left out: each app gets a namespace with its own name."
                     % meta["namespace"])

    # Secrets that a file beside the app would have made.
    unmade = set()
    for other in beside:
        kind = other.get("kind")
        if kind == "ApiToken":
            unmade.add((other.get("spec") or {}).get("secretName"))
            notes.append("ApiToken (Unleash) left out: UIS has no Unleash.")
        else:
            refused.append("kind %s" % kind)

    port = spec.pop("port", 8080)
    spec.pop("image", None)
    container = {"name": name, "image": image, "ports": [{"containerPort": port}]}
    pod = {}
    annotations = {}

    env = {"NAIS_APP_NAME": name, "NAIS_NAMESPACE": name, "NAIS_CLUSTER_NAME": "uis",
           "PORT": str(port), "BIND_ADDRESS": "0.0.0.0:%s" % port}
    env = {k: {"name": k, "value": v} for k, v in env.items()}
    for item in spec.pop("env", None) or []:
        # Kubernetes takes only text; a YAML number or true must be written as one.
        if isinstance(item.get("value"), bool):
            item = dict(item, value=str(item["value"]).lower())
        elif "value" in item:
            # "value:" with nothing after it is empty, not the word None.
            item = dict(item, value="" if item["value"] is None else str(item["value"]))
        env[item["name"]] = item
    container["env"] = list(env.values())

    # First in the list, so the app's own env can refer to them as $(NAME).
    database_env = []
    database = None
    gcp = spec.pop("gcp", None) or {}
    refused.extend("spec.gcp.%s" % k for k in gcp if k != "sqlInstances")
    instances = gcp.get("sqlInstances") or []
    if instances:
        instance = instances[0]
        databases = instance.get("databases") or [{"name": instance.get("name", name)}]
        if len(instances) > 1 or len(databases) > 1:
            refused.append("more than one database")
        elif not str(instance.get("type", "POSTGRES_")).startswith("POSTGRES_"):
            refused.append("a database that is not PostgreSQL (%s)" % instance["type"])
        else:
            prefix = databases[0].get("envVarPrefix") or "NAIS_DATABASE_%s_%s" % (name, databases[0]["name"])
            prefix = prefix.upper().replace("-", "_")
            if not re.match(r"^[A-Z][A-Z0-9_]*$", prefix):
                refused.append("envVarPrefix '%s'" % prefix)
            for key in ("HOST", "PORT", "DATABASE", "USERNAME", "PASSWORD", "URL", "JDBC_URL"):
                variable = "%s_%s" % (prefix, key)
                database_env.append({"name": variable, "valueFrom": {"secretKeyRef": {
                    "name": name + "-db", "key": variable}}})
            database = {"apiVersion": "v1", "kind": "ConfigMap",
                        "metadata": {"name": "database",
                                     "labels": {"uis.sovereignsky.no/database": "postgresql"}},
                        "data": {"envPrefix": prefix}}
            notes.append("A database in the shared PostgreSQL (database.yaml): UIS makes it after the "
                         "push, for an app added with 'uis argocd register'.")
            left = sorted((set(instance) - {"name", "type", "databases"}))
            if left or "type" in instance:
                notes.append("database settings left out: %s (UIS's own PostgreSQL version is used, "
                             "asked for: %s)." % (", ".join(left) or "none", instance.get("type", "any")))
    if database_env:
        own = {e["name"] for e in container["env"]}
        container["env"] = [e for e in database_env if e["name"] not in own] + container["env"]

    sources = []
    for item in spec.pop("envFrom", None) or []:
        if set(item) != {"secret"}:
            refused.append("envFrom." + ",".join(sorted(item)))
        elif item["secret"] in unmade:
            notes.append("envFrom secret '%s' left out: it would come from a file that is left out."
                         % item["secret"])
        else:
            sources.append({"secretRef": {"name": item["secret"]}})
            notes.append("The secret '%s' must exist in namespace '%s' before the app can start."
                         % (item["secret"], name))
    if sources:
        container["envFrom"] = sources

    if "command" in spec:
        container["command"] = spec.pop("command")
    if "resources" in spec:
        container["resources"] = spec.pop("resources")
    for theirs, ours in (("liveness", "livenessProbe"), ("readiness", "readinessProbe"),
                         ("startup", "startupProbe")):
        if theirs in spec:
            container[ours] = probe(spec.pop(theirs), port)
    if "terminationGracePeriodSeconds" in spec:
        pod["terminationGracePeriodSeconds"] = spec.pop("terminationGracePeriodSeconds")

    security = {}
    for key, value in (meta.get("annotations") or {}).items():
        if key in ("nais.io/run-as-user", "nais.io/run-as-group"):
            security["runAsUser" if key.endswith("user") else "runAsGroup"] = int(value)
        else:
            notes.append("annotation %s left out." % key)
    if security:
        pod["securityContext"] = security

    volumes, mounts = [], []
    for i, item in enumerate(spec.pop("filesFrom", None) or []):
        if "emptyDir" not in item:
            refused.append("filesFrom." + ",".join(sorted(set(item) - {"mountPath"})))
            continue
        volumes.append({"name": "files-%d" % i, "emptyDir": item["emptyDir"] or {}})
        mounts.append({"name": "files-%d" % i, "mountPath": item["mountPath"]})
    if volumes:
        pod["volumes"] = volumes
        container["volumeMounts"] = mounts

    prometheus = spec.pop("prometheus", None) or {}
    if prometheus.get("enabled"):
        annotations = {"prometheus.io/scrape": "true",
                       "prometheus.io/path": str(prometheus.get("path", "/metrics")),
                       "prometheus.io/port": str(prometheus.get("port", port))}

    replicas = spec.pop("replicas", None)
    scaler = None
    if replicas is None:
        low = high = 1
        notes.append("replicas not given: one copy (NAIS would run two to four).")
    else:
        low = replicas.get("min", replicas.get("max", 1))
        high = replicas.get("max", low)
        if set(replicas) - {"min", "max", "cpuThresholdPercentage"}:
            refused.append("replicas.scalingStrategy")

    if spec.pop("ingresses", None):
        notes.append("ingresses replaced: UIS gives the app the address http://%s.<your domain>." % name)
    if spec.pop("observability", None):
        notes.append("observability left out: UIS adds no automatic traces or log routing.")

    signposts = []
    policy = spec.pop("accessPolicy", None)
    if policy:
        notes.append("accessPolicy limits left out: everybody on this server can call this app.")
        for rule in (policy.get("outbound") or {}).get("rules") or []:
            target = rule.get("application")
            if target and target != "*" and target != name and NAME.match(target):
                # In UIS an app's namespace is its own name, whatever the file says.
                if rule.get("namespace") not in (None, target):
                    notes.append("namespace '%s' of the rule for '%s' left out: UIS finds an app by its name."
                                 % (rule["namespace"], target))
                signposts.append({"apiVersion": "v1", "kind": "Service",
                                  "metadata": {"name": target},
                                  "spec": {"type": "ExternalName",
                                           "externalName": "%s.%s.svc.cluster.local" % (target, target)}})
                notes.append("http://%s leads to the app '%s', when that app is deployed." % (target, target))

    refused.extend(sorted("spec.%s" % k for k in spec))
    if refused:
        raise Refused("not supported: " + ", ".join(refused))

    container_spec = dict(pod, containers=[container])
    template = {"metadata": {"labels": {"app": name}}, "spec": container_spec}
    if annotations:
        template["metadata"]["annotations"] = annotations
    deployment = {"apiVersion": "apps/v1", "kind": "Deployment",
                  "metadata": {"name": name, "labels": {"app": name}},
                  "spec": {"selector": {"matchLabels": {"app": name}}, "template": template}}
    if low == high:
        deployment["spec"]["replicas"] = low
    else:
        scaler = {"apiVersion": "autoscaling/v2", "kind": "HorizontalPodAutoscaler",
                  "metadata": {"name": name},
                  "spec": {"scaleTargetRef": {"apiVersion": "apps/v1", "kind": "Deployment", "name": name},
                           "minReplicas": low, "maxReplicas": high,
                           "metrics": [{"type": "Resource", "resource": {"name": "cpu", "target": {
                               "type": "Utilization",
                               "averageUtilization": (replicas or {}).get("cpuThresholdPercentage", 50)}}}]}}
    service = {"apiVersion": "v1", "kind": "Service", "metadata": {"name": name},
               "spec": {"selector": {"app": name}, "ports": [{"port": 80, "targetPort": port}]}}

    files = {"deployment.yaml": [deployment], "service.yaml": [service]}
    if database:
        files["database.yaml"] = [database]
    if scaler:
        files["autoscaler.yaml"] = [scaler]
    if signposts:
        files["signposts.yaml"] = signposts
    files["kustomization.yaml"] = [{"apiVersion": "kustomize.config.k8s.io/v1beta1",
                                    "kind": "Kustomization", "resources": sorted(files)}]
    return name, files, notes


def load(app_dir, variables):
    nais = os.path.join(app_dir, ".nais")
    main = os.path.join(nais, "app.yaml")
    if not os.path.isfile(main):
        raise Refused("no .nais/app.yaml in " + app_dir)
    values = {}
    dev = os.path.join(nais, "dev.yaml")
    if os.path.isfile(dev):
        with open(dev) as handle:
            values.update(yaml.safe_load(handle) or {})
    values.update(variables)

    application, beside = None, []
    for entry in sorted(os.listdir(nais)):
        if not entry.endswith((".yaml", ".yml")) or entry == "dev.yaml":
            continue
        with open(os.path.join(nais, entry)) as handle:
            text = handle.read()
        # Files beside the app name the namespace, which is the app's own here.
        found = re.search(r'^\s*name:\s*"?([a-z0-9-]+)"?', text, re.M)
        local = dict({"namespace": found.group(1) if found else ""}, **values)
        for doc in yaml.safe_load_all(render(text, local)):
            if not doc:
                continue
            if doc.get("kind") == "Application":
                if application is not None:
                    raise Refused("more than one Application in .nais/")
                application = doc
            else:
                beside.append(doc)
    if application is None:
        raise Refused("no kind: Application in .nais/")
    return application, beside


def main():
    parser = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    parser.add_argument("--app-dir", required=True)
    parser.add_argument("--image", required=True)
    parser.add_argument("--out", required=True)
    parser.add_argument("--var", action="append", default=[], metavar="NAME=VALUE")
    args = parser.parse_args()
    variables = dict(v.split("=", 1) for v in args.var)
    variables["image"] = args.image
    try:
        application, beside = load(args.app_dir, variables)
        name, files, notes = convert(application, beside, args.image)
    except (Refused, yaml.YAMLError, KeyError, ValueError, TypeError) as error:
        print("REFUSED, nothing written: %s" % error, file=sys.stderr)
        return 1

    os.makedirs(args.out, exist_ok=True)
    for filename, docs in files.items():
        with open(os.path.join(args.out, filename), "w") as handle:
            yaml.safe_dump_all(docs, handle, sort_keys=False)
    report = "# %s, made from .nais/ by nais-convert\n\n%s\n" % (name, "".join("- %s\n" % n for n in notes))
    with open(os.path.join(args.out, "NOTES.md"), "w") as handle:
        handle.write(report)
    print(report)
    return 0


if __name__ == "__main__":
    sys.exit(main())
