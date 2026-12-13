#!/usr/bin/env bash
set -euo pipefail

cd -- "$(dirname -- "$0")"
build_dir=$(mktemp -d)
trap 'rm -rf -- "$build_dir"' EXIT

# The rolling release replaces its assets in place. Use the upload time
# as the package revision and verify the archive against GitHub's digest.
if ! pacman -T base-devel curl jq >/dev/null; then
    sudo pacman -S --needed --noconfirm base-devel curl jq
fi
asset=tlapm-1.6.0-pre-x86_64-linux-gnu.tar.gz
metadata=$(curl -fsSL https://api.github.com/repos/tlaplus/tlapm/releases/tags/1.6.0-pre |
    jq -er --arg name "$asset" '.assets[] | select(.name == $name) |
        [(.updated_at | fromdateiso8601), .digest] | @tsv')
read -r revision digest <<< "$metadata"
[[ $revision =~ ^[0-9]+$ && $digest =~ ^sha256:[0-9a-f]{64}$ ]] || {
    echo "Invalid release metadata for $asset" >&2
    exit 1
}
export TLAPM_REVISION=$revision TLAPM_SHA256=${digest#sha256:}
source ./PKGBUILD
if pacman -T "$pkgname>=$pkgver-$pkgrel" >/dev/null; then
    pacman -Q "$pkgname"
    exit 0
fi

cp PKGBUILD "$build_dir/"
cd "$build_dir"
makepkg --syncdeps --check --noconfirm
sudo pacman -U --needed --noconfirm "$(makepkg --packagelist)"
