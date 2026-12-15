# Lumi als Rive-Figur

`lumi_eule/` ist ein Rive-CLI-Projekt (RML). Daraus entsteht `LUMI/Resources/Rive/lumi_eule.riv`.
Zuständigkeiten, Branches und Regeln: [`/AGENTS.md`](../../AGENTS.md). Übergaben: [`/HANDOVER.md`](../../HANDOVER.md).

```bash
tools/rive/pruefen.sh                      # erzeugen, prüfen, alle Zustände rendern (build/zustaende/)
tools/rive/vorschau/video.sh /tmp/lumi.mp4 # Vorschauvideo
rive tools/rive/lumi_eule --publish --output-dir=LUMI/Resources/Rive   # Export, braucht `rive login`
```

| Ordner | Inhalt |
| --- | --- |
| `lumi_eule/` | `rive.yaml`, `scene.rml` (erzeugt), `bilder/` (Teile als PNG) |
| `erzeuger/` | `build_rml.py` (Meshes, Gewichte, Animationen, State Machine), `positionen.json`, `meshviz.py` |
| `originale/` | gemalte Ausgangsbilder, Maske, Referenz |
| `zerlegung/` | Bild → Teile ([docs/ZERLEGUNG.md](docs/ZERLEGUNG.md)) |
| `vorschau/` | Zustände, Kontaktblatt, Video ([docs/RENDERN_UND_TESTEN.md](docs/RENDERN_UND_TESTEN.md)) |
| `docs/` | [RIVE_CLI.md](docs/RIVE_CLI.md), [RIG_UND_ANIMATION.md](docs/RIG_UND_ANIMATION.md), Vergleichsbilder |

View Model `LumiVM` (die App setzt es über `LumiRivePuppet`):

| Eigenschaft | Typ | Bedeutung |
| --- | --- | --- |
| wake, sleep, cheer, fly, spin | Trigger | aufwachen, einschlafen, freuen, fliegen, drehen |
| isListening, isSpeaking | Boolean | zuhören, sprechen |
| speechLevel | Number 0–100 | Schnabelöffnung |
| mood | Enum | ruhig, froh, lachen, traurig, muede, wach, neugierig, ueberrascht, nachdenklich, schuechtern |
