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

### Reaching the SPICE console from another machine

The `.vv` file points `remote-viewer` at the Proxmox **SPICE proxy**, `gandalf:3128`,
by the node's name. Two things have to be true on the client side:

- **The client resolves the node name.** Add `gandalf` to the client's hosts file
  (`C:\Windows\System32\drivers\etc\hosts` on Windows, `/etc/hosts` elsewhere) or to
  your DNS. Without it, the viewer fails to connect even though the web UI works by IP.
- **The firewall passes TCP 3128.** With the Proxmox firewall on, allow it from the
  client VLAN only, in `/etc/pve/nodes/gandalf/host.fw` (or Node → Firewall in the UI):

  ```ini
  [RULES]
  IN ACCEPT -source 192.168.20.0/24 -p tcp -dport 3128 -log nolog # SPICE proxy
  ```

  Replace `192.168.20.0/24` with your client subnet. Keep it off the open internet; from
  away, reach it over Tailscale instead.

### Full screen without the mess

In `remote-viewer`, **View → Full screen** (or `F11`), and leave **View → Zoom** at
100%. The guest then resizes to fill the window rather than being stretched. That
depends on the SPICE agent, which has two halves: `spice-vdagentd` (a system service
that `--desktop` enables) and the per-session `spice-vdagent`, which `i3/spice-agent`
starts. i3 does not read `/etc/xdg/autostart`, which is why this layer starts it.
`i3/screen-watch` notices the resize and reruns `i3/display-setup`, so the bar and gaps
are redrawn at the new size.

If the guest does not resize, check both halves are running and the VM has the channel:

```bash
ls /dev/virtio-ports/              # should list com.redhat.spice.0
systemctl status spice-vdagentd    # active
pgrep -a spice-vdagent             # the session agent
```

**Back at 1280x800 after a reboot?** That is the VM's boot size. The agent resizes it
only once your session is up, and only when the VM has the SPICE agent channel.
`i3/display-mode` covers the gap: it switches the virtual output to its *preferred*
mode, which Proxmox sets to the client monitor's size (2560x1440 on a 1440p screen),
whenever no agent is running. `--desktop` installs a copy as lightdm's
`display-setup-script`, so the login screen is right too. To pin a size instead:

```bash
echo 1920x1080 > ~/.config/dotfiles/desktop-resolution   # or DOTFILES_DESKTOP_RES; "auto" = preferred
```

**Windows at 125% or 150% scaling.** Full screen on a scaled Windows display shows the
guest at 96 DPI, so everything looks small. Set the guest's DPI to match, then press
`alt-shift-r` (open terminals pick it up the next time they start):

```bash
mkdir -p ~/.config/dotfiles
echo 144 > ~/.config/dotfiles/desktop-dpi   # 120 = 125%, 144 = 150%, 192 = 200%
```

`DOTFILES_DESKTOP_DPI` in the environment overrides the file. `i3/display-setup` scales
the bar, gaps and borders and sets `Xft.dpi`, which Alacritty and rofi read.

**Wallpaper.** Kali's default, set with `feh`. To use your own picture:

```bash
echo ~/Pictures/wall.jpg > ~/.config/dotfiles/desktop-wallpaper
```

**Keyboard dead at the login screen?** A minimal Kali build has no X input drivers.
`--desktop` installs `xserver-xorg-input-all`; on a box that predates that, install it
by hand and restart the display manager.

| Piece | File | Mac / Windows twin |
| --- | --- | --- |
| tiling WM + border ring | `i3/` → `~/.config/i3` | AeroSpace + JankyBorders / GlazeWM |
| bar (3 islands) | `polybar/` → `~/.config/polybar` | sketchybar / Zebar |
| compositor | `picom/` → `~/.config/picom` | (built into macOS / DWM) |
| terminal | `alacritty/`, `ghostty/` → `~/.config/…`; `i3/term` picks | Ghostty / Windows Terminal |
| session | `xsession` → `~/.xsession` | — |
| Kali panel on hover | `i3/kali-panel` | the macOS menu bar |
| screen fit (resolution, DPI, resize, SPICE agent) | `i3/display-mode`, `i3/display-setup`, `i3/screen-watch`, `i3/spice-agent` | (automatic on macOS / Windows) |

## Kali's panel on hover

Move the pointer to the very top edge and Kali's own panel slides in over the bar,
with the Kali menu, launchers, workspaces, tray and clock, the way the macOS menu bar
appears over sketchybar. It hides again when the pointer leaves, unless one of its menus
is open. `i3/kali-panel` does this, because i3 docks the panel and its own autohide does
not work there. The bar's Kali logo reloads the bar, as the Apple logo does.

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
- **gap:** polybar bars do not shrink to their content, so the center island's width
  is a fixed knob (`[knobs]` at the top of `config.ini`). The two side islands do fit
  their content: their bars are transparent, their modules paint the island, and the
  rounded rim ends are glyphs from `polybar/fonts/dotgibson-caps.otf`. The contract
  itself does not list this host yet; adding polybar to `PARITY.shared.md` is a
  dotfiles-core change.
