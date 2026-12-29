#!/usr/bin/env bash
# Keep a slow regional mirror from consuming the entire CI job. Only
# interrupt downloads, never dpkg. Use the runner's signed Ubuntu sources.
set -euo pipefail

source_list=/etc/apt/sources.list.d/ubuntu.sources
opts=()
if [[ -f $source_list ]] && grep -q '://azure\.archive\.ubuntu\.com/ubuntu' "$source_list"; then
  if sudo timeout -k 15s 90s apt-get update -qq &&
     sudo timeout -k 15s 180s apt-get install -y --download-only "$@"; then
    sudo apt-get install -y "$@"
    exit
  fi

  # Preserve release suites, components and keyrings. Limit the override
  # to this invocation and keep other package indexes intact.
  echo "::notice::Retrying Ubuntu downloads from the primary archive"
  mirror=$(mktemp --suffix=.sources)
  trap 'rm -f "$mirror"' EXIT
  sed -E 's|https?://azure\.archive\.ubuntu\.com/ubuntu|https://archive.ubuntu.com/ubuntu|g' "$source_list" > "$mirror"
  opts=(-o "Dir::Etc::sourcelist=$mirror" -o 'Dir::Etc::sourceparts=-')
fi
sudo apt-get "${opts[@]}" update --no-list-cleanup -qq
sudo apt-get "${opts[@]}" install -y "$@"
