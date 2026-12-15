#!/usr/bin/env bash
# Rendert ein Standbild pro Zustand und pro Gesicht nach <ausgabe>/ und baut ein Kontaktblatt.
# Aufruf: tools/rive/vorschau/zustaende.sh [ausgabe-ordner]
set -euo pipefail
HIER="$(cd "$(dirname "$0")/.." && pwd)"
PROJ="$HIER/lumi_eule"
OUT="${1:-$PROJ/build/zustaende}"
mkdir -p "$OUT"
{
  echo "advance 60";  echo "screenshot $OUT/00_schlafen.png"
  echo "data wake=1"; echo "advance 150"; echo "screenshot $OUT/01_wach.png"
  echo "data isListening=true"; echo "advance 60"; echo "screenshot $OUT/02_zuhoeren.png"
  echo "data isListening=false"; echo "advance 40"
  echo "data isSpeaking=true"; echo "data speechLevel=100"; echo "advance 20"; echo "screenshot $OUT/03_sprechen_offen.png"
  echo "data isSpeaking=false"; echo "data speechLevel=0"; echo "advance 30"
  i=10
  for m in ruhig froh lachen traurig muede wach neugierig ueberrascht nachdenklich schuechtern; do
    echo "data mood=$m"; echo "advance 40"; echo "screenshot $OUT/${i}_gesicht_${m}.png"; i=$((i+1))
  done
  echo "data mood=ruhig"; echo "advance 30"
  echo "data fly=1"; echo "advance 50"; echo "screenshot $OUT/30_fliegen.png"; echo "advance 120"
  echo "data spin=1"; echo "advance 10"; echo "screenshot $OUT/31_drehen.png"; echo "advance 80"
  echo "data sleep=1"; echo "advance 160"; echo "screenshot $OUT/32_eingeschlafen.png"
  echo "quit"
} | rive "$PROJ" --commands | grep -v '^ok ' || true
python3 -I "$HIER/vorschau/kontaktblatt.py" "$OUT" "$OUT/_kontaktblatt.jpg"
echo "Fertig: $OUT/_kontaktblatt.jpg"
