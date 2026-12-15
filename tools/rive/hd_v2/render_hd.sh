#!/usr/bin/env bash
set -euo pipefail
HIER="$(cd "$(dirname "$0")/.." && pwd)"
PROJ="$HIER/lumi_eule_hd"
OUT="$PROJ/vorschau"
mkdir -p "$OUT"
{
  echo "advance 60"; echo "screenshot $OUT/00_schlafen.png"
  echo "data wake=1"; echo "advance 28"; echo "screenshot $OUT/01_aufwachen.png"
  echo "advance 180"; echo "screenshot $OUT/02_wach.png"
  echo "data isSpeaking=true"; echo "data speechLevel=100"; echo "advance 20"
  echo "screenshot $OUT/03_schnabel_auf.png"
  echo "data speechLevel=50"; echo "advance 20"; echo "screenshot $OUT/04_schnabel_mitte.png"
  echo "data isSpeaking=false"; echo "advance 20"
  echo "data spin=1"
  for i in 1 2 3 4 5 6 7 8; do
    echo "advance 9"; echo "screenshot $OUT/1$i-drehen.png"
  done
  echo "advance 40"; echo "data fly=1"; echo "advance 17"
  echo "screenshot $OUT/20_fliegen.png"
  echo "quit"
} | rive "$PROJ" --commands
python3 -I "$HIER/vorschau/kontaktblatt.py" "$OUT" "$OUT/_kontaktblatt.jpg"
