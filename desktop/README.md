# desktop/ — the opt-in Linux desktop layer (Kali)

The Linux twin of the Mac's AeroSpace + JankyBorders + sketchybar + Ghostty and the
Windows host's GlazeWM + Zebar + Windows Terminal: tiled windows with a coloured
border ring, the three-island bar up top, a translucent Tokyo Night terminal.

Built for **Kali on a Proxmox VM, reached over RDP**. Off by default:

```bash
./bootstrap.sh --desktop          # install (install/desktop-packages.txt) + link
./bootstrap.sh --links-only --desktop   # relink only
```

Then RDP in. xrdp hands the session to `~/.xsession`, which starts i3.

| Piece | File | Mac / Windows twin |
| --- | --- | --- |
| tiling WM + border ring | `i3/config` → `~/.config/i3/config` | AeroSpace + JankyBorders / GlazeWM |
| bar (3 islands) | `polybar/` → `~/.config/polybar` | sketchybar / Zebar |
| compositor | `picom/` → `~/.config/picom` | (built into macOS / DWM) |
| terminal | `alacritty/` → `~/.config/alacritty` | Ghostty / Windows Terminal |
| session | `xsession` → `~/.xsession` | — |

## Keys (Alt, the same as AeroSpace)

`alt-hjkl` focus · `alt-shift-hjkl` move · `alt-u/p/o/i` resize · `alt-r` resize mode ·
`alt-v` split direction · `alt-f` fullscreen · `alt-shift-space` float · `alt-shift-q`
close · `alt-1..5` workspace · `alt-shift-1..5` move there · `alt-a/s` prev/next ·
`alt-d` back-and-forth · `alt-enter` terminal · `alt-space` drop-down terminal (Ghostty's
quick terminal) · `alt-/` launcher (rofi, Raycast's role) · `alt-shift-r` reload.

Over RDP the client has to pass Alt through. From the Mac, Option is Alt. From Windows,
`alt-tab` stays on the host unless the RDP window is full screen.

## Why these choices

- **X11, not Wayland.** xrdp serves an X session, and a VM without a GPU cannot run
  Hyprland usefully. i3 draws the border ring itself; picom adds the rounded corners.
- **picom on `xrender`, blur off.** No GL over xrdp. Translucency and corners still
  work; CPU blur makes every frame expensive. On a GPU-backed display, switch to
  `backend = "glx"` and turn blur on.
- **Alacritty, not Ghostty.** Every modern terminal here renders through software
  OpenGL; Alacritty is the lightest and is in Kali's apt (Ghostty is not). The Ghostty
  look is ported: TokyoNight Storm, 0.75 opacity, CaskaydiaCove, bar cursor, padding.
  Not ported: blur, the `space.glsl` shader.
- **The font** is the patched CaskaydiaCove Nerd Font, which bootstrap installs on
  Kali (`install_nerd_font`). Without it every glyph in the bar is a box.

## The bar against the parity contract

`polybar/config.ini` follows dotfiles-core's `desktop/PARITY.shared.md`: three islands
(blue / magenta / green rims), the same modules in the same order, the same colours and
load thresholds. Where this host differs, in the contract's own words:

- **deliberate:** Kali logo; battery only when one exists (a VM has none); the power
  menu is lock · logout · restart · shutdown (no sleep on a VM); no caffeinate.
- **gap:** polybar bars do not shrink to their content, so island widths are fixed
  knobs (`[knobs]` at the top of `config.ini`). The contract itself does not list this
  host yet; adding polybar to `PARITY.shared.md` is a dotfiles-core change.
