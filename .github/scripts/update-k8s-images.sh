#!/usr/bin/env bash
set -Eeuo pipefail

if [[ $# -ne 1 ]]; then
  echo "Usage: bash update-k8s-images.sh RELEASE_JSON" >&2
  exit 1
fi

command -v jq >/dev/null || {
  echo "Missing required tool: jq" >&2
  exit 1
}

release="$1"
services=(frontend gateway auth product cart order payment)

work_dir="$(mktemp -d)"
trap 'rm -rf -- "$work_dir"' EXIT

# Keep a stable copy of the input, even if it is deploy/release.json.
cp -- "$release" "$work_dir/release.json"
release="$work_dir/release.json"

owner="$(jq -er '.owner | strings' "$release")"
source_sha="$(jq -er '.sourceSha | strings' "$release")"

if [[ ! "$owner" =~ ^[a-z0-9][a-z0-9-]*$ ||
      ! "$source_sha" =~ ^[a-f0-9]{40}$ ]]; then
  echo "Invalid release owner or source SHA." >&2
  exit 1
fi

# Require exactly the seven expected services.
jq -e '
  (.images | type == "object") and
  ((.images | keys) ==
   (["frontend","gateway","auth","product","cart","order","payment"] | sort))
' "$release" >/dev/null

# Validate and prepare every file before changing the originals.
for service in "${services[@]}"; do
  file="k8s/$service.yaml"

  image="$(jq -er --arg service "$service" \
    '.images[$service] | strings' "$release")"

  prefix="ghcr.io/$owner/freshcart-$service:sha-$source_sha@"
  digest="${image##*@}"

  if [[ ! "$digest" =~ ^sha256:[a-f0-9]{64}$ ||
        "$image" != "$prefix$digest" ]]; then
    echo "Wrong image identity for $service." >&2
    exit 1
  fi

  if [[ ! -f "$file" ]]; then
    echo "Missing file: $file" >&2
    exit 1
  fi

  if ! grep -Eq '^kind: Deployment[[:space:]]*$' "$file" ||
     ! grep -Eq "^[[:space:]]+name: ${service}-deployment[[:space:]]*$" "$file"; then
    echo "Unexpected deployment in $file." >&2
    exit 1
  fi

  image_count="$(
    awk '/^[[:space:]]*image:/ {count++}
         END {print count+0}' "$file"
  )"

  expected_count="$(
    awk '/^          image: / {count++}
         END {print count+0}' "$file"
  )"

  if [[ "$image_count" != 1 || "$expected_count" != 1 ]]; then
    echo "Unexpected image layout in $file; no files changed." >&2
    exit 1
  fi

  awk -v image="$image" '
    /^          image: / {
      print "          image: " image
      next
    }
    {print}
  ' "$file" > "$work_dir/$service.yaml"
done

# All validations passed. Write the prepared files.
for service in "${services[@]}"; do
  cp -- "$work_dir/$service.yaml" "k8s/$service.yaml"
  echo "Updated k8s/$service.yaml"
done

mkdir -p deploy
cp -- "$release" deploy/release.json

echo "Updated all seven manifests and deploy/release.json."
