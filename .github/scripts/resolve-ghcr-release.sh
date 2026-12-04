#!/usr/bin/env bash
set -Eeuo pipefail

if [[ $# -ne 3 ]]; then
  echo "Usage: bash resolve-ghcr-release.sh OWNER SOURCE_SHA OUTPUT_JSON" >&2
  exit 1
fi

owner="${1,,}"
source_sha="$2"
output="$3"

if [[ ! "$owner" =~ ^[a-z0-9][a-z0-9-]*$ ||
      ! "$source_sha" =~ ^[a-f0-9]{40}$ ]]; then
  echo "Invalid owner or source commit SHA." >&2
  exit 1
fi

for tool in curl jq sha256sum; do
  command -v "$tool" >/dev/null || {
    echo "Missing required tool: $tool" >&2
    exit 1
  }
done

services=(frontend gateway auth product cart order payment)

work_dir="$(mktemp -d)"
output_tmp=""

cleanup() {
  rm -rf -- "$work_dir"
  if [[ -n "$output_tmp" ]]; then
    rm -f -- "$output_tmp"
  fi
}
trap cleanup EXIT

accept='application/vnd.oci.image.index.v1+json'
accept+=', application/vnd.docker.distribution.manifest.list.v2+json'
accept+=', application/vnd.oci.image.manifest.v1+json'
accept+=', application/vnd.docker.distribution.manifest.v2+json'

for service in "${services[@]}"; do
  repository="$owner/freshcart-$service"
  echo "Checking $repository..."

  curl --fail --silent --show-error \
    --connect-timeout 10 --max-time 30 --retry 2 \
    "https://ghcr.io/token?service=ghcr.io&scope=repository:${repository}:pull" \
    -o "$work_dir/token.json"

  token="$(jq -er '.token | strings | select(length > 0)' \
    "$work_dir/token.json")"

  curl --fail --silent --show-error \
    --connect-timeout 10 --max-time 30 --retry 2 \
    -H "Authorization: Bearer $token" \
    -H "Accept: $accept" \
    -D "$work_dir/headers" \
    -o "$work_dir/manifest" \
    "https://ghcr.io/v2/$repository/manifests/sha-$source_sha"

  digest="$(
    awk 'tolower($1) == "docker-content-digest:" {
      gsub("\r", "", $2)
      print $2
    }' "$work_dir/headers" | tail -n 1
  )"

  calculated="sha256:$(sha256sum "$work_dir/manifest" | awk '{print $1}')"

  if [[ ! "$digest" =~ ^sha256:[a-f0-9]{64}$ ||
        "$digest" != "$calculated" ]]; then
    echo "Digest verification failed for $service." >&2
    exit 1
  fi

  image="ghcr.io/$repository:sha-$source_sha@$digest"

  jq -n \
    --arg service "$service" \
    --arg image "$image" \
    '{service: $service, image: $image}' \
    > "$work_dir/$service.json"
done

# Publish the output only after all seven images pass verification.
output_tmp="$(mktemp "${output}.tmp.XXXXXX")"


files=()
for service in "${services[@]}"; do
  files+=("$work_dir/$service.json")
done

jq -s \
  --arg sourceSha "$source_sha" \
  --arg owner "$owner" \
  '{
    sourceSha: $sourceSha,
    owner: $owner,
    images: (map({key: .service, value: .image}) | from_entries)
  }' \
  "${files[@]}" > "$output_tmp"

mv -- "$output_tmp" "$output"
output_tmp=""

echo "Verified all seven images. Release saved to: $output"
