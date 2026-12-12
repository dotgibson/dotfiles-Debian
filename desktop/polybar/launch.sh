#!/usr/bin/env bash
# desktop/polybar/launch.sh — (re)launch the three bar islands. i3 runs this through
# exec_always, so every `alt-shift-r` replaces the bars instead of stacking new ones.
command -v polybar >/dev/null 2>&1 || exit 0
polybar-msg cmd quit >/dev/null 2>&1 || pkill -x polybar 2>/dev/null
while pgrep -x polybar >/dev/null 2>&1; do sleep 0.1; done
for bar in left center right; do
  polybar --reload "$bar" >/dev/null 2>&1 &
done
disown -a
