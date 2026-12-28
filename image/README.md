# image/ — the bootable dotgibson image

One file that starts as the finished desktop: Debian 13 with this repo's own
`bootstrap.sh --desktop` already run, plus an installer. It is a test image for our own
machines. Nothing publishes it, and there is no update channel behind it yet.

```bash
sudo ./image/build.sh        # → image/out/dotgibson-amd64.iso
```

Needs about 15 GB free, on Debian 13 or on any x86-64 Linux with Docker.

**Starting it:** give a virtual machine 4 GB of memory, a 32 GB disk and the file as its CD
drive. It opens the desktop as the user `gibson` (password `live`) and asks whether you want
to try it or install it. Installing asks for your own name and password.

## How it fits together

| File | What it does |
| --- | --- |
| `build.sh` | runs Debian's `live-build`, in a container when the host is not Debian 13 |
| `live/*.list.*` | packages a machine booted from a file needs on top of `install/` |
| `live/setup-chroot.sh` | runs `bootstrap.sh`, then moves the tools and fonts from one home to the whole system |
| `live/files/` | the login session and `dotgibson-firstrun`, which links the dotfiles into a new account |
| `test-boot.py`, `*.steps` | boots the image in QEMU, tries the desktop, installs it to an empty disk, restarts from that disk, and takes pictures of each step; CI runs it |

A new account gets its own git checkout in `~/code/dotgibson/dotfiles-Debian`, so `git pull`
works there as on any other box. The tools are in `/opt/dotgibson`, linked from
`/usr/local/bin`; Debian's updates do not touch them.

## Left out on purpose

- **Remote desktop.** A copied image that listens on the network would do so everywhere. On
  an installed machine, `./bootstrap.sh --desktop` in the checkout adds it.
- **The 1Password command-line tool**, which is not ours to pass on. Its package source is
  set up, so `sudo apt install 1password-cli` works.
- **Offensive tools and ARM.**
