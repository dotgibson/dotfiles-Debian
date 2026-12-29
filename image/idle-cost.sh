#!/usr/bin/env bash
# image/idle-cost.sh — what one idle Ghostty window costs on a screen without a graphics card.
#
# desktop.steps runs this inside the booted image with every other terminal closed, because a
# window that prints is not idle. One line per case: the CPU of the whole machine, then of
# each program over 2% of one CPU.
set -u
pkill -x ghostty
sleep 3
still="$(mktemp --suffix .glsl)"
sed 's/float t = iTime;/float t = 8.0;/' "$HOME/.config/ghostty/shaders/space.glsl" >"$still"

measure() { # NAME [ghostty option...]
  local name="$1" pid=""
  shift
  if [[ "$name" != none ]]; then
    ghostty --gtk-single-instance=false "$@" -e sleep 90 >/dev/null 2>&1 &
    pid=$!
  fi
  sleep 10
  printf '%-10s ' "$name"
  # the second sample: top's first one counts from boot
  command top -bn2 -d 10 | awk '
    /^top/ { n++ }
    n == 2 && /^%Cpu/ { for (i = 2; i <= NF; i++) if ($i ~ /^id/) printf "busy %d%% of all CPUs:", 100 - $(i - 1) }
    n == 2 && $1 ~ /^[0-9]+$/ && $9 > 2 { printf " %s %d%%", $12, $9 }
    END { print "" }'
  [[ -n "$pid" ]] && { kill "$pid"; wait "$pid"; } 2>/dev/null
  sleep 2
}

measure none
measure base
measure no-blink --cursor-style-blink=false
measure no-shader --custom-shader=
measure neither --custom-shader= --cursor-style-blink=false
measure still --custom-shader= --custom-shader="$still"
rm -f "$still"
