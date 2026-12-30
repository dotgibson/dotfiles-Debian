#!/usr/bin/env bash
# image/build.sh — build the bootable dotgibson image: Debian 13 with this repo's own
# `bootstrap.sh --desktop` already run, plus an installer.
#
#   sudo ./image/build.sh [output-dir]     # default: ./image/out
#
# Needs root on a Debian 13 host, or Docker on anything else x86-64 (it re-runs itself in a
# debian:trixie container). Wants about 40 GB free. The image holds the commit that is
# checked out, never the uncommitted edits around it.
#
# NOTHING HERE IS A SECOND INSTALLER. The shell, the tools and the desktop come from
# bootstrap.sh; image/live/ adds only what a machine booted from a file needs on top.
set -euo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
repo="$(dirname "$here")"
out="${1:-$here/out}"
mkdir -p "$out"
out="$(cd "$out" && pwd)"

[[ "$(uname -m)" == x86_64 ]] || { echo "build.sh: x86-64 only (this recipe's boot files are)" >&2; exit 1; }
codename="$(. /etc/os-release && echo "${VERSION_CODENAME:-}")"
if [[ "$codename" != trixie ]]; then
  command -v docker >/dev/null 2>&1 || { echo "build.sh: needs Debian 13 or Docker" >&2; exit 1; }
  # --privileged: live-build mounts /proc and /sys inside the tree it is building.
  exec docker run --rm --privileged -v "$repo:/src:ro" -v "$out:/out" -v /work \
    -e WORK=/work -e MISE_GITHUB_TOKEN debian:trixie bash /src/image/build.sh /out
fi
((EUID == 0)) || { echo "build.sh: run it with sudo" >&2; exit 1; }

export DEBIAN_FRONTEND=noninteractive
apt-get update -qq
apt-get install -y -qq --no-install-recommends live-build git ca-certificates curl librsvg2-bin \
  apt-utils xorriso squashfs-tools mtools dosfstools grub-pc-bin grub-efi-amd64-bin \
  fonts-jetbrains-mono

work="${WORK:-$(mktemp -d /var/tmp/dotgibson-image.XXXXXX)}"
cd "$work"

lb config noauto \
  --distribution trixie --architectures amd64 \
  --archive-areas "main contrib non-free-firmware" \
  --apt-recommends false --apt-indices false \
  --firmware-chroot false --firmware-binary false \
  --debian-installer none --memtest none --win32-loader false \
  --chroot-squashfs-compression-type zstd \
  --binary-images iso-hybrid --bootloaders "grub-pc,grub-efi" \
  --iso-application dotgibson --iso-publisher dotgibson --iso-volume dotgibson \
  --image-name dotgibson \
  --bootappend-live "boot=live components quiet username=gibson user-fullname=dotgibson hostname=dotgibson locales=en_US.UTF-8"

cp "$here"/live/*.list.* config/package-lists/
cp -rT "$here/live/files" config/includes.chroot_after_packages
install -m 0755 "$here/live/setup-chroot.sh" config/hooks/normal/9000-dotgibson.hook.chroot

# Optional: a GitHub token for mise's downloads, whose release and attestation lookups share
# GitHub's 60 anonymous requests an hour with everyone behind the same address (CI's runners
# run out). It is handed to the hooks as an environment variable, never as a file inside.
if [[ -n "${MISE_GITHUB_TOKEN:-}" ]]; then
  (umask 077; echo "MISE_GITHUB_TOKEN=$MISE_GITHUB_TOKEN" >config/environment.chroot)
fi

# This repo at the checked-out commit, as every new account's own git checkout. A private
# HOME, because git refuses a repository another user owns until told otherwise.
dest="$work/config/includes.chroot_after_packages/etc/skel/code/dotgibson/dotfiles-Debian"
githome="$(mktemp -d)"
HOME="$githome" git config --global --add safe.directory '*'
HOME="$githome" git init -q -b main "$dest"
HOME="$githome" git -C "$dest" fetch -q --depth 1 "file://$repo" HEAD
HOME="$githome" git -C "$dest" reset -q --hard FETCH_HEAD
HOME="$githome" git -C "$dest" remote add origin https://github.com/dotgibson/dotfiles-Debian.git
rm -rf "$githome"

# The boot menu: live-build's own, with our picture and without its title. Files here are
# laid over /usr/share/live/build/bootloaders/grub-pc, for BIOS and UEFI alike.
menu=config/bootloaders/grub-pc
mkdir -p "$menu/live-theme"
sed 's/^title-text:.*/title-text: ""/' \
  /usr/share/live/build/bootloaders/grub-pc/live-theme/theme.txt >"$menu/live-theme/theme.txt"
# live-build's menu waits for a key; a machine with no keyboard at hand should still start.
{ cat /usr/share/live/build/bootloaders/grub-pc/config.cfg; echo 'set timeout=10'; } >"$menu/config.cfg"
# The organization's mark, on the mark's own background so the two are one surface.
# logo.svg is dotfiles-web's public/logo.svg, unchanged.
cp "$here/live/logo.svg" logo.svg
logo_bg="$(sed -n 's/.*<rect .*fill="\(#[0-9a-f]*\)".*/\1/p' logo.svg)"
fg="$(sed -n 's/^foreground *= *"\(#[0-9a-f]*\)".*/\1/p' "$repo/core/linux-desktop/alacritty/alacritty.toml" | head -1)"
sed -e "s/@BG@/${logo_bg:?}/" -e "s/@FG@/${fg:?}/" "$here/live/splash.svg" >splash.svg
rsvg-convert -w 800 -h 600 splash.svg -o "$menu/splash.png"

lb build
iso="$(find . -maxdepth 1 -name '*.iso' -print -quit)"
[[ -n "$iso" ]] || { echo "build.sh: live-build finished without an image" >&2; exit 1; }
install -m 0644 "$iso" "$out/dotgibson-amd64.iso"
(cd "$out" && sha256sum dotgibson-amd64.iso | tee dotgibson-amd64.iso.sha256)
ls -lh "$out"
