#!/bin/bash
# Run the game in the simulator under Xvfb and save a screenshot.
# usage: tools/shot.sh out.png seconds [extra user args...]
#   e.g. tools/shot.sh /tmp/a.png 6 --goto=game:sehir_kosusu --sim-actions=left,jump,right
cd "$(dirname "$0")/../game"
export DISPLAY=${DISPLAY:-:99}
pgrep -f "Xvfb $DISPLAY" >/dev/null || (Xvfb $DISPLAY -screen 0 1920x1080x24 >/dev/null 2>&1 &) ; sleep 1
out=$1; t=$2; shift 2
timeout $(( ${t%.*} + 60 )) godot --path . -- --sim --shot="$out" --shot-time="$t" "$@" 2>&1 | grep -E "SCRIPT ERROR|ERROR|screenshot" | grep -v "ALSA\|status < 0\|audio_driver" | head -30
