#!/usr/bin/env bash
# desktop/polybar/scripts/power-menu.sh — the power dropdown under the bar.
#   toggle                        open [bar/power-menu], or close it if it is open
#   lock|logout|reboot|poweroff   close the dropdown, then do it
# The dropdown is its own polybar bar, so its pid is all the state there is.
pidf="${XDG_RUNTIME_DIR:-/tmp}/polybar-power-menu.$(id -u).pid"

is_open() { [ -f "$pidf" ] && kill -0 "$(cat "$pidf")" 2>/dev/null; }
close() {
  is_open && kill "$(cat "$pidf")" 2>/dev/null
  rm -f "$pidf"
}

case "${1:-toggle}" in
  toggle)
    if is_open; then
      close
    else
      polybar power-menu >/dev/null 2>&1 &
      echo $! >"$pidf"
      disown
    fi
    ;;
  close) close ;;
  lock) close; loginctl lock-session ;;
  logout) close; i3-msg -q exit ;;
  reboot) close; systemctl reboot ;;
  poweroff) close; systemctl poweroff ;;
  *) echo "usage: ${0##*/} [toggle|close|lock|logout|reboot|poweroff]" >&2; exit 2 ;;
esac
