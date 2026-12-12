#!/usr/bin/env bash
# desktop/picom/start.sh — (re)start picom once per i3 (re)load. exec_always calls this
# on every `alt-shift-r`, so kill the old instance first rather than stacking a second
# compositor on the display.
command -v picom >/dev/null 2>&1 || exit 0
pkill -x picom 2>/dev/null
while pgrep -x picom >/dev/null 2>&1; do sleep 0.1; done
exec picom --config "$HOME/.config/picom/picom.conf" >/dev/null 2>&1
