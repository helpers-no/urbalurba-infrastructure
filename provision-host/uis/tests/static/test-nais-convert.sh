#!/bin/bash
# nais-convert makes what it can, says what it leaves out, and writes nothing
# when it refuses (urb-agents#3096).
set -u
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../../../.." && pwd)"
C="$ROOT/provision-host/uis/lib/nais-convert.py"
python3 -c 'import yaml' 2>/dev/null || { echo "SKIP: no PyYAML"; exit 0; }
T="$(mktemp -d)"; trap 'rm -rf "$T"' EXIT
fail=0
check() { if eval "$2"; then echo "PASS: $1"; else echo "FAIL: $1"; fail=1; fi; }

app() { mkdir -p "$T/$1/.nais"; cat > "$T/$1/.nais/app.yaml"; }
app ok <<'YAML'
apiVersion: nais.io/v1alpha1
kind: Application
metadata: { name: shop }
spec:
  image: {{image}}
  port: 8080
  env:
    - { name: DEBUG, value: true }
  replicas: { min: 1, max: 3 }
  accessPolicy:
    outbound:
      rules:
        - application: stock
  ingresses:
  {{#each ingresses as |url|}}
    - {{url}}
  {{/each}}
YAML
printf 'ingresses:\n- "https://shop.example.com"\n' > "$T/ok/.nais/dev.yaml"
app kafka <<'YAML'
apiVersion: nais.io/v1alpha1
kind: Application
metadata: { name: shop }
spec: { image: x, kafka: { pool: a } }
YAML

app db <<'YAML'
apiVersion: nais.io/v1alpha1
kind: Application
metadata: { name: shop }
spec:
  image: x
  gcp:
    sqlInstances:
      - name: shop
        type: POSTGRES_16
        tier: db-f1-micro
        databases: [ { name: goods, envVarPrefix: DB } ]
YAML
app review <<'YAML'
apiVersion: nais.io/v1alpha1
kind: Application
metadata: { name: shop, namespace: team, labels: { team: a }, annotations: { other.io/x: "1" } }
spec:
  image: x
  env:
    - name: EMPTY
      value:
  accessPolicy:
    outbound:
      rules:
        - { application: stock, namespace: teamb }
YAML
run() { python3 "$C" --app-dir "$T/$1" --image img:1 --out "$T/out-$1" >"$T/$1.log" 2>&1; }
check "an ordinary file converts" "run ok"
check "the image is the one given" "grep -q 'image: img:1' '$T/out-ok/deployment.yaml'"
check "a true stays text" "grep -q \"value: 'true'\" '$T/out-ok/deployment.yaml'"
check "min and max differ: a scaler" "grep -q 'maxReplicas: 3' '$T/out-ok/autoscaler.yaml'"
check "the signpost points to the other app" "grep -q 'externalName: stock.stock.svc.cluster.local' '$T/out-ok/signposts.yaml'"
check "what is left out is said" "grep -q 'accessPolicy limits left out' '$T/out-ok/NOTES.md'"
cp -r "$T/out-ok" "$T/first"; run ok
check "the same input gives the same files" "diff -r '$T/first' '$T/out-ok'"
check "an unsupported field is refused by name" "! run kafka && grep -q 'spec.kafka' '$T/kafka.log'"
check "and nothing is written" "[[ ! -e '$T/out-kafka' ]]"
check "a database converts" "run db"
check "the app reads it from the secret configure makes" "grep -q 'key: DB_JDBC_URL' '$T/out-db/deployment.yaml' && grep -q 'name: shop-db' '$T/out-db/deployment.yaml'"
check "the database is declared for UIS to make" "grep -q 'uis.sovereignsky.no/database: postgresql' '$T/out-db/database.yaml' && grep -q 'envPrefix: DB' '$T/out-db/database.yaml' && grep -q database.yaml '$T/out-db/kustomization.yaml'"
check "a rule's namespace is not used" "run review && grep -q 'externalName: stock.stock.svc' '$T/out-review/signposts.yaml'"
check "labels, namespace and annotations are said" "grep -q 'metadata.labels' '$T/out-review/NOTES.md' && grep -q \"metadata.namespace 'team'\" '$T/out-review/NOTES.md' && grep -q 'other.io/x' '$T/out-review/NOTES.md'"
check "an empty value stays empty" "! grep -q 'None' '$T/out-review/deployment.yaml'"
exit $fail
