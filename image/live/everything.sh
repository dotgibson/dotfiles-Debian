#!/usr/bin/env bash
# image/live/everything.sh — run by setup-chroot.sh as the image's first account. Downloads
# what a finished machine otherwise fetches over its first weeks: the language runtimes from
# Core's mise list, then Neovim's plugins, parsers, language servers, formatters, linters
# and debuggers. Any gap fails the build.
set -euo pipefail

repo="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
share=/opt/dotgibson/share
# Installed under their real path, not the links in the home directory: launchers and
# Python environments have the path they were installed at written into them.
export MISE_DATA_DIR="$share/mise" RUSTUP_HOME="$share/rustup" CARGO_HOME="$share/cargo" MISE_YES=1

cd
echo "== runtimes (GitHub token: ${MISE_GITHUB_TOKEN:+yes})"
mise install || mise install   # one retry, for a download that dropped
missing="$(mise ls --missing 2>/dev/null)"
[[ -z "$missing" ]] || { echo "everything.sh: runtimes missing: $missing" >&2; exit 1; }
mise exec rust -- rustup component add rustfmt clippy rust-analyzer
mise exec rust -- rustup component remove rust-docs || true   # 600 MB of offline HTML
unset MISE_GITHUB_TOKEN

# Appended, so Mason builds its Python tools on Debian's python3 and not on mise's, which
# `mise upgrade` replaces.
PATH="$PATH:$(mise bin-paths | paste -sd:)"
export PATH
echo "== Neovim"
XDG_DATA_HOME="$share" nvim --headless -c "luafile $repo/image/live/editor.lua"
du -sh "$share"/*
