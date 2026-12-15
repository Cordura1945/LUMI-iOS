#!/usr/bin/env bash
# Rendert die Vorführ-Geschichte (geschichte.py) als MP4 (30 fps), headless.
# Aufruf: tools/rive/vorschau/video.sh [ziel.mp4]
set -euo pipefail
HIER="$(cd "$(dirname "$0")/.." && pwd)"
PROJ="$HIER/lumi_eule"
ZIEL="${1:-$PROJ/build/lumi_vorschau.mp4}"
FRAMES="$(mktemp -d)"
python3 -I "$HIER/vorschau/geschichte.py" "$FRAMES" | rive "$PROJ" --commands | grep -v '^ok ' || true
ffmpeg -v error -y -framerate 30 -i "$FRAMES/f%05d.png" \
  -vf "scale=470:-2,format=yuv420p" -c:v libx264 -crf 22 "$ZIEL"
rm -rf "$FRAMES"
echo "Fertig: $ZIEL"
