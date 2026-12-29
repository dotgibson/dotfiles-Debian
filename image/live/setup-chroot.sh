#!/usr/bin/env bash
# image/live/setup-chroot.sh — runs inside the image while it is being built, after its
# packages are in. Runs this repo's bootstrap once, then moves what that put in a home
# directory to where every account finds it. What is left per account is links, which
# dotgibson-firstrun makes at the first login.
set -euo pipefail

repo=/etc/skel/code/dotgibson/dotfiles-Debian
export HOME=/opt/dotgibson BOOTSTRAP_LOGIN_SHELL=0 DEBIAN_FRONTEND=noninteractive
export PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin
unset XDG_CONFIG_HOME XDG_DATA_HOME XDG_STATE_HOME XDG_CACHE_HOME
mkdir -p "$HOME"

# --strict: a tool that did not install fails the build instead of shipping a gap.
"$repo/bootstrap.sh" --desktop --strict

# Remote desktop stays out. An image is copied, so one that listens on the network would do
# it everywhere, and with one shared TLS key. `./bootstrap.sh --desktop` in the checkout adds
# it to an installed machine.
apt-get purge -y --autoremove xrdp xorgxrdp ssl-cert
# op's package gives its group the number the first real account needs.
gid=999
while getent group "$gid" >/dev/null; do gid=$((gid - 1)); done
groupmod -g "$gid" onepassword-cli
chgrp onepassword-cli /usr/bin/op
chmod 2755 /usr/bin/op

# Ghostty: Debian has no package and Ghostty itself ships only a Mac app, so this is the
# community build Ghostty's own install page points Debian at, by exact checksum.
ghostty='1.4.0-0~ppa2' ghostty_sha=82cae2f554a6a666ac9a79095f32d1e9f100a000aa4ba5d45cfea22e1e16c2b6
curl -fsSL --retry 3 -o /tmp/ghostty.deb \
  "https://github.com/mkasberg/ghostty-ubuntu/releases/download/${ghostty//\~/-}/ghostty_${ghostty//\~/.}_amd64_trixie.deb"
echo "$ghostty_sha  /tmp/ghostty.deb" | sha256sum -c
apt-get install -y /tmp/ghostty.deb
ghostty --version

# ruff: Neovim expects it, and nothing in bootstrap.sh installs it.
"$HOME/.local/bin/uv" tool install ruff
rm -rf /etc/xrdp /etc/ssl/private/ssl-cert-snakeoil.key /etc/ssl/certs/ssl-cert-snakeoil.pem

# ── tools and fonts: from one home to the whole system ────────────────────────
mv "$HOME/.local/share/fonts" /usr/local/share/fonts/dotgibson
fc-cache -f
for f in "$HOME"/.local/bin/*; do
  case "${f##*/}" in clip | clip-paste) rm -f "$f" ;; *) ln -s "$f" "/usr/local/bin/${f##*/}" ;; esac
done
find "$HOME" -mindepth 1 -maxdepth 1 ! -name .local -exec rm -rf {} +
find "$HOME/.local" -mindepth 1 -maxdepth 1 ! -name bin ! -name opt ! -name share -exec rm -rf {} +
find "$HOME/.local/share" -mindepth 1 -maxdepth 1 ! -name uv -exec rm -rf {} +
chmod -R a+rX "$HOME"

# What the first account owns and can update: the live user, or whoever the installer makes.
mkdir "$HOME/share"

# The shell layer turns atuin's daemon on, so the image has to supply its unit.
install -Dm 0644 "$repo/core/examples/atuin-daemon.service" /etc/systemd/user/atuin-daemon.service
systemctl --global enable atuin-daemon.service

# ── menus in our colours ──────────────────────────────────────────────────────
# The system-wide default only: an account's own ~/.config/rofi/config.rasi wins.
# shellcheck source=core/linux-desktop/polybar/scripts/palette
source "$repo/core/linux-desktop/polybar/scripts/palette"
fg="$(sed -n 's/^foreground *= *"\(#[0-9a-f]*\)".*/\1/p' "$repo/core/linux-desktop/alacritty/alacritty.toml" | head -1)"
cat >/etc/rofi.rasi <<RASI
@theme "default"
* {
  background: $BG_DARK; lightbg: $BG; foreground: ${fg:?}; lightfg: $BLUE;
  normal-background: $BG_DARK; alternate-normal-background: $BG_DARK;
  selected-normal-background: $BLUE; selected-normal-foreground: $BG_DARK;
  border-color: $BLUE; separatorcolor: $GREY;
}
window { border: 2px; border-radius: 10px; padding: 12px; }
RASI

# ── new accounts get zsh ──────────────────────────────────────────────────────
sed -i 's|^#\?DSHELL=.*|DSHELL=/bin/zsh|' /etc/adduser.conf
sed -i 's|^#\? *SHELL=.*|SHELL=/bin/zsh|' /etc/default/useradd
chmod 0755 /usr/local/bin/dotgibson-*

# ── shell and tmux plugins, so a first terminal works with no network ─────────
# Fetched by a throwaway account through the same first-login step a real one takes, which
# also proves that step.
unset HOME
adduser --quiet --disabled-password --gecos '' --home /tmp/seed seed
[[ "$(id -u seed)" == 1000 ]] || { echo "setup-chroot.sh: seed is not 1000" >&2; exit 1; }
mkdir -p /opt/dotgibson/share/{nvim,mise,rustup,cargo}
chown -R seed: /opt/dotgibson/share
runuser -u seed -- env -i HOME=/tmp/seed USER=seed TERM=xterm-256color PATH="$PATH" LANG=C.UTF-8 \
  MISE_GITHUB_TOKEN="${MISE_GITHUB_TOKEN:-}" bash -euo pipefail <<'SEED'
cd
dotgibson-firstrun || { cat .local/state/dotgibson-firstrun.log; exit 1; }
[[ -x .xsession && -e .zshrc ]]
zsh -ic 'for k in "${(@k)ZPLUGIN_PINS}"; do [[ -d $ZPLUGINDIR/${k:t} ]] || _zplugin_load ${k:h} ${k:t}; done' </dev/null
tmux new-session -d -s seed
.config/tmux/plugins/tpm/bin/install_plugins
tmux kill-server || true
code/dotgibson/dotfiles-Debian/image/live/everything.sh
# core-doctor has to find every tool it knows, optional ones included.
report="$(zsh -ic 'core-doctor --json' </dev/null 2>/dev/null | grep '^{')"
absent="$(jq -r '(.tools + .wired) | to_entries[] | select(.value | not).key' <<<"$report")"
[[ -z "$absent" ]] || { echo "core-doctor: missing or not set up:" $absent; exit 1; }
echo "seeded: $(ls .local/share/zsh/plugins .config/tmux/plugins | tr '\n' ' ')"
SEED
mkdir -p /etc/skel/.local/share/zsh /etc/skel/.config/tmux
cp -r /tmp/seed/.local/share/zsh/plugins /etc/skel/.local/share/zsh/
cp -r /tmp/seed/.config/tmux/plugins /etc/skel/.config/tmux/
chown -R root:root /etc/skel
# The shell leaves background work behind, and an account in use cannot be removed.
while pgrep -u seed >/dev/null; do pkill -KILL -u seed || true; sleep 0.2; done
deluser --quiet --remove-home seed

# ── the installer, under our name ─────────────────────────────────────────────
# bootloaderEntryName stays "Debian": Debian's signed boot loader looks in that folder.
brand=/etc/calamares/branding/debian/branding.desc
sed -i -E 's#^( *(productName|shortProductName|versionedName|shortVersionedName): *).*#\1"dotgibson"#' "$brand"
grep -q '"dotgibson"' "$brand"
sed -i 's|^Name=.*|Name=Install dotgibson|; /^Name\[/d' /usr/share/applications/calamares-install-debian.desktop
users=/etc/calamares/modules/users.conf
printf 'user:\n  shell: /bin/zsh\n' >>"$users"
# Left to guess, it finds i3 and makes that the login screen's session instead of ours.
printf 'defaultDesktopEnvironment:\n  executable: "/usr/local/bin/dotgibson-session"\n  desktopFile: "dotgibson"\n' \
  >>/etc/calamares/modules/displaymanager.conf
# What it takes off an installed system: Debian's list names packages this image never had,
# and apt refuses the whole removal over one it cannot find.
mapfile -t live_only < <(dpkg-query -W -f '${db:Status-Status} ${Package}\n' 'live-*' calamares calamares-settings-debian |
  sed -n 's/^installed //p')
{
  printf 'backend: apt\n\noperations:\n  - remove:\n'
  printf "      - '%s'\n" "${live_only[@]}"
} >/etc/calamares/modules/packages.conf
cat /etc/calamares/modules/packages.conf
apt-get -s --purge remove "${live_only[@]}"

# ── the first account's number is free ────────────────────────────────────────
left="$(getent passwd | cat - <(getent group) | awk -F: '$3 >= 1000 && $3 < 60000 {print $1 ":" $3}')"
[[ -z "$left" ]] || { echo "setup-chroot.sh: left over: $left" >&2; exit 1; }

# ── nothing machine-specific in a copied image ────────────────────────────────
rm -rf /root/.cache /root/go /tmp/* /var/tmp/*
apt-get clean
: >/etc/machine-id
rm -f /var/lib/dbus/machine-id /var/lib/systemd/random-seed
