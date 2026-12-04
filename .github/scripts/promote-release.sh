#!/usr/bin/env bash
set -Eeuo pipefail

if [[ $# -ne 1 ]]; then
  echo "Usage: bash promote-release.sh RELEASE_JSON" >&2
  exit 1
fi

if [[ "${GITHUB_ACTIONS:-}" != true ||
      "${GITHUB_REF:-}" != refs/heads/main ]]; then
  echo "Run this script only in GitHub Actions on main." >&2
  exit 1
fi

: "${GITHUB_SHA:?Missing GITHUB_SHA}"
: "${GITHUB_REPOSITORY_OWNER:?Missing repository owner}"

release="$(realpath "$1")"
root="$(git rev-parse --show-toplevel)"
cd "$root"

source_sha="$(jq -er '.sourceSha | strings' "$release")"
owner="$(jq -er '.owner | strings' "$release")"

if [[ "$source_sha" != "$GITHUB_SHA" ||
      "$owner" != "${GITHUB_REPOSITORY_OWNER,,}" ]]; then
  echo "Release does not belong to this workflow revision." >&2
  exit 1
fi

if [[ "$(git rev-parse HEAD)" != "$GITHUB_SHA" ]]; then
  echo "Checkout does not match the tested commit." >&2
  exit 1
fi

if [[ -n "$(git status --porcelain)" ]]; then
  echo "Working tree must be clean before promotion." >&2
  exit 1
fi

git fetch origin refs/heads/main
latest_main="$(git rev-parse FETCH_HEAD)"

if [[ "$latest_main" != "$GITHUB_SHA" ]]; then
  echo "Skipping: main changed while CI was running."
  exit 0
fi

bash .github/scripts/update-k8s-images.sh "$release"

services=(frontend gateway auth product cart order payment)
files=(deploy/release.json)

for service in "${services[@]}"; do
  files+=("k8s/$service.yaml")
done

git add -- "${files[@]}"
git diff --cached --check

if git diff --cached --quiet; then
  echo "Images are already up to date."
  exit 0
fi

git \
  -c user.name='github-actions[bot]' \
  -c user.email='41898282+github-actions[bot]@users.noreply.github.com' \
  commit -m "Deploy images from ${GITHUB_SHA:0:12}"

# A normal push rejects a conflicting update to main. Never force-push.
git push origin HEAD:refs/heads/main

echo "Published the image release to main."
