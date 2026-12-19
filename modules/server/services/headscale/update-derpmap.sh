#!/usr/bin/env bash
# Refreshes derpmap.json, the pinned copy of Tailscale's DERP map that
# headscale serves (default.nix: derp.paths).
set -euo pipefail

dir=$(dirname "$(readlink -f "$0")")
url=https://controlplane.tailscale.com/derpmap/default
tmp=$(mktemp)
trap 'rm -f "$tmp"' EXIT

curl -fsSL "$url" | jq -S . >"$tmp"
regions=$(jq '.Regions | length' "$tmp")
if [ "$regions" -lt 10 ]; then
  echo "only $regions regions in $url, keeping the old file" >&2
  exit 1
fi
chmod 644 "$tmp"
mv "$tmp" "$dir/derpmap.json"
trap - EXIT
echo "derpmap.json: $regions regions"
