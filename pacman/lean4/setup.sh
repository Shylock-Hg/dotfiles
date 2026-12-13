#!/usr/bin/env bash
set -euo pipefail

cd -- "$(dirname -- "$0")"
source ./PKGBUILD

# Avoid downloading the toolchain again or downgrading a newer installation.
if pacman -T "$pkgname>=$pkgver-$pkgrel" >/dev/null; then
    pacman -Q "$pkgname"
    exit 0
fi

sudo pacman -S --needed --noconfirm base-devel
build_dir=$(mktemp -d)
trap 'rm -rf -- "$build_dir"' EXIT
cp PKGBUILD "$build_dir/"
cd "$build_dir"
makepkg --syncdeps --check --noconfirm
sudo pacman -U --needed --noconfirm "$(makepkg --packagelist)"
