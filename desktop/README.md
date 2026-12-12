# desktop/ — the opt-in Linux desktop layer (Kali)

The Linux twin of the Mac's AeroSpace + JankyBorders + sketchybar + Ghostty and the
Windows host's GlazeWM + Zebar + Windows Terminal: tiled windows with a coloured
border ring, the three-island bar up top, a translucent Tokyo Night terminal.

Built for **Kali on a Proxmox VM**, opened one of two ways, and the layer adapts to
whichever it is at session start (`i3/gl-mode` reads the OpenGL renderer):

| Opened through | GL | Compositor | Terminal |
| --- | --- | --- | --- |
| **SPICE console, VirGL display** — the full look | real (virgl) | picom `glx`: blur + translucency | Ghostty if installed, else Alacritty |
| **RDP (xrdp)** — the fallback | none (llvmpipe) | picom `xrender`: translucency, no blur | Alacritty |

Off by default:

```bash
./bootstrap.sh --desktop          # install (install/desktop-packages.txt) + link
./bootstrap.sh --links-only --desktop   # relink only
```

Then open the desktop. Over RDP, xrdp hands the session to `~/.xsession`, which starts
i3. On the SPICE console, pick the **i3** session at the login screen (lightdm
remembers it).

## The full look: VirGL + SPICE (one-time, on the Proxmox host)

The Mac look (blurred translucent terminal) needs OpenGL in the guest. Proxmox's VirGL
display hands the host GPU's OpenGL to the VM. Measured here on host `gandalf`
(PVE 9.3, Intel UHD 630, render node present) for VM 130 `ragnarok`:

```bash
# on the Proxmox host
apt install libgl1 libegl1            # VirGL's host-side libraries
qm set 130 --vga virtio-gl,memory=256 # VirGL display, 256 MiB
qm shutdown 130 && qm start 130       # a full stop/start, not a reboot inside the guest
```

Then open the VM's **Console → SPICE** in the Proxmox UI. It downloads a `.vv` file that
opens in `remote-viewer` (virt-viewer). In the guest, choose the i3 session and check
the result:

```bash
glxinfo -B | grep renderer   # should say virgl, NOT llvmpipe
~/.config/i3/gl-mode         # gl
```

`DOTFILES_DESKTOP_GL=1` or `=0` in `~/.profile` forces either mode if detection guesses
wrong. RDP keeps working afterwards. xrdp never gets GL, so it stays in the soft mode.

| Piece | File | Mac / Windows twin |
| --- | --- | --- |
| tiling WM + border ring | `i3/` → `~/.config/i3` | AeroSpace + JankyBorders / GlazeWM |
| bar (3 islands) | `polybar/` → `~/.config/polybar` | sketchybar / Zebar |
| compositor | `picom/` → `~/.config/picom` | (built into macOS / DWM) |
| terminal | `alacritty/`, `ghostty/` → `~/.config/…`; `i3/term` picks | Ghostty / Windows Terminal |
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

- **X11, not Wayland.** xrdp serves an X session, so the layer has to work on X; i3
  draws the border ring itself and picom adds rounded corners and blur.
- **Two picom configs.** `picom-gl.conf` (glx, dual-kawase blur) for a VirGL session;
  `picom.conf` (xrender, no blur) when there is no GL, since CPU blur makes every frame
  expensive. `picom/start.sh` picks one.
- **Ghostty when it is there, Alacritty otherwise.** Ghostty is not in Kali's archive,
  so bootstrap does not install it. `i3/term` opens Ghostty in a GL session if it is on
  PATH, and Alacritty otherwise. Both carry the Mac look: TokyoNight Storm, 0.75 opacity,
  CaskaydiaCove, bar cursor, padding. Not ported: the `space.glsl` shader.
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
