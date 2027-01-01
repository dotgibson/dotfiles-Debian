# Changelog

All notable changes to **dotfiles-Debian** are documented here.

The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/) and this
repo uses [Conventional Commits](https://www.conventionalcommits.org/). Release tags are
cut by the `auto-tag` workflow when a Core sync lands.

Changes to `core/` are **not** listed here — they arrive as Core releases; see
[dotfiles-core's CHANGELOG](https://github.com/dotgibson/dotfiles-core/blob/main/CHANGELOG.md) and the `core_version` in
`core.lock`.

## [Unreleased]

### Security

- **starship's floor is now 1.28.1** (GHSA-m9f3-8c77-j6v5, High). Before it, the prompt's
  `package` module runs `nimble` on a `.nimble` file in the current directory, and nimble
  executes code from that file, so `cd`-ing into a hostile repo runs its code on a box with
  Nim installed. The pin and the Kali `min:` both move from 1.28.0.
- **starship now has a 1.28.0 floor** (GHSA-r2hw-7cvg-2mf3, High). On 1.10.0 through
  1.27.0 the prompt's `rust` module runs a path read from a repo's `rust-toolchain` file,
  so cloning a hostile repo and `cd`-ing into it runs its code — and Core's prompt enables
  that module. The pinned `STARSHIP_VERSION` moves 1.26.0 → 1.28.0, and the Kali line in
  `install/packages.txt` carries `min:1.28.0`, so a Kali box whose apt build is older
  (1.27.0 today) gets the pinned release instead and is told to purge the apt copy.

### Added

- **The pinned tools install on ARM (aarch64) too.** `bootstrap.sh` skipped all fourteen of
  them on any CPU but x86-64, so an ARM server or a 64-bit Raspberry Pi got no neovim new
  enough for Core, no starship, no lazygit and so on. `install/tool-versions.env` now holds a
  second hash per tool, `scripts/update-tool-checksums.sh` refreshes both, `make tool-pins`
  checks that each CPU downloads what is pinned for it, and `arm64.yml` runs the real
  bootstrap on an ARM machine.
- **A bootable image of the whole setup** (`image/build.sh`): Debian 13 with
  `bootstrap.sh --desktop` already run, that starts from a USB stick or in a virtual machine
  and can be installed from there. For trying on your own machines; nothing is published.
  Remote desktop is left out of it on purpose. See `image/README.md`.
- **The desktop shows Debian's own wallpaper on Debian** (`install/desktop-packages.txt`), so a box
  is recognisable at a glance over RDP.
- **yazi, viddy, ouch, jnv, ast-grep, hyperfine, watchexec and jj now install with the
  bootstrap**, on noble, trixie and Kali alike. None of them is in any of the three
  archives, so they used to be "`cargo install` it yourself". `bootstrap.sh` now calls
  Core's `blib_install_tool_assets`, which fetches each missing one as a pinned release
  binary, checks its SHA-256 and copies it to `~/.local/bin`. No compiling, and a tool
  already on PATH is left alone. `DOTFILES_TOOL_ASSETS=0` turns it off. Takes effect with
  the first Core release that carries the helper; until then the call is skipped.

- **An opt-in Linux desktop layer for Kali** (`./bootstrap.sh --desktop`, `desktop/`).
  It gives a Kali VM reached over RDP the same look as the Mac and Windows hosts: i3
  with a 5px Tokyo Night border ring and AeroSpace's Alt-key bindings, polybar drawn as
  the three-island bar from Core's `desktop/PARITY.shared.md`, picom (xrender) for
  translucency and rounded corners, and Alacritty carrying the Ghostty look. A session
  with real OpenGL (the SPICE console on Proxmox's VirGL display) is detected by
  `desktop/i3/gl-mode` and gets picom's glx backend with blur, plus Ghostty if it is
  installed. xrdp sessions keep the xrender mode. The Proxmox-side steps are in
  `desktop/README.md`. It installs
  `install/desktop-packages.txt`, enables xrdp, and links `~/.xsession` so an RDP login
  starts i3. It does nothing without the flag and is skipped under WSL.

- **A desktop Kali box gets the rest of the Mac's CLI stack.** A new `# only:kali`
  Mac-parity block in `install/packages.txt` adds the Brewfile tools this repo never
  installed: `gping` (Core's `ping` alias), `git-lfs`, `git-absorb`, `onefetch`, `lnav`,
  `visidata`, `asciinema`, `fastfetch`, and the lint gate (`shellcheck`, `shfmt`,
  `pre-commit`, `gitleaks`, `lua-check`). Kali-only because noble/trixie are headless
  boxes. The kali packages lane now resolves 57 names. Eight Brewfile tools are absent
  from kali-rolling and stay out for now: `viddy`, `yazi`, `ouch`, `ast-grep`, `gh`,
  `croc`, `hyperfine`, `navi`.

- **CaskaydiaCove Nerd Font on Kali desktops.** No Debian or Kali package ships the
  patched family, so every starship/eza/lazygit/nvim glyph rendered as a box.
  `install_nerd_font` fetches the pinned `CascadiaCode.tar.xz` from nerd-fonts
  (`NERDFONT_VERSION`/`NERDFONT_SHA256`, refreshed by `scripts/update-tool-checksums.sh`)
  into `~/.local/share/fonts` and runs `fc-cache`. Kali only, and skipped under WSL,
  where the Windows terminal renders the glyphs.

- **`jc` joins the apt base stack** (dotgibson/dotfiles-core#1208) — kellyjonbrazil's
  command-output-to-JSON converter, next to `gron` in `install/packages.txt`. Untiered,
  because every target resolves it: noble 1.25.1 (universe), 26.04 1.25.5 (universe),
  trixie 1.25.4 and kali-rolling 1.25.7 (main). This is the OS-repo half of the fleet
  ratchet; Core's detection line and `core-doctor` row follow once the fleet installs it.
  The name counts quoted in the `packages` and `bootstrap` workflow comments move to 33
  untiered and 45 on Kali. The Kali figure had drifted: it read 47 while the list
  resolved 44 there.

- **`make lint` stops warning about `apt-get`, `apt-cache` and `dpkg` on every package
  verb** (dotgibson/dotfiles-core#1087, dotgibson/dotfiles-core#1104). Core's capability
  cross-check warns when a `PKG_*` verb's leading binary is absent from
  `install/packages.txt`. All three are base-system on any Debian box, and that file
  records what this repo ADDS — so the check fired on **10 verbs per declaration**, the
  loudest in the fleet, because the verbs here split across three binaries rather than
  one. That buried the one case it exists to catch: a verb naming a tool nothing installs.
  `PKG_UNLISTED_TOOLS=apt-get apt-cache dpkg` declares the exceptions in both the Debian
  and Kali declarations, and both now validate with zero warnings.

  Kept honest from both ends: a name no declared verb runs is a FAILURE, and so is a name
  `packages.txt` actually installs. Needs Core **≥ 7.10.0** vendored — an older validator
  rejects the key outright.

- **The README opens with a rendered terminal hero** (dotgibson/dotfiles-core#948).
  `assets/demo.gif` is filmed from `assets/demo.tape`, which dotfiles-core generates from
  one shared template for all nine OS and role repos — the same tour everywhere, plus the
  one command that is this repo's own: `up -n` resolving to `sudo apt-get full-upgrade`.
  The tape is generated (edit dotfiles-core's `assets/hero.tape.in`, not the tape);
  re-render with `vhs assets/demo.tape` on a Debian box after a prompt or tooling change,
  then `gifsicle -O3 --lossy=80 --colors 64` — the raw render is over Core's 2 MiB
  ceiling, the optimised one is not.

- **`make test` and `make core-verify`** — the two canonical fleet verbs this repo was
  missing (dotgibson/dotfiles-core#691, reported by dotgibson/dotfiles-core#846's
  register). Core now declares one `make` vocabulary for every repo that vendors it —
  `help`, `lint`, `check`, `dry-run`, `packages-check`, `core-verify`, `test` — after
  nine repos turned out to speak nine dialects, with "verify core" alone spelled five
  ways. `test` runs the repo's own suite, which today is exactly
  `test/check-packages.sh`, so `packages-check` is its only prerequisite rather than a
  copied command line; it is declared `.PHONY` because it names the `test/` directory it
  runs and an undeclared `test:` would report "up to date" and run nothing. The
  requirement is that the canonical name **exists**, not that the old one dies, so
  `integrity` stays as a `.PHONY` alias of `core-verify` and muscle memory survives.
  Verify from a Core checkout beside this one with `make fleet-vocabulary`.

- **`os/debian.capabilities` and `os/debian.kali.capabilities`** — this repo's Core v5
  capability declarations (dotgibson/dotfiles-core#663, #667). Core's `up`, maint runner
  and `core-doctor` now dispatch through them. The apt verbs are identical on all three
  targets, so almost everything is shared; **exactly one key differs**, and it is why
  there are two files: Kali does not declare `MAINT_UNATTENDED_UPGRADE`, because
  engagement boxes are updated by hand between ops and a background full-upgrade
  mid-engagement destroys the reproducibility findings rest on. `bootstrap.sh` relinks the
  Kali file over the default, keyed on the **same `$OS_ID`** that `scripts/pkg-filter.sh`
  tiers `install/packages.txt` on — so the declaration and the package list agree by
  construction rather than by coincidence, and a future tier is one new file with no code
  change.
- `TOOLS_OPTIN` declares `jj` and `ast-grep` opt-in on this family — they are `—` on noble
  and trixie and cargo-only on Kali. Core's single list could not say "opt-in there,
  expected here", so `core-doctor` reported them as missing-and-expected on every box
  (dotgibson/dotfiles-core#666). `dust` is deliberately **not** in that list: it is
  present here, just installed out of band under its plain name.
- **`make capabilities`** — validates `os/*.capabilities` against Core's schema via the
  vendored `core/scripts/check-capabilities.sh`, and runs as part of `make lint`.
- Initial `dotfiles-Debian` OS-native layer: the Debian-family repo the fleet had
  planned, cancelled, and left a note against in `dotfiles-core/scripts/os-repos.txt`.
  Targets **Ubuntu 24.04 LTS** on headless SSH-only machines; `debian:trixie` is a
  blocking CI lane because the repo is named for the family, not one distro.
- `install/tool-versions.env` — version + SHA-256 pins for the twelve tools a frozen
  LTS cannot supply, with `scripts/update-tool-checksums.sh` to refresh them
  (`--check` to assert, `--latest` to report newer upstream releases).
- `test/check-packages.sh` — resolves every manifest name with
  `apt-get install --simulate` (apt's real resolver, unlike `apt-cache`, which exits 0
  on unknown names and non-zero on installable virtual ones) **and** enforces the
  `# min:X.Y.Z` version floors declared in `install/packages.txt`. Wired to
  `make packages-check` and the `packages` workflow.
- `verified_tree_install` alongside `verified_install` in `bootstrap.sh`. Neovim ships
  a directory tree (`bin/`, `lib/`, `share/nvim/runtime`), not a lone binary — copying
  just `bin/nvim` yields an editor whose `$VIMRUNTIME` points at nothing.
- `verified_install` handles all three shapes upstreams actually ship — `.tar.gz`,
  plain `.gz` (tree-sitter) and `.zip` (procs) — and takes an optional inner-binary
  name for assets whose executable is named differently from the command.

### Changed

- **The desktop is now Core's, the same one on every Linux distro** (`core/linux-desktop/`,
  Core v7.22.1), and this repo's own `desktop/` is gone. `./bootstrap.sh --desktop` works as
  before, and now matches the Mac's terminal: JetBrains Mono at the Mac's size and spacing.
  The bar shows the distro's own logo, a menu bar appears at the top edge, and there is a
  wallpaper. This repo keeps only the package names. **On a box that already runs the
  desktop, re-run `./bootstrap.sh --desktop` right after pulling**: until then its links
  point at the deleted folder. A plain or `--links-only` run repairs those links too.

- **tmux auto-attaches over ssh too** (`os/debian.zsh`). The `$SSH_CONNECTION` skip is gone:
  an ssh login lands in the persistent `main` session, so a dropped link no longer loses your
  work. The skip existed to avoid nested tmux; Core now handles nesting itself (the outer tmux
  goes passthrough for the length of the ssh and the bar here shows `󰒋 <host> · L2`,
  dotgibson/dotfiles-core#1318). `DEBIAN_NO_TMUX` / `DOTFILES_NO_AUTOTMUX` still opt out.
  Merge after the Core release carrying #1318 has synced here, or the first ssh login nests
  the old way.

- **`bootstrap.sh` runs on Core's bootstrap driver, `blib_main`** (dotgibson/dotfiles-core#986).
  The shared half — the flag loop, the escalator, the sudo keepalive, the Core symlink
  surface, the OS overlays, the managed `~/.zshrc`, the login shell, the closing report — now
  runs from one definition in `core/lib/bootstrap-lib.sh` (vendored since v7.4.0). This file
  declares what it is (`BOOTSTRAP_OS=debian`) and keeps only what is Debian's: the
  three-distro OS guard and preflight as `bootstrap_guard`, the apt provisioning with its
  tiered package list and pinned out-of-band installs as `bootstrap_provision` (body
  unchanged), the dry-run preview as `bootstrap_check`, the distro tier's capability re-link
  as `bootstrap_wire_pre_loader` (the slot exists for exactly this: it must land before the
  managed `~/.zshrc` is written), the shadowed-tools report as `bootstrap_closing`, and
  `--no-upgrade` / `--no-unattended` / `--force-os` through `bootstrap_flag`. 962 → 876
  lines. One convention change: an unknown flag exits **2** (usage error), not 1, which stays
  for real failures. Same links, same loader, same exit codes otherwise.

- **`make check` runs Core's vendored `check-links.sh` instead of its own copy of the
  hermetic `--links-only` gate** (dotgibson/dotfiles-core#975, #852). The recipe carried one
  of four near-identical copies of that block across the fleet, and they drifted the way copies
  do: #852 found the same non-hermetic-HOME defect in three of them at once and had to fix it
  three times by hand. The script has been vendored as `core/scripts/check-links.sh` since
  then with its consumer named "as intent rather than as a file" — nine releases later no
  Makefile had followed. Now this one calls it: the Core graph is the script's own default,
  and `--require` adds the four things this repo's OS layer wires on top (`80-os.zsh`,
  `os.capabilities`, tmux `os.conf`, git `os.gitconfig`). Exit 2 is the drift signal, 1 means
  the check could not run.

- **`bootstrap.sh` runs on Core's escalation, sudo-keepalive and failure-tally helpers
  instead of private copies** (dotgibson/dotfiles-core#867). `blib_resolve_su` replaces the
  hand-rolled root/sudo/doas probe — the same `$EUID` string compare, plus an absolute path
  for the escalator, and `--require` only when packages will actually be installed, so
  `--dry-run` no longer demands one. `blib_sudo_keepalive_start` / `_stop` replace the
  private refresher loop and its trap. `note_fail` is now a one-line shim over
  `blib_note_fail`, and the closing report comes from `blib_failures_report` — which means
  the failures the shared lib records **itself** (the tpm clone, `blib_install_system_file`)
  finally appear in it instead of being dropped. Output and `--strict` semantics are
  unchanged; the one visible difference is that hint lines print the escalator's full path
  (`/usr/bin/sudo apt-get purge …`). Closes this repo's four rows in Core's `audit-core.sh` §5f
  ledger, which had read 1/9 (Gentoo only) since dotgibson/dotfiles-core#748.

### Notes on what is deliberately absent

- `neovim` and `tree-sitter-cli` are **not** in `install/packages.txt`. Ubuntu 24.04
  resolves both (0.9.5 and 0.20.8) and both are far below what Core requires (0.12 and
  0.26.1) — which is exactly why the version-floor check exists; resolution alone would
  have called that box healthy.
- `yq` in either spelling: noble's `yq` is kislyuk's Python tool, and the Go `yq-go`
  this stack means is sid-only. Installed via `go install` instead.
- `cargo`, and therefore `yazi`/`ast-grep`/`viddy`: noble's rustc is 1.75, too old to
  build them. All are `HAVE_*`-guarded in Core, so the shell degrades cleanly.
- `wl-clipboard`/`xclip`: no display on these headless ubuntu/debian boxes. Tiered in
  for Kali (`# only:kali`), which runs under WSL2 with WSLg. Copying still works
  regardless: Core's `clip` falls back to OSC 52 when it finds no local backend.
  Pasting does not, deliberately — see the README's *Headless clipboard* note.
- PPAs, in any form. They are keyed to an Ubuntu series and would break the Debian
  lane; vendor-signed apt repos (Charm, 1Password) are used instead.

### Fixed

- **An automatic nightly upgrade no longer stops at a config file you edited**
  (`PKG_UNATTENDED_ARGS` in `os/debian.capabilities`, Debian and Ubuntu only). When a package
  shipped a new version of one, dpkg asked which to keep, and with nobody there it failed and
  left the package half installed. Your version is kept now, with the new one beside it as
  `<file>.dpkg-dist`. The upgrade also waits up to ten minutes for `unattended-upgrades` to
  finish instead of failing at once. `up` still asks. If `maint-install --auto` is already on,
  run it once more so its sudo rule matches.

- **The power popup's last icon is no longer clipped.** The glyphs draw wider than their
  cell and polybar clips at the content edge, so the power-off icon lost its right side.
  Each icon now carries a space either side instead of a module margin.
- **Leaving an ssh login to a box with a desktop session takes two Ctrl-Ds again, not
  three.** Core's tmux sets `detach-on-destroy off`, so closing the auto-attached `main`
  session jumped you into `desktop` instead of back to the login shell. The auto-attach
  now turns it back on for the session it attaches.
- **The power icon is no longer clipped by the island's right end.** Its glyph draws
  wider than its cell, and with no space after it the rounded cap painted over its edge.

- **The Kali logo, network speed and power icon now sit at the island edges, as on the
  Mac.** The last pass trimmed them with `format-padding-left`/`-right`, which polybar
  silently ignores (only `format-padding` exists), so only the clock changed. The
  spacing is now written into each format.

- **The desktop bar's power menu drops down under the bar, as the Mac's does.** Clicking
  the power icon used to unfold lock and logout sideways inside the right island, which
  pushed it off the screen edge and hid restart and shut down. It now opens a small
  rounded panel under the island with all four (`scripts/power-menu.sh`, `[bar/power-menu]`);
  a second click closes it. The logo, clock and network readout also lose the extra cell
  of padding inside their caps, so the islands hug their contents like sketchybar's.

- **Desktop bar and terminal now match the Mac side by side.** The bar font drops from
  15 to 13.5 (the same clock text measured 11% wider than sketchybar's), which also stops
  the right island running past the screen edge; the clock span narrows to 280 to fit;
  a gap now separates the Kali logo from the first workspace pill; and Alacritty's
  opacity rises to 0.9, because without Ghostty's blur 0.75 let the bright wallpaper
  wash the terminal out.

- **The Kali desktop matches the Mac side by side.** Workspaces 1–5 are always on the
  bar, grey until focused, as sketchybar shows them (polybar's i3 module listed only the
  ones that existed, so a fresh login showed a lone "1"; new
  `desktop/polybar/scripts/workspaces.sh`). The disk readout shows the space left
  (`68G`) like the Mac's, still coloured by the used-% threshold. The clock island fits
  its text instead of a fixed width. The window ring is 3px with tight gaps, measured
  against the Mac's JankyBorders ring, instead of 5px with 8px gaps.

- **The desktop bar's right island no longer cuts off its readouts.** It was a fixed share
  of the screen, so on a wide RDP session the memory, CPU and power items fell off the end.
  It now fits its content and sits flush right, drawn by its modules with rounded green
  ends the way the left island is, and the network readout uses the contract's compact
  units (`↓24K ↑17K`, new `desktop/polybar/scripts/net.sh`) instead of `0 KB/s`.

- **The bar's Kali logo no longer touches the workspace number.** The dragon glyph is
  wider than its cell, so the logo gets two cells of padding after it.

- **The Kali desktop has a wallpaper again.** `xsetroot -solid` publishes no root
  pixmap, so picom painted the desktop plain black. `desktop/i3/display-setup` now sets
  Kali's default wallpaper with `feh` (new in `install/desktop-packages.txt`), or the
  picture named in `~/.config/dotfiles/desktop-wallpaper`.

- **Desktop terminals no longer mirror the ssh session.** Both attached tmux's `main`.
  `desktop/i3/term` now sets `DEBIAN_TMUX_SESSION=desktop`, which `os/debian.zsh`
  honours in place of `main`.

- **picom's xrender mode repaints the whole screen** (`use-damage = false`), to stop a
  just-focused window going black over xrdp.

- **Kali's top panel can be revealed from a windowed remote session.** It used to
  appear only when the pointer touched the screen's very top row, which a windowed
  RDP or SPICE client's title bar gets in the way of. It now appears anywhere in the
  empty strip above the bar islands (`desktop/i3/kali-panel`).

- **The bar's front_app item shows the application's name** ("Alacritty", "Firefox"),
  as sketchybar does, instead of the window title, which changed with every prompt and
  page. `desktop/polybar/scripts/front-app.sh` follows the focused window's class.

- **The bar's left island ends right after the weather**, with its blue rim all the way
  round, as Zebar's does, instead of running on as a fixed-width box. The bar behind it
  is now transparent and the island is drawn by its modules, with the rounded ends
  coming from a four-glyph font that ships with the bar
  (`desktop/polybar/fonts/dotgibson-caps.otf`, regenerated by `gen-caps.py`).
  `launch.sh` registers the font on first launch.

- **The Kali VM's display no longer comes back at 1280x800 after a reboot.** A
  Proxmox VirGL display boots at that size, and nothing resizes it until a SPICE agent
  runs, which never happens at the login screen. The new `desktop/i3/display-mode`
  switches the virtual output to its preferred mode (the client monitor's size) when no
  agent is running. i3 runs it at session start and on every resize, and `--desktop`
  installs it as lightdm's `display-setup-script` for the login screen. Pin a size with
  `DOTFILES_DESKTOP_RES` or `~/.config/dotfiles/desktop-resolution`. It always exits 0,
  because lightdm treats a failing setup script as a dead seat.
- **The bar islands fit their content on a large screen.** At 2560x1440 the clock
  island cut off "PM" (230px is now 270px), and the 40% / 30% side islands left most of
  their length empty. `desktop/i3/display-setup` now sizes them at 600px and 640px,
  scaled for DPI, and falls back to the old shares on a narrow screen.
- **Kali's own top panel appears when the pointer touches the top edge**, the way the
  macOS menu bar slides in over sketchybar. i3 docks `xfce4-panel` and keeps its space,
  so the panel's own autohide cannot work. `desktop/i3/kali-panel` hides and shows it
  instead, keeps it open while one of its menus is open, and lends i3's top gap so the
  windows do not move. The bar's Kali logo reloads the bar, as the Apple logo does.

- **The Kali desktop on a full-screen SPICE console** (found on the first real login).
  `--desktop` now installs `xserver-xorg-input-all`, without which a minimal Kali's
  login screen ignores the keyboard, and enables `spice-vdagentd`. i3 starts the
  per-session SPICE agent through `desktop/i3/spice-agent`, since it does not read
  `/etc/xdg/autostart`, so clipboard sharing and resize-to-window work.
  `desktop/i3/screen-watch` reruns the new `desktop/i3/display-setup` on every screen
  resize, so the bar and gaps follow a full-screen toggle or an RDP reconnect. A DPI
  knob (`DOTFILES_DESKTOP_DPI`, or `~/.config/dotfiles/desktop-dpi`) scales the bar,
  gaps, borders and `Xft.dpi` for a Windows host at 125% or 150%. `desktop/README.md`
  adds the Proxmox firewall rule for the SPICE proxy and the client hosts entry.

- **Kali no longer gets `unattended-upgrades` configured.** `os/debian.kali.capabilities`
  declares that Kali must not upgrade unattended (engagement boxes are updated by hand
  between ops), but `bootstrap.sh` still installed `unattended-upgrades` and wrote
  `/etc/apt/apt.conf.d/20auto-upgrades` on every Kali run that did not pass
  `--no-unattended`. The step now skips itself on `ID=kali`, keyed on the same `$OS_ID`
  as the package tier, and `--dry-run` says so. The `unattended-upgrades` package itself
  is now `# skip:kali` in `install/packages.txt` too, so its debconf default cannot turn
  it on behind the bootstrap's back (Kali resolves 44 names, down from 45). Ubuntu and
  Debian are unchanged. A Kali
  box bootstrapped before this keeps the file it already has; delete
  `/etc/apt/apt.conf.d/20auto-upgrades` to undo it.

- **`TOOLS_OPTIN` opts `yazi` and `viddy` in on both editions** (dotgibson/dotfiles-core#1239).
  dotgibson/dotfiles-core#1210 corrected PORTING-MATRIX.md's Kali cells for both tools from
  `cargo³` to `cargo²¹`: this repo installs Kali's cargo but cargo-installs neither. That made
  them cell-level opt-ins, and without them core-doctor rendered a false `✗` for each on every
  Kali box. Core's fan-out audit caught the stale declaration and held the v7.14.0 sync back
  until this landed.

- **The tmux auto-attach honours `DOTFILES_NO_AUTOTMUX`, the fleet's one opt-out name**
  (dotgibson/dotfiles-core#877). MacBook, openSUSE and Gentoo already read it; this layer
  attached unconditionally for any interactive TTY, which is how dotfiles-core's README hero
  render — a vhs session that sources this layer — typed its whole tour into a fresh `main`
  session. Core's `gen-hero-tape.sh` now refuses to render a hero on a layer that does not
  honour the knob. Export `DOTFILES_NO_AUTOTMUX=1` for any harness that drives an interactive
  zsh and must not land in tmux. `DEBIAN_NO_TMUX` keeps working alongside it.

- **`make markdown` probed for a global, unpinned `markdownlint-cli2` — so on a normal box it
  never linted anything** (dotgibson/dotfiles-core#873). Nothing in this repo's bootstrap
  installs `markdownlint-cli2` globally; it is npm-only. So unless the operator had
  separately run `npm i -g markdownlint-cli2`, the guard fired on every invocation and the
  target skipped, cleanly and with exit 0, forever. That is a correct guard doing exactly
  what it says — and a local mirror of a **blocking** CI gate that has never mirrored
  anything. dotgibson/dotfiles-core#775 fixed this target's skip guard and its file scope;
  neither defect could bite while the target never ran at all. And where the binary *was*
  installed it was whatever version npm last put there, while `lint-call.yml` installs the
  pinned `MARKDOWNLINT_VERSION` — so a rule that changes across a bump reds a required check
  against a green local run. It now runs the **pinned** version through `npx`, reading the
  number from the vendored `core/scripts/tool-versions.env` rather than restating it, and
  **refuses** rather than guess if that pin is unreadable — a silently-unpinned lint being
  the thing this fixes. `npx` needs only node, which is far likelier present than a global
  markdownlint install, and still self-skips without it so `make lint` works on a bare box.
  Converges on the shape `dotfiles-Offense` and `dotfiles-Defense` already run.
- **`bootstrap.sh`'s `PATH` is not the shell's `PATH` — adopt `blib_user_bindirs_on_path`**
  (dotgibson/dotfiles-core#748). Replaces the hand-rolled `export PATH="$HOME/.local/bin:$HOME/.cargo/bin:$PATH"` prelude. `~/.local/bin`, `~/.cargo/bin` and `$GOBIN` reach
  `PATH` only through the zsh layer, i.e. only inside a Core shell — which does not exist
  while `bootstrap.sh` runs. So every `command -v <tool>` guard here was answered by the
  PATH of whatever shell launched the bootstrap: on a fresh box, bash, with none of them.
  That is wasted work when the guard picks whether to reinstall, and a **wrong answer** when
  it picks a branch — `dotfiles-openSUSE` probed `command -v mise` for a mise `mise.run` had
  written to `~/.local/bin` moments earlier, both arms of its Go fallback missed, and the run
  exited 2 on every bootstrap. No stubbed CI leg can see that: a stub installs nothing, so
  "is the tool present afterwards" can never fail under one. Core has shipped
  `blib_user_bindirs_on_path` for exactly this since dotgibson/dotfiles-core#425 — it resolves
  `CARGO_HOME` and `GOBIN`/`GOPATH` rather than hard-coding them, and adds only directories
  that **exist**, so it is called again after an installer creates one. The directory this script installs into is `mkdir -p`'d before the helper runs, and the second refresh sits immediately after the `verified_install` block: the helper adds only directories that already **exist**, so a straight swap for the old unconditional `export` would have dropped `~/.local/bin` for the whole first run and made the `command -v uv` (ty route) and `command -v atuin` (daemon unit) probes miss binaries this script had just written. The literal list was a fork of Core's helper and was missing `GOBIN` — harmless only because this script sets it to `~/.local/bin` itself. A second call now runs after the `verified_install` block, which on a first run is what creates `~/.local/bin`.
- **`make check` was not hermetic, and wrote Core into your real config dir
  (dotgibson/dotfiles-core#852).** The target promises "a hermetic `--links-only` run
  against a throwaway HOME" and redirected only `HOME` — but `bootstrap.sh` resolves its
  target as `CONFIG="${XDG_CONFIG_HOME:-$HOME/.config}"`, and `core/lib/bootstrap-lib.sh`
  defaults `XDG_CONFIG_HOME`, `XDG_STATE_HOME`, `XDG_CACHE_HOME`, `XDG_DATA_HOME` and
  `ZDOTDIR` the same way. A `:-`/`:=` default applies **only when the variable is unset**,
  so for anyone who exports `XDG_CONFIG_HOME` the run wired Core into their live config
  tree and then failed its own assertions, which look under the temp dir bootstrap never
  touched — a gate that mutates the box it was only supposed to inspect, then blames the
  tree. Reproduced against the byte-identical recipe in `dotfiles-Fedora`
  (dotgibson/dotfiles-Fedora#153); only the package manager differs between the two repos
  here, and the `--links-only` path is the same Core code. Fixed with `env -u` for the
  five variables the bootstrap path consults — the fix `dotfiles-openSUSE` had already
  reached locally.
- **`make check`'s `mktemp -d` was unguarded**, so a failure left `$tmp` empty and the
  next line ran `mkdir -p "$tmp/.config/tmux/plugins/tpm"` — `/.config/…` on the real
  filesystem. It now refuses, and a `trap` replaces the two hand-placed `rm -rf`s so an
  interrupted run cleans up too.
- **`make check` accepted a commented-out loader line.** `grep -q "source .*loader.zsh"`
  matched `# source ~/.config/zsh/loader.zsh`, and its unescaped `.` also matched
  `loaderXzsh`. Now `grep -qE '^[^#]*source .*loader\.zsh'`, and both `~/.zshrc` greps
  are `2>/dev/null` so a missing file reports once instead of twice.

- `make zsh-syntax` printed "zsh not installed — skipping" and then ran `zsh -n`
  anyway. Each `make` recipe line runs in its own shell, so the guard's `exit 0` only
  ended that line. The same shape is still present in the other OS repos' Makefiles.
- **`make markdown` had the same defect, and it was still live here.** Without a global
  `markdownlint-cli2` it printed "not installed — skipping" and then ran the linter
  anyway, failing with `Error 127`. Collapsed into one recipe line, so the skip is a real
  skip. Of the fleet, `dotfiles-Fedora` carries this target byte-for-byte (also live);
  `dotfiles-Offense` and `dotfiles-Defense` have the same shape guarding `npx` instead
  (latent — it only bites where `npx` is absent); `dotfiles-MacBook` already fixed its
  copy; Alpine, Arch, Gentoo and openSUSE have no markdown target at all.
- **`make markdown` also scanned the wrong files.** It globbed `'*.md'`, which is
  top-level only, while the reusable gate's markdown leg — **blocking** since
  dotgibson/dotfiles-core#592 — lints `git ls-files '*.md' ':!:core/**'`, recursively. The three
  `.github/` markdown files were therefore enforced by a required check and invisible
  locally, so this target could read green against a red PR. It now uses the same
  pathspec via a new `MD_FILES`. All nine files lint clean, so nothing was hiding.
- `.markdownlint.jsonc`'s header claimed the rules were "mirrored from Core rather than
  CI-enforced" and that "lint.yml skips `**.md` entirely". Both were true when written and
  neither survived dotgibson/dotfiles-core#592.
