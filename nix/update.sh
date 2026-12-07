#!/usr/bin/env nix-shell
#!nix-shell -i bash -p curl jq nix nix-prefetch-url coreutils
#
# Bumps nix/package.nix to the latest stable Prizrak-Box release.
#
# Source of truth is update-feed/stable.json on the repository's update-feed
# branch: the in-app updater reads it and the release workflow writes it, so it
# carries the version, the asset names and their SHA-256 sums. A pre-release
# does not touch that file, which is exactly the semantics a package wants.
#
# Usage: nix-shell nix/update.sh   (or: nix run nixpkgs#nix-update -- --flake)
set -euo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
pkg="$here/package.nix"
feed="https://raw.githubusercontent.com/legiz-ru/Prizrak-Box/update-feed/stable.json"

json="$(curl -fsSL "$feed")"
version="$(jq -r '.version' <<<"$json")"
current="$(sed -n 's/^  version = "\(.*\)";$/\1/p' "$pkg")"

if [ "$version" = "$current" ]; then
  echo "prizrak-box is already at $version"
  exit 0
fi
echo "bumping prizrak-box $current -> $version"

sri() {
  local hex
  hex="$(jq -r --arg a "$1" '.assets[$a].sha256 // empty' <<<"$json")"
  [ -n "$hex" ] || { echo "stable.json has no sha256 for $1" >&2; exit 1; }
  nix hash convert --hash-algo sha256 --to sri "$hex"
}

amd64="$(sri linux-amd64-aur.tar.zst)"
arm64="$(sri linux-arm64-aur.tar.zst)"

sed -i \
  -e "s|^  version = \".*\";$|  version = \"$version\";|" \
  -e "/x86_64-linux = {/,/}/ s|hash = \"sha256-[^\"]*\";|hash = \"$amd64\";|" \
  -e "/aarch64-linux = {/,/}/ s|hash = \"sha256-[^\"]*\";|hash = \"$arm64\";|" \
  "$pkg"

echo "done. verify with: nix build .#prizrak-box"
