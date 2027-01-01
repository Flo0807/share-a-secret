#!/usr/bin/env bash
# No database or running cluster is needed for these checks.
set -euo pipefail
cd "$(dirname "$0")/.."
docs=docs/self-hosting
for file in "$docs"/docker-{compose,swarm}/*.sh; do sh -n "$file"; done
for file in scripts/*self-hosting*.sh; do bash -n "$file"; done
node --check scripts/self-hosting-browser.mjs
export POSTGRES_PASSWORD=validation MIGRATOR_PASSWORD=validation APP_PASSWORD=validation
export SECRET_KEY_BASE=validation PHX_HOST=secrets.example.com
if APP_PASSWORD='' docker compose -f compose.example.yml config -q 2>/dev/null; then
  echo 'Compose accepted an empty application password' >&2
  exit 1
fi

docker compose -f compose.example.yml config -q
docker compose -f compose.example.yml -f "$docs/proxies/compose.proxy.yaml" config --format json |
  python3 -c '
import json, sys
services = json.load(sys.stdin)["services"]
assert not services["app"].get("ports")
assert not services["database"].get("ports")
assert {name for name, service in services.items() if "proxy" in service["networks"]} == {"app"}
'
docker compose -f "$docs/proxies/traefik/compose.yaml" config --quiet
docker stack config -c "$docs/docker-swarm/stack.yml" >/dev/null
kubeconform -strict -summary "$docs"/kubernetes/*.yaml

# Check rendered Compose aliases as well as independent workload definitions.
version=$(sed -nE 's/^ +version: "([^"]+)",/\1/p' mix.exs)
expected="ghcr.io/flo0807/share-a-secret:$version"
[[ -n "$version" ]]
for image in $(docker compose -f compose.example.yml config --images); do
  case "$image" in
    postgres:*) ;;
    *) [[ "$image" == "$expected" ]] || { echo "Unexpected Compose image: $image" >&2; exit 1; } ;;
  esac
done
python3 - "$expected" <<'PY'
from pathlib import Path
import re
import sys

expected = sys.argv[1]
docs = Path("docs/self-hosting")
for folder in ("docker-swarm", "kubernetes"):
    images = []
    for path in (docs / folder).glob("*.y*ml"):
        images += re.findall(r'^\s*image:\s*["\']?([^\s"\']+)', path.read_text(), re.M)
    if not images or any(image != expected for image in images):
        sys.exit(f"{folder} must use {expected} for migration and web workloads: {images}")
for path in [Path("README.md"), *docs.rglob("*.md")]:
    for href in re.findall(r'\]\(([^ )]+)\)', path.read_text()):
        target = href.split("#")[0]
        if target and "://" not in target and not (path.parent / target).exists():
            sys.exit(f"{path}: broken link to {href}")
PY
