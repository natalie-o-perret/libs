#!/usr/bin/env bash
# Tags each Go module from the conventional commits that touched it since its last <dir>/vX.Y.Z tag.
# DRY_RUN=1 prints the tags instead of creating releases.
set -euo pipefail

cd "$(git rev-parse --show-toplevel)"

# On the initial import, even an existing version tag must not trigger a
# release based on the migration itself. First tags are always manual.
if [[ -n ${BEFORE_SHA:-} ]] && ! git cat-file -e "$BEFORE_SHA:go/go.work" 2>/dev/null; then
  echo "Skipping the initial Go workspace import"
  exit 0
fi

status=0
manifests=$(git ls-files -- ':(glob)go/**/go.mod' ':(exclude,glob)go/**/examples/**')
while IFS= read -r manifest; do
  [[ -n $manifest ]] || continue
  mod=${manifest%/go.mod}

  # Ignore prereleases, nested modules and tags outside this branch.
  versions=$(git tag --list "$mod/v*" --merged HEAD --sort=-v:refname)
  last=""
  while IFS= read -r tag; do
    if [[ ${tag#"$mod"/} =~ ^v[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
      last=$tag
      break
    fi
  done <<<"$versions"
  if [ -z "$last" ]; then
    echo "$mod: no $mod/v* tag yet, skipping"
    continue
  fi

  subjects=$(git log --format=%s "$last..HEAD" -- "$mod")
  bodies=$(git log --format=%b "$last..HEAD" -- "$mod")
  IFS=. read -r major minor patch <<<"${last#"$mod"/v}"

  if grep -qE '^[a-z]+(\([^)]*\))?!:' <<<"$subjects" || grep -q '^BREAKING[ -]CHANGE' <<<"$bodies"; then
    if [ "$major" -gt 0 ]; then
      echo "::error::$mod has a breaking change, it needs a /v$((major + 1)) module path and a manual tag"
      status=1
      continue
    fi
    minor=$((minor + 1)) patch=0
  elif grep -qE '^feat(\([^)]*\))?:' <<<"$subjects"; then
    minor=$((minor + 1)) patch=0
  elif grep -qE '^(fix|perf)(\([^)]*\))?:' <<<"$subjects"; then
    patch=$((patch + 1))
  else
    echo "$mod: nothing to release since $last"
    continue
  fi

  tag="$mod/v$major.$minor.$patch"
  echo "$mod: $last -> $tag"
  if [ -z "${DRY_RUN:-}" ]; then
    gh release create "$tag" --target "$(git rev-parse HEAD)" --title "$tag" --latest=false \
      --notes "$(git log --format='- %s (%h)' "$last..HEAD" -- "$mod")"
  fi
done <<<"$manifests"
exit "$status"
