<!-- Back to top link -->
<a id="readme-top"></a>

<!-- Project Shields -->
<div align="center"><nobr>

[![dotgibson][dotgibson-shield]][dotgibson-url]<!--
-->[![CI][ci-shield]][ci-url]<!--
-->![Last Commit][lastcommit-shield]<!--
-->[![Contributors][contributors-shield]][contributors-url]<!--
-->[![Forks][forks-shield]][forks-url]<!--
-->[![Stargazers][stars-shield]][stars-url]<!--
-->[![Issues][issues-shield]][issues-url]<!--
-->[![MIT License][license-shield]][license-url]

</nobr></div>

<!-- PROJECT LOGO -->
<br />
<div align="center">
  <a href="https://github.com/dotgibson/">
    <img src="https://raw.githubusercontent.com/dotgibson/.github/main/profile/logo.png" alt="Logo" width="80" height="80">
  </a>

  <h3 align="center">🎩 dotfiles-Debian</h3>

  <p align="center">
    The Debian-family OS-native layer — Ubuntu 24.04 LTS, Debian trixie, Kali rolling.
    <br />
    <a href="https://dotgibson.g3rt.com/docs"><strong>Explore the docs »</strong></a>
    <br />
    <br />
    <a href="https://dotgibson.g3rt.com/playground/">View Demo</a>
    &middot;
    <a href="https://github.com/dotgibson/dotfiles-Debian/issues/new?labels=bug">Report Bug</a>
    &middot;
    <a href="https://github.com/dotgibson/dotfiles-Debian/issues/new?labels=enhancement">Request Feature</a>
  </p>
</div>

<!-- TABLE OF CONTENTS -->
<details>
  <summary>Table of Contents</summary>
  <ol>
    <li>
      <a href="#about-the-project">About The Project</a>
      <ul>
        <li><a href="#languages">Languages</a></li>
        <li><a href="#tools">Tools</a></li>
      </ul>
    </li>
    <li><a href="#getting-started">Getting Started</a></li>
    <li><a href="#whats-in-this-layer">What's In This Layer</a></li>
    <li><a href="#contributing">Contributing</a></li>
    <li><a href="#license">License</a></li>
    <li><a href="#contact">Contact</a></li>
  </ol>
</details>

<!-- ABOUT THE PROJECT -->
## About The Project

[![dotfiles-Debian — terminal demo][product-screenshot]](https://dotgibson.g3rt.com)

**`dotfiles-Debian` is the OS-native layer for the Debian family** — one node in a
cross-platform dotfiles system. The shared **Core** (zsh, tmux, Neovim, git,
starship, mise) is authored once in
[`dotfiles-core`](https://github.com/dotgibson/dotfiles-core) and vendored under
`core/` via `git subtree`, so a clone is self-contained. This repo adds only what
is genuinely Debian-family: the `apt` package list, the out-of-band installs that
a frozen archive forces, paths, and AppArmor helpers.

**Targets: Ubuntu 24.04 LTS (noble), Debian trixie, and Kali rolling.** All three
are gated in CI. noble is the primary — the headless SSH-only boxes this repo was
written for — trixie proves the repo's name is not a lie, and Kali arrived when
`dotfiles-Offense` shed its OS-native half to become a pure Role layer stacking on
this one.

Kali is the interesting one: it tracks **sid**, so where noble is frozen and forces
a dozen tools out of apt, Kali simply has them. `install/packages.txt` therefore
carries a **distro tier** — `# only:<ids>` / `# skip:<ids>` annotations read by
`scripts/pkg-filter.sh` — so one manifest serves all three without a second file to
drift. Unannotated lines, which are most of them, apply everywhere.

Derivatives (Mint, Pop!_OS, Raspbian) report `ID_LIKE=debian` and need
`--force-os` — they will probably work, they are just not gated.

### Why this repo installs so much outside apt

Ubuntu LTS froze in April 2024, and every other Linux repo in this fleet targets a
rolling or near-rolling distro. So more of the stack falls outside apt here than
anywhere else in the system — most sharply **neovim** (noble ships 0.9.5; Core's
pinned nvim-treesitter needs 0.12) and **tree-sitter-cli** (noble 0.20.8, floor
0.26.1). Those arrive as pinned, SHA-256-verified upstream release assets, never
`curl | sh`; see `install/tool-versions.env`. Both x86-64 and ARM (aarch64) are pinned,
so an ARM server or a Raspberry Pi on a 64-bit OS gets the same tools. That is a property of the release
date, not a design choice. The full docs live on the [documentation site][docs].

The system is three layers, each building on the one below:

| Layer | Lives in | Owns |
| --- | --- | --- |
| **Core** | [`dotfiles-core`](https://github.com/dotgibson/dotfiles-core) → vendored into every OS repo's `core/` | zsh, tmux, nvim, git, starship — identical everywhere |
| **OS-native** | **this repo** + `dotfiles-{MacBook,Windows,Fedora,Arch,openSUSE,Alpine,Gentoo}` | package manager, clipboard, paths |
| **Role** | `dotfiles-Offense`, `dotfiles-Defense` | offensive / defensive tooling |

### Languages

No new languages — this layer is shell and package config over
[Core's language stack](https://github.com/dotgibson/dotfiles-core#languages).

### Tools

- [![Ubuntu][ubuntu-shield]][ubuntu-url]
- [![Debian][debian-shield]][debian-url]
- [![APT][apt-shield]][apt-url]

<p align="right">(<a href="#readme-top">back to top</a>)</p>

<!-- GETTING STARTED -->
## Getting Started

### Prerequisites

An Ubuntu 24.04 LTS box (Desktop or Server) or Debian trixie, plus **`curl`** — `bootstrap.sh`
fetches the pinned upstream assets apt cannot supply, so it checks for curl up front and
stops with the full list if anything it needs is missing. Most desktop and server installs
already have it; a minimal or container image may not (`sudo apt-get install -y curl`).

**Git** is only needed for the one-time `tpm` clone, and its absence is a warning rather than
a stop — a run without git wires everything else and tells you how to finish. You will want it
anyway to clone this repo.

Everything else — zsh, tmux, nvim, starship, and the modern-CLI stack — is provisioned by
`bootstrap.sh`.

### Installation

```bash
git clone https://github.com/dotgibson/dotfiles-Debian ~/dotfiles-Debian
cd ~/dotfiles-Debian
./bootstrap.sh
exec zsh
```

`core/` is a vendored copy and is **already present** in a clone — there is no
submodule step. `bootstrap.sh` is idempotent: it provisions `apt` packages, installs
the pinned upstream assets apt cannot supply, and symlinks Core + the Debian layer
into place.

Not sure what it will do to a machine that already has dotfiles? Preview it — this
changes nothing:

```bash
./bootstrap.sh --dry-run
```

| Flag | Effect |
| --- | --- |
| `--dry-run` | Print the full plan (packages *and* symlinks); mutate nothing |
| `--links-only` | Re-link only — no `apt`, no downloads |
| `--no-upgrade` | `apt update` but skip the `full-upgrade` |
| `--no-unattended` | Don't configure `unattended-upgrades` (Kali never gets it: engagement boxes are updated by hand) |
| `--only` / `--skip` | Restrict wiring to module groups: `zsh nvim tmux git prompt tools` |
| `--strict` | Exit non-zero if any best-effort step failed |
| `--force-os` | Allow a Debian-*like* distro (Mint, Pop!_OS, Raspbian) |

It needs root only to install packages, and resolves that once — running as root
(a container, a WSL first boot) works with no `sudo` installed at all. Existing files
are always backed up to `<file>.pre-dotfiles.<epoch>` before being replaced.

<p align="right">(<a href="#readme-top">back to top</a>)</p>

<!-- WHAT'S IN THIS LAYER -->
## What's In This Layer

Only what changes with the OS. The heavy lifting — the shell modules, editor, and
prompt — comes from vendored Core; this repo owns the Debian-family specifics:

- `bootstrap.sh` — `apt` provision + the pinned out-of-band installs + Core/OS
  symlink wiring (idempotent)
- `install/packages.txt` — only what apt can honestly satisfy, with `# min:` version
  floors; both resolution and floors are gated by the `packages` workflow on
  `ubuntu:24.04` and `debian:trixie`
- `install/tool-versions.env` — the pinned, SHA-256-verified upstream assets
  (`scripts/update-tool-checksums.sh` refreshes them; `--latest` reports newer releases)
- `test/check-packages.sh` — the resolution + floor gate, also `make packages-check`
  and `make test` (the repo's whole suite today)
- `os/debian.zsh` — apt/AppArmor/unattended-upgrades aliases → `~/.config/zsh/80-os.zsh`
- `os/debian.conf` / `os/debian.gitconfig` — the tmux + git OS overlays
- `aliases.md` — the Debian alias cheat sheet (dotfiles-core's
  [`aliases.md`](https://github.com/dotgibson/dotfiles-core/blob/main/aliases.md) covers the universal ones)
- `core/` — vendored from `dotfiles-core` (read-only here; edit upstream)

The things that actually bite here — a frozen archive, `needrestart` hanging an
unattended `apt`, and the headless clipboard's copy/paste asymmetry below — are
written up on the hub, alongside the per-distro **[porting matrix][porting]**:

> **[→ dotfiles-Debian on the documentation hub][repo-docs]**

### Headless clipboard — copy works, paste does not

The noble and trixie boxes are SSH-only, so `wl-clipboard`/`xclip` are deliberately
not installed there: no display for them to talk to. (Kali is tiered in — it runs
under WSL2 with WSLg, where `clip` execs `clip.exe` anyway.) Core's `clip` detects
WSL → macOS → Wayland → X11 and, finding none of them, falls back to **OSC 52** —
base64-encoding the copy into an escape sequence written to the controlling
terminal, which lands it on the clipboard of whatever you are sitting in front of.
`pbcopy`, tmux `copy-pipe` and nvim's `"+y` all work over plain ssh because of it.

Paste does not, and the asymmetry is deliberate: `core/bin/clip-paste` has no OSC 52
counterpart, because reading over OSC 52 means querying the terminal for a reply most
terminals refuse to send and some never answer at all. It fails with a message saying
so rather than hanging, and `pbpaste` and `"+p` go with it — use the terminal's own
paste instead.

Neovim reaches that fallback through `clip`, not through the one in
`core/nvim/lua/gerrrt/config/clipboard.lua`: that one is the `elseif` branch, taken
only when `clip` is *absent*, and bootstrap puts `clip` on PATH. So the first branch
wins — which is right, because it is the branch that carries the fallback.

Two cases still fail, both loudly. Many terminals silently drop an OSC 52 payload over
roughly 100 KB of base64, so `clip` warns when one gets that large rather than letting
you believe it landed. And with no controlling terminal at all — cron, a daemon,
anything `setsid`'d — there is nothing to write the sequence to. The one exception is
tmux: `copy-pipe` runs its child under the daemonized server, which has no tty either,
so `clip` hands the payload to `tmux load-buffer -w -` from the server side instead.
Outside tmux, that case exits 1.

<p align="right">(<a href="#readme-top">back to top</a>)</p>

<!-- CONTRIBUTING -->
## Contributing

This is an **OS-native layer**, so the contribution rule is a boundary rule:

1. **Never hand-edit `core/`.** It is a vendored copy of `dotfiles-core` and is
   overwritten on the next sync. Fix shared config **upstream** in
   `dotfiles-core`, run `make audit` there, then `make sync` fans it out here.
2. **Keep changes genuinely Debian-family.** If it would be identical on every distro,
   it belongs in Core; if it changes with the operator, it belongs in a role repo.
3. **Green the lint gate.** This repo's CI runs shellcheck + `bash -n` / `zsh -n`
   on the repo-owned shell (the vendored `core/` is excluded — it is gated
   upstream).

```bash
make          # list every target
make lint     # the gate: shellcheck + bash -n + zsh -n, exactly as CI runs it
make check    # lint + a hermetic --links-only run in a throwaway HOME
make test     # the repo's own suite (test/check-packages.sh)
make hooks    # install the pre-commit hooks (shellcheck, markdownlint, gitleaks)
```

Full details in [`CONTRIBUTING.md`](CONTRIBUTING.md); the trust decisions
`bootstrap.sh` makes when it reaches outside `apt` are documented in
[`SECURITY.md`](SECURITY.md).

Structural changes to the OS-native layout start here and propagate per the
[porting matrix][porting]. Bugs and ideas: open an
[issue](https://github.com/dotgibson/dotfiles-Debian/issues).

<p align="right">(<a href="#readme-top">back to top</a>)</p>

<!-- LICENSE -->
## License

Distributed under the MIT License. See [`LICENSE`](LICENSE) for more information.

<p align="right">(<a href="#readme-top">back to top</a>)</p>

<!-- CONTACT -->
## Contact

Garrett Allen - [@gerrrrt](https://x.com/gerrrrt) - [LinkedIn](https://linkedin.com/in/garrettallen2)

Project Link: [dotgibson](https://github.com/dotgibson/)

<p align="right">(<a href="#readme-top">back to top</a>)</p>

<!-- Markdown Links & Images -->
[product-screenshot]: assets/demo.gif
[repo-docs]: https://dotgibson.g3rt.com/docs/repos/dotfiles-Debian
[porting]: https://dotgibson.g3rt.com/docs/reference/porting-matrix
[dotgibson-shield]: https://img.shields.io/github/v/release/dotgibson/dotfiles-core?style=plastic&label=dotgibson&labelColor=181717&logo=data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAACAAAAAgCAIAAAD8GO2jAAAF1klEQVR4nLSWbUxT7RnHr9PT09MXSltaoC9QXkqR16Iwhb0Iw8VYYE7jPri5aBaZzpmFZbpolpn4QeMyM%2BM%2B7MVt0Q9LNJIlxCzqxGWS6aKAig51vBQKIi3QltpCS0%2Fbc879pD1N3%2Bnz4fG5Pl2977v%2F331d131f5%2BZrddWQZAgAgy9uCRlefICzT6GeIsP%2FXF15kahmu9JglGmLRQoRQdIQWgu77BuWGe%2Fo%2BOqym8odApaWomTT1%2Bl2HqirahaTuJ9kQMggkgYhDRGfRiQDZBi9fuf52%2BD7l1b3ZhRcmq%2FMnBHmibuO7fvWoTalVoDjQRwL8RGgEOtzB0MbtBDnkRjGR0AgTK%2BQfNukr1LKXlhXKZpJSxTKGoFSq9vf16tQ8%2FiEh094Vu0L449mLGMup20DRWuFYVCiFm%2BvU36nTbOlMB%2BnCDxIOBzhvv6nFpc3TS0dUKDRHzh1Jk9O8wlPYN326Oa%2FJobnN8shAOxqKjrdXa8WSnGKWPewR%2FuHLG5P8oKUFJHi%2FH19F6UKEQ%2BnbJap27%2B%2BtWR15VAHgLkV%2F%2F0xW6OuQCfNE4PgmyX6f0xZKYbJDuj43lmtoYqHU%2FaZdwNXr4eoUG51zqgw%2B%2FCtrbm0UCeRynBhqVj2YC4RNC%2FuqStbKkydAODzeO7%2B6QYTpnOIYgB729R729RY9DAGafb0wDOHLwAA5vKK1mJNFoCpsxeLLn%2Fy91uU359719%2FfVXL%2BSM35IzU9rcXciCcQujz0imOfbGhOB0jkGo2hFQBW7Quzr0Zzq6vyBT%2FuKY%2BHErfBmQWLK1Lhr6l1OkleCqC0poPb%2FuTwv3OrA8DPDhgkokgLmLX77o86kqcGJmaj5xjr1JWlAAr1Js75MDEGAAI%2B1mvWX%2F1JY29XmYDPS5ZoNsrM24si1xSh3%2FRbGBYlz%2F73g41ztqliqYv1onyVHgDocMjjXASAKycavlqnZBHa2ajcasjv%2B8MbAPhRV9nI5MezB41crIPPHWOW9Gtl9XhDDCMCokIqSwGQ4shvyucFhEQCnqlSdm9k%2BdKt6XM%2FqO7aof7t8YbIIW5SHdpVIhUTAOAP0L8bmM3MHgJwByidQCgnhSmAqOEYnQ8AgRBr%2FuUzKsgggIs3pyVCfkeTCgAmFtaNOgm39C%2F3511r2W8JYvIAJbIaAwQ3vKAEoVgRaTQIBYKxqxgMs6euvdUXiQDgeHd5rV7K1fb2kC2rOgaYghQBMJ5grI3HUGuuhQiNIOWq8sy%2FLTgCKplgT0ZtCyprWw7%2FvKCyNr6yQqYg8cim59a9KQDnwv84R1%2F99UwAzsMya4vxeOYLN7YePGG%2BcAPjxXS%2BoavknFfOlRTAh8nHKNqLa1v2ZwK6dxQZtHk5ahu3%2FcYmLsoh%2B%2FsUgN%2BztDQzEvkYFBurGnan%2FS1%2B1P98L1FbxLIPzh193X%2FtwbmjiGUBYHd5nVFRCABPlxdtfh%2B3LHGKxof%2Bqo90C6yj58yi9Tm1kWjr94ZXsGhTuDuynAx2z0245yY4X06Kf9HWFd0N%2BuPbsUR64%2B3a57Erig2qIoOIlJSUNE69GWTZRFufXvRNL%2Fo2ywyJE1fMP6xWqHBEP5yfvP7%2FbAAAsFufG01mkVCqkGvLyrbNTD2mw9kfDckmE0oudx9rUZfhiF5Zd%2F%2F00QDF0NkBTJhanB3e0riHJIRKhXarqWfdu%2Bx0WnOot1ftuNR90lhQzEO0L7B2YvCm3b%2BWNI%2ByffSLq757%2BPcquYaIvBtgdcXycuzO9MzTFdccd9IwDNMVlDaXbzPXtxsVhQRDEQzl8i6d%2Buf12Y%2BONDVMo6vOfHWJxHLz3l811u8WAEZABCNAAHSI8n8k2HABKRJjLJ8JECxFMAE%2BHXhiGb7yn35vcCNDKVsEcSuv%2BEpn%2B7Etla0CwAQIOBLBhrkt85kAnwm8mX95e%2FTOa9vUZiIxQI43r0Kura9uN5SYNMoyuVDGZ2nK73C65iy28Rezo44152bSKYAvz3ifVA1lDn0WAAD%2F%2F%2FWvXexgMwqgAAAAAElFTkSuQmCC
[dotgibson-url]: https://github.com/dotgibson/dotfiles-core/releases/latest
[ci-shield]: https://img.shields.io/github/check-runs/dotgibson/dotfiles-Debian/main?style=plastic&logo=githubactions&logoColor=white&label=CI
[ci-url]: https://github.com/dotgibson/dotfiles-Debian/actions/workflows/lint.yml
[lastcommit-shield]: https://img.shields.io/github/last-commit/dotgibson/dotfiles-Debian?branch=main&style=plastic&logo=git&logoColor=white
[contributors-shield]: https://img.shields.io/github/contributors/dotgibson/dotfiles-Debian.svg?style=plastic&logo=github
[contributors-url]: https://github.com/dotgibson/dotfiles-Debian/graphs/contributors
[forks-shield]: https://img.shields.io/github/forks/dotgibson/dotfiles-Debian.svg?style=plastic&logo=github
[forks-url]: https://github.com/dotgibson/dotfiles-Debian/network/members
[stars-shield]: https://img.shields.io/github/stars/dotgibson/dotfiles-Debian.svg?style=plastic&logo=github
[stars-url]: https://github.com/dotgibson/dotfiles-Debian/stargazers
[issues-shield]: https://img.shields.io/github/issues/dotgibson/dotfiles-Debian?style=plastic&logo=github
[issues-url]: https://github.com/dotgibson/dotfiles-Debian/issues
[license-shield]: https://img.shields.io/github/license/dotgibson/dotfiles-Debian.svg?style=plastic
[license-url]: https://github.com/dotgibson/dotfiles-Debian/blob/main/LICENSE
[docs]: https://dotgibson.g3rt.com/docs
[ubuntu-shield]: https://img.shields.io/badge/Ubuntu_24.04_LTS-E95420?style=plastic&logo=ubuntu&logoColor=white
[ubuntu-url]: https://ubuntu.com
[debian-shield]: https://img.shields.io/badge/Debian-A81D33?style=plastic&logo=debian&logoColor=white
[debian-url]: https://www.debian.org
[apt-shield]: https://img.shields.io/badge/APT-BB9AF7?style=plastic&logo=gnometerminal&logoColor=24283B&labelColor=BB9AF7&color=3D59A1
[apt-url]: https://wiki.debian.org/Apt
