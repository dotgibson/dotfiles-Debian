#!/usr/bin/env bash
# dotfiles-Debian/bootstrap.sh
# ──────────────────────────────────────────────────────────────────────────────
# Provision a Debian-family box (Ubuntu 24.04 LTS, Debian, Kali — desktop, server or WSL)
# and wire up dotfiles. Idempotent — safe to re-run. This is the OS-NATIVE layer; Core
# (zsh/tmux/nvim/git) is vendored under core/ and symlinked in via core/lib/bootstrap-lib.sh.
#
# THE DRIVER FORM (dotgibson/dotfiles-core#976, #986). The shared half of a bootstrap — the
# flags, the escalator, the sudo keepalive, the Core symlink surface, the OS overlays, the
# managed ~/.zshrc loader, the login shell, the closing report — is core/lib/bootstrap-lib.sh
# :: blib_main, ONE definition instead of a copy per repo. This file declares what it is,
# defines the hooks that are genuinely Debian's (the OS guard + preflight, the apt
# provisioning with its tiered package list and pinned out-of-band installs, the dry-run
# preview, the distro-tier capability re-link, the shadowed-tools report, the repo flags),
# and hands over. `--help` prints both halves; the driver's flags are documented at the driver.
# ──────────────────────────────────────────────────────────────────────────────
set -euo pipefail

DOTFILES="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# Read by blib_main in the sourced lib (shellcheck does not follow into it).
# shellcheck disable=SC2034
CONFIG="${XDG_CONFIG_HOME:-$HOME/.config}"
DO_UPGRADE=1
DO_UNATTENDED=1
FORCE_OS=0
DO_DESKTOP=0

# ── core/ subtree present? (inline: can't source a lib out of core/ before this) ─
# Validate the SPECIFIC paths we depend on (zsh modules + the two libs sourced
# next) so a missing/partial subtree fails HERE with a precise message, not later
# with a cryptic `source: No such file`.
for _req in core/zsh/loader.zsh core/lib/ux.sh core/lib/bootstrap-lib.sh; do
  if [[ ! -e "$DOTFILES/$_req" ]]; then
    echo "vendored core/ missing or incomplete (need $_req). To populate it:" >&2
    echo "  make sync          # in dotfiles-core — the fan-out that also stamps core.lock" >&2
    echo "If core/ does not exist AT ALL the fan-out skips this repo; do the one-time" >&2
    echo "vendor first, from a RELEASED TAG (never main, or core-integrity reports the" >&2
    echo "fresh tree as TAMPERED), then sync:" >&2
    echo "  git subtree add --prefix=core <dotfiles-core remote> refs/tags/v7 --squash" >&2
    exit 1
  fi
done
unset _req

# Shared bash UX palette + provisioning scaffold (vendored under core/lib).
# shellcheck source=core/lib/ux.sh
source "$DOTFILES/core/lib/ux.sh"
# shellcheck source=core/lib/bootstrap-lib.sh
source "$DOTFILES/core/lib/bootstrap-lib.sh"
# The distro tier for install/packages.txt (ubuntu / debian / kali). Sits in FRONT of
# Core's blib_read_pkgs rather than replacing it — see scripts/pkg-filter.sh's header.
# shellcheck source=scripts/pkg-filter.sh
source "$DOTFILES/scripts/pkg-filter.sh"
# have_current_tool — the presence guard every out-of-band install below is gated on,
# and the `# min:` floor it honours. Sourced rather than inlined so test/check-tool-floors.sh
# can exercise it directly: provision() is run by no CI job here, which is exactly how the
# version-blind version of this guard shipped green. See scripts/tool-floor.sh's header.
# shellcheck source=scripts/tool-floor.sh
source "$DOTFILES/scripts/tool-floor.sh"


# ── what this repo is (read by blib_main) ─────────────────────────────────────
# shellcheck disable=SC2034
BOOTSTRAP_NAME="Debian"
# shellcheck disable=SC2034
BOOTSTRAP_OS=debian # → blib_link_os_layer: os/debian.{zsh,conf,gitconfig,capabilities}

# ── hooks (called by blib_main, in its order; shellcheck cannot see that) ─────
# shellcheck disable=SC2329
bootstrap_usage() {
  cat <<'EOF'
bootstrap.sh — provision a Debian-family box (Ubuntu 24.04 LTS) and wire up dotfiles.
Idempotent: safe to re-run.

  ./bootstrap.sh --no-upgrade     apt update, but skip the full-upgrade
  ./bootstrap.sh --no-unattended  don't configure unattended-upgrades (never configured on Kali)
  ./bootstrap.sh --force-os       run on a Debian-LIKE distro (Mint, Pop!_OS, Raspbian)
  ./bootstrap.sh --desktop        also install + link the desktop layer (i3, polybar, picom,
                                  alacritty, xrdp) — see desktop/README.md

Env:
  BLIB_SU   privilege escalator; auto-resolved (empty as root, else sudo, else doas).
            Set explicitly to override, e.g. BLIB_SU=doas or BLIB_SU= to run as root.
EOF
}
# shellcheck disable=SC2329
bootstrap_flag() {
  case "$1" in
  --no-upgrade) DO_UPGRADE=0 ;;
  --no-unattended) DO_UNATTENDED=0 ;;
  --force-os) FORCE_OS=1 ;;
  --desktop) DO_DESKTOP=1 ;;
  *) return 1 ;;
  esac
  return 0
}

# ── deferred failures ─────────────────────────────────────────────────────────
# Many steps below are deliberately best-effort (`|| true` / a warning): a rate-limited
# GitHub API or a vendor repo that is down must not strand the rest of a fresh box. But a
# script that then prints "complete" and exits 0 regardless means a machine missing half
# its tools reports success. Record each miss and report them together at the end (and
# exit non-zero under --strict).
# note_fail — a thin shim over Core's blib_note_fail, which records into BLIB_FAILED and
# warns exactly as this used to. blib_failures_report prints the tally at the end, so the
# failures the shared lib records ITSELF (the tpm clone, blib_install_system_file) now
# land in the same report instead of being dropped on the floor.
note_fail() { blib_note_fail "$@"; }

# A SECOND list, deliberately not BLIB_FAILED. When apt has a tool at a version below
# the floor Core needs, the pinned build installs over it and that step SUCCEEDS — so
# counting it as a failure would be a lie, and --strict would start failing boxes that
# are fine. But the apt package stays on the machine and will keep answering the
# presence guard on every future run, so it cannot be silent either. It gets its own
# heading in the closing report.
SHADOWED_TOOLS=()
note_shadow() {
  SHADOWED_TOOLS+=("$1")
  blib_warn "$1"
}

# ── the OS guard + preflight, as ONE hook: refuse the wrong box before anything runs ──
# Parse the ID= / ID_LIKE= KEYS rather than grepping the whole file for "debian": a bare
# `grep -qi debian /etc/os-release` matches any incidental substring (a HOME_URL, a
# PRETTY_NAME) and would sail a wholly unrelated distro past the guard.
#
# ubuntu, debian and kali are ALL first-class here — the repo is named for the family, and
# CI proves ubuntu:24.04 (the LTS target), debian:trixie (so an Ubuntu-only assumption or a
# PPA reds a PR), and kalilinux/kali-rolling. Kali joined when dotfiles-Offense shed its
# OS-native half to become a pure Role layer: the offensive repo now stacks ON this one
# rather than carrying a duplicate apt layer of its own.
#
# Kali is the reason install/packages.txt is distro-tiered. It is a rolling sid derivative
# while noble froze in April 2024, so a package this repo must fetch out-of-band on Ubuntu
# is frequently just in apt on Kali — see the `# only:` / `# skip:` annotations there and
# the apt-first checks around verified_install below.
#
# OTHER derivatives (Mint, Pop!_OS, Raspbian) still report ID_LIKE=debian and still need
# --force-os: they are legitimate but DELIBERATELY untested, because their package sets and
# release cadence differ from the three we actually prove in CI.
_osr_field() { # <KEY> — the unquoted value of KEY in /etc/os-release ("" when absent)
  [[ -r /etc/os-release ]] || return 0
  sed -n "s/^$1=//p" /etc/os-release | head -1 | tr -d '"'"'"
}
OS_ID="$(_osr_field ID)"
OS_ID_LIKE="$(_osr_field ID_LIKE)"
os_guard() {
  if [[ "$OS_ID" != ubuntu && "$OS_ID" != debian && "$OS_ID" != kali ]]; then
    if [[ " $OS_ID_LIKE " == *" debian "* ]]; then
      if ((FORCE_OS)); then
        blib_warn "ID=$OS_ID is only debian-LIKE — continuing under --force-os; package names may differ"
      else
        echo "This bootstrap targets Ubuntu (ID=ubuntu), Debian (ID=debian) or Kali (ID=kali); this box reports ID=$OS_ID (ID_LIKE=$OS_ID_LIKE)." >&2
        echo "Package availability differs there. Re-run with --force-os to proceed anyway." >&2
        exit 1
      fi
    else
      echo "This bootstrap targets Debian-family distros. /etc/os-release reports ID=${OS_ID:-<none>}." >&2
      exit 1
    fi
  fi
}


# priv <cmd...> — run CMD under the escalator blib_main resolved (BLIB_SU: an absolute path,
# or empty when root). Never invokes an empty-string command.
priv() {
  if [[ -n "$BLIB_SU" ]]; then "$BLIB_SU" "$@"; else "$@"; fi
}

# ── apt invocation policy ─────────────────────────────────────────────────────
# Two env vars and one option that together make apt safe to run UNATTENDED over SSH.
# All three are load-bearing on Ubuntu Server specifically; skip any of them and an
# unwatched bootstrap can hang or die.
#
#   DEBIAN_FRONTEND=noninteractive
#     Suppresses debconf's own prompts (the classic one).
#
#   NEEDRESTART_MODE=a
#     Ubuntu Server 24.04 PREINSTALLS `needrestart`, which interposes on apt and asks —
#     on a full-screen curses dialog — which services to restart. DEBIAN_FRONTEND does
#     NOT suppress it: it is a separate apt hook with its own frontend. On a headless
#     box reached only by ssh that is an invisible prompt on a run nobody is watching,
#     i.e. an indefinite hang. `a` = restart automatically without asking. This is the
#     single biggest difference between provisioning Ubuntu Server and provisioning
#     Kali/Debian, and it is why this repo cannot just reuse Kali's apt block.
#
#   -o DPkg::Lock::Timeout=600
#     unattended-upgrades (enabled by default on Ubuntu) holds the dpkg lock, so a
#     bootstrap that starts inside its window otherwise dies INSTANTLY on
#     /var/lib/dpkg/lock-frontend. Wait for it instead of failing.
export DEBIAN_FRONTEND=noninteractive
export NEEDRESTART_MODE=a
APT_OPTS=(-o DPkg::Lock::Timeout=600)

apt_get() { priv apt-get "${APT_OPTS[@]}" "$@"; }

# apt_install — resilient: bulk first, then per-package.
# apt aborts the WHOLE transaction on a single unresolvable name, so one dropped or
# renamed package would otherwise cost the entire install. That matters more here than
# anywhere else in the fleet: a frozen archive is exactly where names go missing.
apt_install() {
  local -a pkgs=("$@")
  ((${#pkgs[@]})) || return 0
  if apt_get install -y --no-install-recommends "${pkgs[@]}"; then return 0; fi
  blib_say "bulk install hit a snag — retrying package-by-package"
  local p
  for p in "${pkgs[@]}"; do
    # Keep --no-install-recommends on the retry too: without it the fallback path
    # quietly pulls a much larger dependency set than the bulk path would have,
    # so WHICH path ran changed what ended up on the box.
    apt_get install -y --no-install-recommends "$p" ||
      note_fail "apt: $p did not install (unavailable on this release?)"
  done
}

# ── preflight: the commands this script assumes ───────────────────────────────
# Fail HERE with the whole list, instead of dying halfway through provisioning with a
# cryptic error from whichever one happened to be reached first.
preflight_cmds() {
  local -a need=() missing=()
  # --links-only has NO hard requirements: wiring is pure shell plus coreutils. Notably it
  # must not demand git — the reusable CI test provisions only `bash zsh` and pre-seeds the
  # tpm dir precisely so the wiring path stays offline and deterministic.
  ((BLIB_LINKS_ONLY)) || need=(apt-get dpkg curl sed awk tar)
  local c
  for c in "${need[@]}"; do
    command -v "$c" >/dev/null 2>&1 || missing+=("$c")
  done
  if ((${#missing[@]})); then
    echo "Missing required command(s): ${missing[*]}" >&2
    echo "On Debian/Ubuntu: ${BLIB_SU:+$BLIB_SU }apt-get install -y ${missing[*]}" >&2
    exit 1
  fi
  # git is a SOFT requirement, and only for the one-time tpm clone in blib_link_core —
  # which already degrades gracefully on failure. On a full run apt installs git from
  # install/packages.txt anyway, well before the wiring step. So warn, never abort.
  if ! command -v git >/dev/null 2>&1 && [[ ! -d "$CONFIG/tmux/plugins/tpm" ]]; then
    blib_warn "git is not installed — the one-time tpm clone will be skipped; install git, then re-run with --links-only (or clone tpm by hand and press prefix + I)"
  fi
}
# shellcheck disable=SC2329
bootstrap_guard() {
  os_guard
  preflight_cmds
}

# ── pinned + verified installs ────────────────────────────────────────────────
# The tools apt cannot supply arrive as VERIFIED release assets, never `curl … | sh`.
# install/tool-versions.env pins each one's version AND the SHA-256 of its asset; the
# helpers below fetch that exact asset, verify it, and unpack it. Nothing is piped into
# a shell. See that file's header for the rationale.
#
# OUT_OF_BAND_TOOLS is also what --dry-run reports, so keep it in step with the calls
# in provision().
OUT_OF_BAND_TOOLS=(
  nvim tree-sitter starship lazygit atuin mise uv ty
  dust xh procs yq difft glow gum doggo sesh carapace op
  delta hexyl nerdfont
)
TOOL_PINS="$DOTFILES/install/tool-versions.env"
if [[ -r "$TOOL_PINS" ]]; then
  # shellcheck source=install/tool-versions.env
  source "$TOOL_PINS"
else
  blib_warn "$TOOL_PINS missing — the pinned tool installs will be skipped"
fi
# Default every pin to empty so a missing/partial pin file degrades to "skip this
# tool" rather than tripping `set -u` and aborting the whole bootstrap.
: "${NVIM_VERSION:=}" "${NVIM_SHA256:=}"
: "${TREESITTER_VERSION:=}" "${TREESITTER_SHA256:=}"
: "${STARSHIP_VERSION:=}" "${STARSHIP_SHA256:=}"
: "${LAZYGIT_VERSION:=}" "${LAZYGIT_SHA256:=}"
: "${ATUIN_VERSION:=}" "${ATUIN_SHA256:=}"
: "${MISE_VERSION:=}" "${MISE_SHA256:=}"
: "${UV_VERSION:=}" "${UV_SHA256:=}"
: "${TY_VERSION:=}" "${TY_SHA256:=}"
: "${DUST_VERSION:=}" "${DUST_SHA256:=}"
: "${XH_VERSION:=}" "${XH_SHA256:=}"
: "${PROCS_VERSION:=}" "${PROCS_SHA256:=}"
: "${DIFFT_VERSION:=}" "${DIFFT_SHA256:=}"
: "${DELTA_VERSION:=}" "${DELTA_SHA256:=}"
: "${HEXYL_VERSION:=}" "${HEXYL_SHA256:=}"
# carapace is the one out-of-band tool with no SHA pin: it arrives as a signed .deb and
# apt verifies it, so the pin here is only the version to fetch.
: "${CARAPACE_VERSION:=}"

# _vi_fetch <binary> <url> <sha256> <outvar> — shared front half of the installers:
# skip if already present AND new enough (have_current_tool, in scripts/tool-floor.sh),
# refuse a bad/missing pin, download, verify. Echoes the temp
# dir path into <outvar>. Returns non-zero when the caller should stop (already
# installed, or a fail-closed condition) — callers treat that as "nothing to do".
#
# FAIL-CLOSED by design: a missing pin, a failed download, or a hash mismatch SKIPS the
# tool loudly rather than installing something unverified.
#
# NOTE the leading-underscore locals. This function writes its result back through a
# CALLER-SUPPLIED variable NAME (`printf -v "$outvar"`), so any local it declares that
# shares that name would shadow the caller's variable and swallow the result — bash has
# no other scoping to save you. The callers pass `tmp`, so a local named `tmp` here
# silently broke every single out-of-band install: the caller's path stayed empty, every
# unpack was attempted on "/asset", and all of it surfaced only as "could not unpack".
# Keep these prefixed, and keep them out of step with the caller's names.
# _dl_write_hint <curl-rc> [open] [close] — a clause for a failed download's message, empty
# unless curl's rc is 23 ("failure writing output"). That one means the network was fine
# and the DISK under $TMPDIR was not: trixie's /tmp is a tmpfs, and its per-user quota
# can fill on a small box (dotfiles-Fedora#208). Saying so stops a reader blaming the
# network.
_dl_write_hint() {
  (($1 == 23)) || return 0
  printf '%scould not write to %s — disk full or quota?%s' "${2-; }" "${TMPDIR:-/tmp}" "${3-}"
}

_vi_fetch() {
  local _vi_bin="$1" _vi_url="$2" _vi_want="$3" _vi_outvar="$4"
  # Present AND new enough → nothing to do (the Kali no-op). Present but below the floor
  # install/packages.txt declares → fall through and fetch the pin, which lands in
  # ~/.local/bin and shadows it. See have_current_tool.
  have_current_tool "$_vi_bin" && return 1

  local _vi_arch; _vi_arch="$(uname -m)"
  if [[ "$_vi_arch" != x86_64 ]]; then
    note_fail "$_vi_bin: no pinned asset for $_vi_arch — install it by hand"
    return 1
  fi
  if [[ -z "$_vi_want" || ! "$_vi_want" =~ ^[0-9a-f]{64}$ ]]; then
    note_fail "$_vi_bin: no valid SHA-256 pin in install/tool-versions.env — SKIPPED"
    return 1
  fi

  blib_say "$_vi_bin (pinned release asset, sha256-verified)"
  local _vi_dir _vi_rc=0; _vi_dir="$(mktemp -d)" || return 1
  curl -fsSL --retry 3 --retry-delay 2 -o "$_vi_dir/asset" "$_vi_url" || _vi_rc=$?
  if ((_vi_rc != 0)); then
    note_fail "$_vi_bin: download failed ($_vi_url$(_dl_write_hint "$_vi_rc")) — SKIPPED"
    rm -rf "$_vi_dir"; return 1
  fi
  if ! printf '%s  %s\n' "$_vi_want" "$_vi_dir/asset" | sha256sum -c - >/dev/null 2>&1; then
    echo "   $_vi_bin: SHA-256 MISMATCH — refusing to install." >&2
    echo "     expected $_vi_want" >&2
    echo "     actual   $(sha256sum "$_vi_dir/asset" | cut -d' ' -f1)" >&2
    echo "     If you just bumped the version, run scripts/update-tool-checksums.sh." >&2
    note_fail "$_vi_bin: SHA-256 mismatch — SKIPPED"
    rm -rf "$_vi_dir"; return 1
  fi
  printf -v "$_vi_outvar" '%s' "$_vi_dir"
  return 0
}

# verified_install <binary> <asset-url> <sha256> [inner-name]
# For assets that contain ONE binary. Handles the three shapes upstreams actually ship:
# .tar.gz, plain .gz, and .zip — the dotfiles-Offense version this was derived from
# assumed tar.gz only, so a plain
# .gz (tree-sitter) or a .zip (procs) failed to unpack and the tool was SILENTLY skipped.
#
# [inner-name] is the name of the executable INSIDE the asset when it differs from the
# command you want on PATH (mikefarah's yq ships `yq_linux_amd64`). Without it, the
# find-by-name below matches nothing and the tool is again silently skipped.
verified_install() {
  local bin="$1" url="$2" want="$3" inner="${4:-$1}" tmp=""
  _vi_fetch "$bin" "$url" "$want" tmp || return 0
  # Clean up on every exit path below. Disarm FIRST: a RETURN trap is a GLOBAL slot, not
  # a function-scoped one, so an armed trap survives into the CALLER's frame and fires
  # AGAIN on ITS return — where $tmp is long out of scope and `set -u` makes it fatal.
  # That aborted every fresh-box run at the instant provision() returned, after all of its
  # work had succeeded, so wire_links never ran and the box got every package but not one
  # symlink. Worse, bash blames a RETURN trap on the last nested function DEFINITION in
  # that frame (_add_vendor_repo) rather than on this line, which sends the hunt to
  # entirely the wrong place. Keep the disarm, and keep it first.
  #
  # `|| true` guards a different edge. A RETURN trap does NOT clobber the function's
  # return status — bash preserves it, so `return 7` still surfaces as 7 even when the
  # trap body ends in a failure — but a FAILING command INSIDE the trap does trip errexit.
  # `rm -rf` on our own mktemp dir is about as safe as it gets, yet the cost of the
  # unlucky case is aborting a bootstrap that had otherwise fully succeeded. Same rule
  # Core applies in blib_set_login_shell: a trailing cleanup step may not throw away a
  # complete run.
  trap 'trap - RETURN; rm -rf "$tmp" || true' RETURN

  local found=""
  if tar -xzf "$tmp/asset" -C "$tmp" 2>/dev/null; then
    : # tarball — find the binary by name below
  elif [[ "$url" == *.zip ]] && command -v unzip >/dev/null 2>&1 &&
    unzip -qo "$tmp/asset" -d "$tmp" 2>/dev/null; then
    : # zip — same
  elif gunzip -c "$tmp/asset" >"$tmp/$inner" 2>/dev/null && [[ -s "$tmp/$inner" ]]; then
    # Plain gzip of a bare executable (tree-sitter ships this shape). gunzip leaves it
    # non-executable; `install -m 0755` below fixes that, so do NOT filter on -perm here.
    found="$tmp/$inner"
  else
    note_fail "$bin: could not unpack the asset — SKIPPED"
    return 0
  fi

  if [[ -z "$found" ]]; then
    # Archives nest the binary at varying depths (atuin under a versioned dir, uv/ty
    # under a target-triple dir, lazygit and starship at the root), so find by NAME
    # rather than assuming a layout.
    #
    # Deliberately NOT filtered on -perm -u+x. Zip archives do not always carry the
    # exec bit (procs' does not), so the permission filter would match nothing and the
    # tool would be reported as "not inside the asset" — a silent skip with a
    # misleading reason. `install -m 0755` below sets the mode regardless, so the bit
    # on the extracted file is not information we need.
    found="$(find "$tmp" -type f -name "$inner" -print -quit 2>/dev/null)"
  fi
  if [[ -z "$found" ]]; then
    note_fail "$bin: no '$inner' executable inside the asset — SKIPPED"
    return 0
  fi

  mkdir -p "$HOME/.local/bin"
  install -m 0755 "$found" "$HOME/.local/bin/$bin"
  blib_ok "$bin → ~/.local/bin/$bin"
}

# verified_tree_install <binary> <asset-url> <sha256> <opt-dir> <rel-bin-path>
# For assets that are a DIRECTORY TREE, not a lone binary — Neovim is the case that
# forces this to exist. `nvim-linux-x86_64.tar.gz` ships bin/, lib/ and
# share/nvim/runtime, and the runtime is not optional: copy bin/nvim alone (which is
# what a single-binary installer does) and you get an nvim that starts and then fails
# on every builtin, because $VIMRUNTIME points into nothing. So: unpack the tree under
# ~/.local/opt/<opt-dir> and symlink the binary into ~/.local/bin.
#
# Deliberately NOT the AppImage, even though upstream ships one: Ubuntu 24.04 sets
# kernel.apparmor_restrict_unprivileged_userns=1, which blocks the unprivileged user
# namespace an AppImage needs to FUSE-mount itself. The tarball has no such dependency.
verified_tree_install() {
  local bin="$1" url="$2" want="$3" optdir="$4" relbin="$5" tmp=""
  _vi_fetch "$bin" "$url" "$want" tmp || return 0
  # Self-disarming and errexit-proof, for the reasons spelled out in verified_install.
  trap 'trap - RETURN; rm -rf "$tmp" || true' RETURN

  if ! tar -xzf "$tmp/asset" -C "$tmp" 2>/dev/null; then
    note_fail "$bin: could not unpack the asset — SKIPPED"
    return 0
  fi
  # The tarball has a single top-level dir whose name carries the version/arch; take it
  # by shape rather than by name so an upstream rename doesn't silently break this.
  local top
  top="$(find "$tmp" -mindepth 1 -maxdepth 1 -type d -print -quit 2>/dev/null)"
  if [[ -z "$top" || ! -x "$top/$relbin" ]]; then
    note_fail "$bin: expected $relbin inside the asset — SKIPPED"
    return 0
  fi

  local dest="$HOME/.local/opt/$optdir"
  mkdir -p "$HOME/.local/opt" "$HOME/.local/bin"
  rm -rf "$dest"
  mv "$top" "$dest"
  ln -sfn "$dest/$relbin" "$HOME/.local/bin/$bin"
  blib_ok "$bin → ~/.local/opt/$optdir (linked into ~/.local/bin)"
}

# provision_desktop — the --desktop packages, then xrdp made usable. Opt-in, because
# noble/trixie are headless and a WSL Kali has the Windows desktop already.
provision_desktop() {
  if blib_is_wsl; then
    blib_warn "--desktop under WSL: the Windows host is the desktop here — skipping"
    return 0
  fi
  local -a desk=()
  mapfile -t desk < <(blib_read_pkgs <(pkg_filter_lines "$DOTFILES/install/desktop-packages.txt" "$OS_ID"))
  blib_say "desktop layer (install/desktop-packages.txt)"
  apt_install "${desk[@]}"
  # The SPICE agent's system half. i3/spice-agent starts the per-session half, which
  # refuses to run without this daemon; it is socket-activated, so enabling the socket
  # is enough, and it stays idle on a VM with no SPICE channel.
  if [[ -d /run/systemd/system ]] &&
    { command -v spice-vdagentd >/dev/null 2>&1 || [[ -x /usr/sbin/spice-vdagentd ]]; }; then
    priv systemctl enable --now spice-vdagentd.socket >/dev/null 2>&1 ||
      priv systemctl enable --now spice-vdagentd >/dev/null 2>&1 ||
      note_fail "spice-vdagentd: could not enable — no clipboard or auto-resize on the SPICE console"
  fi
  # The login screen: a VM display boots at 1280x800 and lightdm's greeter has no SPICE
  # agent to resize it, so full screen just stretches it. lightdm runs this before the
  # greeter; it switches the virtual output to its preferred mode (the client monitor's
  # size). A copy, not a link: lightdm runs as root and must not depend on a home dir.
  if [[ -d /etc/lightdm ]]; then
    priv install -D -m 0755 "$DOTFILES/desktop/i3/display-mode" /usr/local/libexec/dotgibson-display-mode &&
      printf '%s\n' '# written by dotfiles-Debian bootstrap.sh --desktop (desktop/i3/display-mode)' \
        '[Seat:*]' 'display-setup-script=/usr/local/libexec/dotgibson-display-mode' |
      priv install -D -m 0644 /dev/stdin /etc/lightdm/lightdm.conf.d/60-dotgibson-display.conf ||
      note_fail "lightdm: could not install the display-setup script — the login screen stays at 1280x800"
  fi
  if command -v xrdp >/dev/null 2>&1 || [[ -x /usr/sbin/xrdp ]]; then
    # Debian's xrdp reads the snakeoil TLS key, which only ssl-cert can; without this
    # the RDP client connects and then drops at the TLS handshake.
    if getent group ssl-cert >/dev/null 2>&1 && getent passwd xrdp >/dev/null 2>&1; then
      priv adduser xrdp ssl-cert >/dev/null 2>&1 || true
    fi
    if [[ -d /run/systemd/system ]]; then
      priv systemctl enable --now xrdp >/dev/null 2>&1 &&
        blib_ok "xrdp enabled — RDP to this box lands in i3 (~/.xsession)" ||
        note_fail "xrdp: could not enable the service"
    fi
  fi
}

# install_nerd_font — the patched CaskaydiaCove family into ~/.local/share/fonts.
# Presence is asked of fontconfig, not of PATH, so a re-run downloads nothing. Same
# fetch + sha256 gate as every other pin (_vi_fetch); an empty or malformed pin fails
# closed and lands in the closing report.
install_nerd_font() {
  local dest="$HOME/.local/share/fonts/CaskaydiaCoveNerdFont" tmp=""
  if command -v fc-list >/dev/null 2>&1 && fc-list 2>/dev/null | grep -q 'CaskaydiaCove Nerd Font'; then
    return 0
  fi
  [[ -n "$NERDFONT_VERSION" ]] || { note_fail "nerdfont: NERDFONT_VERSION unset — SKIPPED"; return 0; }
  _vi_fetch nerdfont \
    "https://github.com/ryanoasis/nerd-fonts/releases/download/v${NERDFONT_VERSION}/CascadiaCode.tar.xz" \
    "$NERDFONT_SHA256" tmp || return 0
  trap 'trap - RETURN; rm -rf "$tmp" || true' RETURN
  mkdir -p "$dest"
  if ! tar -xJf "$tmp/asset" -C "$dest" --wildcards '*.ttf' 2>/dev/null; then
    note_fail "nerdfont: could not unpack CascadiaCode.tar.xz — SKIPPED"
    return 0
  fi
  command -v fc-cache >/dev/null 2>&1 && fc-cache -f "$dest" >/dev/null 2>&1
  blib_ok "CaskaydiaCove Nerd Font → ${dest/#"$HOME"/\~}"
}

_dotfiles_go_install() { # <import-path@version> <binary-name>
  # go install drops binaries in ~/go/bin, which the shell layer does NOT put on
  # PATH (it prefixes ~/.local/bin and ~/.cargo/bin) — so pin GOBIN to ~/.local/bin
  # or the tool would still read as "missing" after bootstrap.
  [[ "$#" -ge 2 ]] || return 0
  # Same guard as the verified installs, for the same reason — one definition, not two.
  if have_current_tool "$2"; then return 0; fi
  command -v go >/dev/null 2>&1 || {
    note_fail "$2: go is not installed — SKIPPED"
    return 0
  }
  blib_say "$2 (go install)"
  # Ubuntu 24.04's golang-go is 1.22, and GOTOOLCHAIN defaults to `auto` from 1.21, so
  # a module demanding a newer Go downloads its own toolchain rather than failing.
  mkdir -p "$HOME/.local/bin"
  GOBIN="$HOME/.local/bin" go install "$1" >/dev/null 2>&1 ||
    note_fail "$2: go install failed — SKIPPED"
}

# A dry run must preview provisioning too, not silently skip half the script. The driver
# never fakes bootstrap_provision under --dry-run; this report-only hook (it runs unless
# --links-only) prints the plan instead and does nothing on a real run.
# shellcheck disable=SC2329
bootstrap_check() {
  [[ "${BLIB_DRY:-0}" != 0 ]] || return 0 # unset on a real run under set -u; the lib reads it the same way
  [[ "$OS_ID" == ubuntu ]] && blib_say "would ensure the 'universe' component is enabled"
  blib_say "would apt update$( ((DO_UPGRADE)) && printf ' + full-upgrade')"
  if [[ -f "$DOTFILES/install/packages.txt" ]]; then
    _dry_pkgs=()
    mapfile -t _dry_pkgs < <(blib_read_pkgs <(pkg_filter_lines "$DOTFILES/install/packages.txt" "$OS_ID"))
    blib_say "would apt install ${#_dry_pkgs[@]} packages: ${_dry_pkgs[*]}"
    unset _dry_pkgs
  else
    blib_warn "install/packages.txt is missing — a real run would abort here"
  fi
  # Through have_current_tool, not a bare `command -v` — otherwise a preview on a box
  # carrying a too-old apt build reports nothing at all about the tool that is about to
  # be replaced, which is the very blind spot this guard exists to close.
  for _t in "${OUT_OF_BAND_TOOLS[@]}"; do
    have_current_tool "$_t" || blib_say "would install (out of band): $_t"
  done
  unset _t
  if [[ "$OS_ID" == kali ]]; then
    blib_say "would skip unattended-upgrades (Kali: updated by hand)"
  elif ((DO_UNATTENDED)); then
    blib_say "would configure unattended-upgrades (security pocket)"
  fi
  # The distro tier and the WSL step are both conditional, so a preview that omitted
  # them would under-report on exactly the boxes where they matter.
  blib_say "distro tier in effect: ID=${OS_ID:-unknown}"
  if blib_is_wsl; then
    blib_say "would write /etc/wsl.conf (systemd + default user=$(id -un) + interop)"
    blib_say "would note: inbound listeners need mirrored networking (wsl/windows.wslconfig.example)"
  fi
}

bootstrap_provision() {
  # ── PATH: make the presence guards below tell the TRUTH ─────────────────────
  # Every `command -v <tool>` guard decides whether to spend time downloading. Installs
  # land in ~/.local/bin (and ~/.cargo/bin), which are NOT on PATH during a fresh
  # bootstrap — os/debian.zsh adds them, and that has not been sourced yet. Without this
  # prelude every re-run would redo work it had already done.
  #
  # Core's helper, NOT the hand-rolled `export PATH=` this used to be. The literal list was
  # a fork of core/lib/bootstrap-lib.sh :: blib_user_bindirs_on_path, and it was missing
  # GOBIN — which this script SETS, to ~/.local/bin, so the omission happened to be
  # harmless here and would stop being so the moment that changed. The helper resolves
  # CARGO_HOME and GOBIN/GOPATH rather than hard-coding them. Two other repos had grown
  # their own copy of this and a third had none at all, which is how the same defect
  # shipped live to openSUSE (dotgibson/dotfiles-core#748).
  #
  # `mkdir -p` FIRST, and that line is load-bearing rather than tidy. The helper adds only
  # directories that EXIST — deliberately, so it cannot inject a bogus PATH entry — but the
  # `export PATH=` this replaces added ~/.local/bin unconditionally. On a fresh box that
  # directory does not exist yet, so a straight swap would silently DROP it from PATH for
  # the whole first run, and the `command -v uv` / `command -v atuin` probes further down
  # would miss binaries verified_install had just written there: no `ty`, no atuin daemon
  # unit, on exactly the boxes this script is for. Creating the directory we are about to
  # install into is a statement of intent, not a guess.
  mkdir -p "$HOME/.local/bin" 2>/dev/null || true
  blib_user_bindirs_on_path

  local base_list="$DOTFILES/install/packages.txt"
  # The base list is not optional — bootstrapping without it installs NOTHING and still
  # exits 0, which reads as success. blib_read_pkgs does no existence check of its own.
  [[ -f "$base_list" ]] || {
    echo "missing $base_list — the base package list is required" >&2
    exit 1
  }
  local -a base=()
  # pkg_filter_lines drops the lines annotated for OTHER distros; blib_read_pkgs then
  # turns what survives into names, exactly as it always did. Process substitution because
  # blib_read_pkgs takes a path.
  mapfile -t base < <(blib_read_pkgs <(pkg_filter_lines "$base_list" "$OS_ID"))

  trap 'blib_sudo_keepalive_stop' EXIT
  blib_sudo_keepalive_start || {
    echo "sudo authentication failed — cannot provision packages." >&2
    exit 1
  }

  # ── universe (Ubuntu only) ──────────────────────────────────────────────────
  # Most of the modern-CLI stack lives in `universe`, not `main`. It is enabled by
  # default on Desktop and Server images, so this is belt-and-braces for minimal/cloud
  # images — but it is done unconditionally on Ubuntu so CI proves THIS SCRIPT'S
  # assumption rather than the container image's defaults. `add-apt-repository` lives in
  # software-properties-common, which is why that one package is installed ahead of the
  # manifest. Guarded on ID=ubuntu because it is the ONLY target with that component:
# Debian has no `universe`, and Kali ships `kali-rolling main contrib non-free
# non-free-firmware` — on either, the call errors.
  if [[ "$OS_ID" == ubuntu ]]; then
    blib_say "apt update (pre-universe)"
    apt_get update -qq || note_fail "apt-get update failed"
    if ! command -v add-apt-repository >/dev/null 2>&1; then
      apt_install software-properties-common
    fi
    if command -v add-apt-repository >/dev/null 2>&1; then
      blib_say "ensuring the 'universe' component is enabled"
      priv add-apt-repository -y universe >/dev/null 2>&1 ||
        note_fail "could not enable universe (already enabled, or add-apt-repository failed)"
    fi
  fi

  if ((DO_UPGRADE)); then
    blib_say "apt update + full-upgrade"
    apt_get update || note_fail "apt-get update failed"
    apt_get full-upgrade -y || note_fail "apt-get full-upgrade failed"
  else
    blib_say "apt update (skipping full-upgrade: --no-upgrade)"
    apt_get update || note_fail "apt-get update failed"
  fi

  # ORDER IS LOAD-BEARING: this must stay AHEAD of every out-of-band install below.
  # Each of those is guarded by have_current_tool, so on a distro where apt already
  # supplied the tool AT A VERSION THAT CLEARS ITS DECLARED FLOOR the guard fires and the
  # download no-ops. That is the whole mechanism behind install/packages.txt's
  # `# only:kali` tier — Kali's archive tracks sid and simply has neovim/starship/
  # lazygit/…, so apt lands them here and the pinned fetches skip themselves. No
  # conditional is needed, and adding one would duplicate a guard that already exists
  # and can drift from it.
  #
  # Reorder these two blocks and nothing errors — the guards just all miss, and Kali ends
  # up with a pinned tarball shadowing its distro build. `make apt-first` pins the order.
  blib_say "apt base CLI stack (install/packages.txt)"
  apt_install "${base[@]}"
  blib_ok "base packages requested: ${#base[@]}"

  # ── the desktop layer (opt-in) ──────────────────────────────────────────────
  if ((DO_DESKTOP)); then
    provision_desktop
  fi

  # ── the frozen-archive half: pinned, verified release assets ────────────────
  # Everything below is absent from noble, or present but too old to satisfy Core.
  # Each is HAVE_*-guarded in the shell, so a failure here degrades, never aborts.

  # neovim — noble ships 0.9.5; core/nvim's pinned nvim-treesitter (main) hard-requires
  # 0.12. This is the one non-negotiable out-of-band install: without it the editor half
  # of the stack does not work at all. Tree install, not single-binary (see the helper).
  verified_tree_install nvim \
    "https://github.com/neovim/neovim/releases/download/v${NVIM_VERSION}/nvim-linux-x86_64.tar.gz" \
    "$NVIM_SHA256" "nvim-linux-x86_64" "bin/nvim"

  # tree-sitter CLI — floor is 0.26.1 (core/PORTING-MATRIX.md); noble has 0.20.8, and
  # NO Debian/Ubuntu suite short of sid clears it. Ships as a plain .gz of the bare
  # binary, which is why verified_install grew a gunzip branch.
  verified_install tree-sitter \
    "https://github.com/tree-sitter/tree-sitter/releases/download/v${TREESITTER_VERSION}/tree-sitter-linux-x64.gz" \
    "$TREESITTER_SHA256"

  # Absent from noble entirely.
  verified_install starship \
    "https://github.com/starship/starship/releases/download/v${STARSHIP_VERSION}/starship-x86_64-unknown-linux-gnu.tar.gz" \
    "$STARSHIP_SHA256"
  verified_install lazygit \
    "https://github.com/jesseduffield/lazygit/releases/download/v${LAZYGIT_VERSION}/lazygit_${LAZYGIT_VERSION}_linux_x86_64.tar.gz" \
    "$LAZYGIT_SHA256"
  verified_install atuin \
    "https://github.com/atuinsh/atuin/releases/download/v${ATUIN_VERSION}/atuin-x86_64-unknown-linux-gnu.tar.gz" \
    "$ATUIN_SHA256"
  verified_install mise \
    "https://github.com/jdx/mise/releases/download/v${MISE_VERSION}/mise-v${MISE_VERSION}-linux-x64.tar.gz" \
    "$MISE_SHA256"
  verified_install uv \
    "https://github.com/astral-sh/uv/releases/download/${UV_VERSION}/uv-x86_64-unknown-linux-gnu.tar.gz" \
    "$UV_SHA256"
  # dust: the apt package would be `du-dust` (binary `dust`), but it is not in noble.
  # Installed out-of-band the binary is plainly `dust`, so Core's du-dust→dust name
  # resolution is simply a no-op on this box. Do not "fix" that.
  verified_install dust \
    "https://github.com/bootandy/dust/releases/download/v${DUST_VERSION}/dust-v${DUST_VERSION}-x86_64-unknown-linux-gnu.tar.gz" \
    "$DUST_SHA256"
  verified_install xh \
    "https://github.com/ducaale/xh/releases/download/v${XH_VERSION}/xh-v${XH_VERSION}-x86_64-unknown-linux-musl.tar.gz" \
    "$XH_SHA256"
  # procs ships a .zip — the second shape verified_install had to learn.
  verified_install procs \
    "https://github.com/dalance/procs/releases/download/v${PROCS_VERSION}/procs-v${PROCS_VERSION}-x86_64-linux.zip" \
    "$PROCS_SHA256"
  # difftastic's binary is `difft`, not the package name. Opt-in (Core gates on
  # HAVE_DIFFT), so a skip here is harmless.
  verified_install difft \
    "https://github.com/Wilfred/difftastic/releases/download/${DIFFT_VERSION}/difft-x86_64-unknown-linux-gnu.tar.gz" \
    "$DIFFT_SHA256"

  # delta and hexyl — the two names apt has on noble and trixie but NOT on kali-rolling
  # (proven by the kali packages lane, which is the only place that difference shows).
  # They are `# skip:kali` in the manifest and land here instead.
  #
  # No distro conditional, on purpose. _vi_fetch returns early when have_current_tool
  # already answers, so on noble and trixie — where apt installed git-delta and hexyl
  # minutes earlier in this same provision() — these two calls cost one PATH lookup and
  # download nothing. On Kali the lookup misses and the pinned asset is fetched. Same
  # guard that makes the `# only:kali` tier work, running in the opposite direction.
  #
  # Neither declares a `# min:` floor, so the guard stays purely presence-based for them
  # — which is what you want here. Comparing against DELTA_VERSION/HEXYL_VERSION instead
  # would re-download on every noble run, since apt's build trails the pin by design.
  verified_install delta \
    "https://github.com/dandavison/delta/releases/download/${DELTA_VERSION}/delta-${DELTA_VERSION}-x86_64-unknown-linux-gnu.tar.gz" \
    "$DELTA_SHA256"
  verified_install hexyl \
    "https://github.com/sharkdp/hexyl/releases/download/v${HEXYL_VERSION}/hexyl-v${HEXYL_VERSION}-x86_64-unknown-linux-gnu.tar.gz" \
    "$HEXYL_SHA256"

  # The Core tools no Debian-family archive gives us (yazi, viddy, ouch, jnv, ast-grep,
  # hyperfine, watchexec, jj): pinned, SHA-256-checked release binaries from Core's
  # lib/tool-assets.tsv, into ~/.local/bin. Any of them already on PATH (Kali apt, a
  # cargo build, a hand install) is skipped. These used to be "cargo install it yourself"
  # because noble's rustc is too old to BUILD them; a prebuilt binary has no such limit,
  # so all three targets get them. DOTFILES_TOOL_ASSETS=0 opts out. The declare -F guard
  # keeps this a no-op until the vendored core/ carries the helper.
  if declare -F blib_install_tool_assets >/dev/null 2>&1; then
    # No arguments on purpose: an empty name list means every tool in the table. Core's
    # helper reads "$*" as an optional filter, which shellcheck flags here as SC2119.
    # shellcheck disable=SC2119
    blib_install_tool_assets
  fi

  # CaskaydiaCove Nerd Font — Kali desktop only (see install/tool-versions.env).
  if [[ "$OS_ID" == kali ]] && ! blib_is_wsl; then
    install_nerd_font
  fi

  # Re-run the PATH prelude, HERE — immediately after the verified_install block and
  # BEFORE the first probe that depends on it. ~/.cargo/bin may have come into existence
  # during this run, and this is the last point at which adding it is still ahead of every
  # `command -v` below (`uv` for the ty route, `atuin` for the daemon unit). Placing it
  # after those probes would have left the first run on a fresh box taking the wrong branch
  # on both. Idempotent by construction.
  blib_user_bindirs_on_path

  # ty — Astral's type checker. Prefer `uv tool install` (uv verifies its own downloads
  # and keeps ty upgradable in place); fall back to the pinned asset when uv is absent.
  if ! command -v ty >/dev/null 2>&1; then
    if command -v uv >/dev/null 2>&1; then
      blib_say "ty (via uv tool install)"
      uv tool install ty >/dev/null 2>&1 || note_fail "ty: uv tool install failed"
    else
      verified_install ty \
        "https://github.com/astral-sh/ty/releases/download/${TY_VERSION}/ty-x86_64-unknown-linux-gnu.tar.gz" \
        "$TY_SHA256"
    fi
  fi

  # ── atuin daemon: install the systemd user unit ─────────────────────────────
  # os/debian.zsh exports ATUIN_DAEMON__ENABLED=true, and sets AUTOSTART only when there
  # is NO systemd. Ubuntu HAS systemd, so without this block the daemon would be enabled
  # with nothing to launch it — the one state core/PORTING-MATRIX.md's atuin note says is
  # worth avoiding. Core's guard degrades safely (it probes the socket and forces the
  # daemon off for that shell), so the cost is the lock relief rather than a broken shell,
  # but "enabled and unlaunchable" is still the wrong thing to ship.
  if command -v atuin >/dev/null 2>&1 && [[ -d /run/systemd/system ]]; then
    local unit_src="$DOTFILES/core/examples/atuin-daemon.service"
    local unit_dst="$HOME/.config/systemd/user/atuin-daemon.service"
    # Capability probe, not a version parse: an atuin too old to know `daemon` would let
    # the unit start and fail on repeat, and the unit is Restart=on-failure/RestartSec=3 —
    # i.e. a restart loop for as long as the box is up. Ask the binary, not a number.
    if ! atuin daemon --help >/dev/null 2>&1; then
      blib_warn "installed atuin has no 'daemon' subcommand (too old) — skipping the unit"
    elif [[ -f "$unit_src" ]]; then
      blib_say "atuin daemon (systemd user unit)"
      if (mkdir -p "${unit_dst%/*}" 2>/dev/null && install -m 0644 "$unit_src" "$unit_dst" 2>/dev/null); then
        systemctl --user daemon-reload >/dev/null 2>&1 || true
        if systemctl --user enable --now atuin-daemon >/dev/null 2>&1; then
          blib_ok "atuin-daemon enabled — 'loginctl enable-linger \"\$USER\"' keeps it up outside a login session"
        else
          # Never fatal, and on these boxes worth knowing: they are reached only over ssh,
          # so without linger the daemon dies with the last session.
          blib_warn "atuin-daemon not enabled (no user systemd session?) — shells fall back to direct SQLite writes"
        fi
      else
        note_fail "atuin-daemon: could not write the user unit — SKIPPED"
      fi
    fi
  fi

  # ── go-installed tools ──────────────────────────────────────────────────────
  # yq: noble's `yq` is kislyuk's PYTHON yq, and `yq-go` (mikefarah's, the jq-for-YAML
  # this stack means) does not exist in noble OR trixie — it is sid-only. So neither
  # name can go in packages.txt; installing the wrong one is worse than installing none.
  _dotfiles_go_install github.com/mikefarah/yq/v4@latest yq
  _dotfiles_go_install github.com/mr-karan/doggo/cmd/doggo@latest doggo
  _dotfiles_go_install github.com/joshmedeski/sesh/v2@latest sesh

  # ── vendor apt repos ────────────────────────────────────────────────────────
  # The fleet's established idiom for tools whose upstream runs a signed repo. Preferred
  # over a PPA: these resolve identically on Debian and Ubuntu (a PPA is keyed to an
  # Ubuntu series and 404s on Debian), and they are vendor-signed rather than
  # single-maintainer. Keys go in /etc/apt/keyrings, noble's convention.
  _add_vendor_repo() { # <name> <key-url> <sources-line>
    local name="$1" keyurl="$2" line="$3"
    local keyring="/etc/apt/keyrings/${name}.gpg"
    local listfile="/etc/apt/sources.list.d/${name}.list"
    [[ -f "$listfile" ]] && return 0
    command -v gpg >/dev/null 2>&1 || { note_fail "$name repo: gpg is missing — SKIPPED"; return 0; }
    priv install -d -m 0755 /etc/apt/keyrings
    # Write the KEY first and only then the sources line. A .list pointing at a keyring
    # that failed to download wedges EVERY later `apt-get update` on the box — a much
    # worse outcome than simply not having the tool.
    if ! curl -fsSL "$keyurl" | priv gpg --dearmor --yes -o "$keyring" 2>/dev/null; then
      note_fail "$name repo: could not fetch/dearmor the signing key — SKIPPED"
      priv rm -f "$keyring"
      return 0
    fi
    priv chmod 0644 "$keyring"
    printf '%s\n' "$line" | priv tee "$listfile" >/dev/null
    blib_ok "$name apt repo configured"
  }

  # Charm (glow, gum) — neither is in noble. Their repo is a signed flat repo serving
  # every Debian-family release from one dist, hence the `* *` suite/component.
  if ! command -v glow >/dev/null 2>&1 || ! command -v gum >/dev/null 2>&1; then
    _add_vendor_repo charm "https://repo.charm.sh/apt/gpg.key" \
      "deb [signed-by=/etc/apt/keyrings/charm.gpg] https://repo.charm.sh/apt/ * *"
    apt_get update -qq || true
    apt_install glow gum
  fi

  # op (1Password CLI) — vendor repo, same shape.
  if ! command -v op >/dev/null 2>&1; then
    local op_arch; op_arch="$(dpkg --print-architecture 2>/dev/null || echo amd64)"
    _add_vendor_repo 1password "https://downloads.1password.com/linux/keys/1password.asc" \
      "deb [arch=${op_arch} signed-by=/etc/apt/keyrings/1password.gpg] https://downloads.1password.com/linux/debian/${op_arch} stable main"
    apt_get update -qq || true
    apt_install 1password-cli
  fi

  # ── carapace — upstream .deb ────────────────────────────────────────────────
  # Deliberately NOT go-installed: `go install` cannot work for ANY version of it
  # (replace directives in go.mod plus uncommitted generated sources). Absent from every
  # Debian/Ubuntu suite, so the release .deb is the only automatic path. apt-get wants a
  # PATH, not a URL, hence the temp download.
  if ! command -v carapace >/dev/null 2>&1 && [[ -n "$CARAPACE_VERSION" ]]; then
    local cara_arch cara_tmp
    cara_arch="$(dpkg --print-architecture 2>/dev/null || echo amd64)"
    cara_tmp="$(mktemp -d)"
    blib_say "carapace (upstream .deb)"
    local cara_rc=0
    curl -fsSL --retry 3 -o "$cara_tmp/carapace.deb" \
      "https://github.com/carapace-sh/carapace-bin/releases/download/v${CARAPACE_VERSION}/carapace-bin_${CARAPACE_VERSION}_linux_${cara_arch}.deb" || cara_rc=$?
    if ((cara_rc == 0)); then
      apt_get install -y "$cara_tmp/carapace.deb" || note_fail "carapace: .deb install failed"
    else
      note_fail "carapace: .deb download failed$(_dl_write_hint "$cara_rc" " (" ")") — SKIPPED"
    fi
    rm -rf "$cara_tmp"
  fi

  # ── unattended-upgrades ─────────────────────────────────────────────────────
  # These boxes sit on a shelf and are only reached over ssh, so nobody is going to
  # notice a security advisory. Restrict it to the SECURITY pocket: a full auto-upgrade
  # on an unattended machine is how you find out a package changed behaviour at 3am.
  # Core's `up` still owns the deliberate, full upgrade.
  #
  # NOT on Kali. os/debian.kali.capabilities exists for exactly one key: Kali must not
  # upgrade unattended, because engagement boxes are updated by hand between ops and a
  # background upgrade breaks reproducibility mid-engagement. That declaration only
  # stood down the maint job, while this step still wrote 20auto-upgrades on every Kali
  # run without --no-unattended — the two disagreed. kali-rolling also has no separate
  # security pocket to restrict to. Keyed on the same $OS_ID as the tier, so they agree.
  if [[ "$OS_ID" == kali ]]; then
    blib_say "skipping unattended-upgrades on Kali (engagement boxes are updated by hand)"
  elif ((DO_UNATTENDED)); then
    blib_say "unattended-upgrades (security pocket only)"
    apt_install unattended-upgrades
    if [[ -d /etc/apt/apt.conf.d ]]; then
      printf '%s\n' \
        'APT::Periodic::Update-Package-Lists "1";' \
        'APT::Periodic::Unattended-Upgrade "1";' |
        priv tee /etc/apt/apt.conf.d/20auto-upgrades >/dev/null ||
        note_fail "could not write 20auto-upgrades"
    fi
  else
    blib_say "skipping unattended-upgrades (--no-unattended)"
  fi

  # ── WSL2: the distro-side /etc/wsl.conf ─────────────────────────────────────
  # Only written when we are actually inside WSL — blib_is_wsl is Core's test, used
  # here rather than re-rolling one (os/debian.zsh has a fork-free zsh twin for the
  # per-shell case; this runs once, so the grep is free).
  #
  # systemd=true is the load-bearing line: without it there is no user session bus,
  # and the atuin daemon unit this bootstrap installs above has nothing to run under.
  #
  # NOT idempotent in the useful sense — it overwrites /etc/wsl.conf every run. That
  # is deliberate: the file is small, fully owned by this repo, and a half-edited one
  # is worse than a replaced one. Anything hand-added there belongs in the repo copy.
  if blib_is_wsl; then
    blib_say "installing /etc/wsl.conf (systemd + default user + interop)"
    local wsl_user
    wsl_user="$(id -un)"
    if [[ -r "$DOTFILES/wsl/wsl.conf" ]]; then
      if sed "s/__WSL_USER__/$wsl_user/" "$DOTFILES/wsl/wsl.conf" |
        priv tee /etc/wsl.conf >/dev/null; then
        blib_ok "wsl.conf written — from Windows: 'wsl.exe --shutdown', then reopen the distro"
      else
        note_fail "could not write /etc/wsl.conf"
      fi
    else
      note_fail "wsl/wsl.conf missing from the checkout — /etc/wsl.conf not written"
    fi
    # The counterpart lives on the Windows side and CANNOT be set from in here, so
    # it can only ever be a pointer. Worth saying out loud: a listener inside WSL2
    # is unreachable from the LAN until networkingMode=mirrored, and the symptom
    # (connection refused from another host, works from the Windows host) sends
    # people to debug the wrong layer entirely.
    blib_say "NOTE: inbound listeners need mirrored networking — see wsl/windows.wslconfig.example"
  fi
}

# The distro tier's capability declaration, re-linked over the one blib_link_os_layer just
# wired and BEFORE the managed ~/.zshrc is written — the pre-loader slot exists for this.
# shellcheck disable=SC2329
bootstrap_wire_pre_loader() {
  # ── the capability declaration's TIER ────────────────────────────────────────
  # blib_link_os_layer has just linked os/debian.capabilities, which is noble's and
  # trixie's. This repo targets three distros, and one key cannot be shared: Kali must
  # not upgrade unattended (engagement boxes are updated by hand between ops).
  #
  # A declaration is DATA and cannot probe, so the tier is chosen HERE — keyed on the
  # SAME $OS_ID that scripts/pkg-filter.sh tiers install/packages.txt on, so the
  # declaration and the package list can never disagree about which distro this is.
  #
  # Relink rather than branch the call above: blib_link_os_layer owns the default name,
  # and overriding one destination afterwards keeps this repo out of Core's contract.
  # blib_link honours BLIB_DRY, so --dry-run reports "would relink" and changes nothing.
  # The [[ -f ]] guard means adding a future tier is one file, with no edit here.
  if [[ -f "$DOTFILES/os/debian.$OS_ID.capabilities" ]]; then
    blib_say "$OS_ID tier — using os/debian.$OS_ID.capabilities for the capability declaration"
    blib_link "$DOTFILES/os/debian.$OS_ID.capabilities" "$CONFIG/zsh/os.capabilities"
  fi

  # ── the desktop layer's configs (--desktop only) ─────────────────────────────
  # Linked only when asked: ~/.xsession decides what an RDP login starts, and taking
  # it over on a box that never asked would swap someone's Xfce for i3 unannounced.
  if ((DO_DESKTOP)) && ! blib_is_wsl; then
    blib_say "desktop layer: i3, polybar, picom, alacritty, ghostty, ~/.xsession"
    blib_link "$DOTFILES/desktop/i3" "$CONFIG/i3"
    blib_link "$DOTFILES/desktop/polybar" "$CONFIG/polybar"
    blib_link "$DOTFILES/desktop/picom" "$CONFIG/picom"
    blib_link "$DOTFILES/desktop/alacritty" "$CONFIG/alacritty"
    blib_link "$DOTFILES/desktop/ghostty" "$CONFIG/ghostty"
    blib_link "$DOTFILES/desktop/xsession" "$HOME/.xsession"
  fi
}

# What only this repo knows at the end: the shadowed-tools report, printed BEFORE the
# failure tally and separately from it (nothing failed here).
# shellcheck disable=SC2329
bootstrap_closing() {
  # Reported BEFORE the failures and separately from them: nothing failed here — the
  # pinned build installed and, because ~/.local/bin precedes /usr/bin, the shell resolves
  # the right one. What is left is a stale apt package that will answer the presence guard
  # on every future run, which is exactly how the silent version of this bug survived.
  if ((${#SHADOWED_TOOLS[@]})); then
    printf '\n%s%s%s %s\n' "${UX_YEL:-}" "${UX_WARN:-!}" "${UX_RST:-}" \
      "${#SHADOWED_TOOLS[@]} tool(s) are installed from apt BELOW the floor Core needs:"
    printf '    - %s\n' "${SHADOWED_TOOLS[@]}"
    printf '    %s\n' \
      "The pinned build in ~/.local/bin shadows each of these, so the shell is correct." \
      "Purge the apt package anyway — otherwise it keeps satisfying the presence guard," \
      "and any PATH that does not put ~/.local/bin first gets the old binary."
    echo
  fi
  return 0
}

blib_main "$@"
