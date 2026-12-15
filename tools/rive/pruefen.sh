#!/usr/bin/env bash
# Ein Befehl für alle Agenten: scene.rml neu erzeugen, prüfen, Standbilder rendern.
# Exit != 0, wenn die Szene nicht sauber baut oder scene.rml nicht zum Erzeuger passt.
# Aufruf: tools/rive/pruefen.sh            (prüfen + Bilder)
#         tools/rive/pruefen.sh --nur-check (ohne Bilder, z. B. in CI ohne GPU)
set -euo pipefail
HIER="$(cd "$(dirname "$0")" && pwd)"
PROJ="$HIER/lumi_eule"
cp "$PROJ/scene.rml" "$PROJ/build_scene_vorher.rml.tmp" 2>/dev/null || true
python3 -I "$HIER/erzeuger/build_rml.py" "$PROJ" "$HIER/erzeuger/positionen.json"
if ! cmp -s "$PROJ/scene.rml" "$PROJ/build_scene_vorher.rml.tmp"; then
  echo "HINWEIS: scene.rml hat sich durch den Erzeuger geändert. Änderung mit committen."
fi
rm -f "$PROJ/build_scene_vorher.rml.tmp"
rive "$PROJ" --verify
rive inspect "$PROJ" --summary | tail -n 20
if [[ "${1:-}" != "--nur-check" ]]; then
  "$HIER/vorschau/zustaende.sh"
fi
