# Rendern und visuell testen

Alles läuft **ohne Bildschirm** (headless) und **ohne Rive-Login**.

## Schnell: ein Befehl

```bash
tools/rive/pruefen.sh
```

1. erzeugt `scene.rml` neu aus `erzeuger/build_rml.py` (deterministisch: gleiche Eingabe → gleiche Datei),
2. `rive --verify` und `rive inspect --summary` (Fehler → Abbruch),
3. rendert alle Zustände und Gesichter nach `tools/rive/lumi_eule/build/zustaende/`
   plus `_kontaktblatt.jpg` (alles auf einen Blick).

`tools/rive/pruefen.sh --nur-check` lässt Schritt 3 weg.

## Einzelbild

```bash
rive tools/rive/lumi_eule --screenshot=/tmp/lachen.png \
  --advance=500ms --data=wake=1 --advance=2s --data=mood=lachen --advance=1s
```

## Bildfolgen und Video

`--commands` liest Befehle zeilenweise von stdin, ein Build für beliebig viele Bilder:

```text
advance 60                  # 60 Frames (1 s) weiter
data mood=froh              # View-Model-Eigenschaft setzen
data fly=1                  # Trigger auslösen
screenshot /tmp/f0001.png   # Bild schreiben
quit
```

- `tools/rive/vorschau/zustaende.sh [ordner]`: Standbilder aller Zustände (siehe oben).
- `tools/rive/vorschau/video.sh [ziel.mp4]`: Vorführ-Geschichte aus `vorschau/geschichte.py`
  (aufwachen, zuhören, sprechen mit Schnabel, lachen, fliegen, drehen, alle Gesichter,
  einschlafen) als MP4 mit ffmpeg. Beispielergebnis: `docs/bilder/Lumi_Vorschau.mp4`.

## Woran man Fehler erkennt

- Kontaktblatt ansehen: Jedes Gesicht muss sich vom anderen unterscheiden, nichts darf
  abgeschnitten sein (Mütze oben, Füße unten, Flügel beim Fliegen).
- Meshes: Risse oder umgeklappte Dreiecke zeigen sich in `meshviz.py` und als Zacken an der Kante.
- Übergänge: in `video.sh` auf Sprünge achten (fehlender Übergang = harter Schnitt).
- In der App: CI-Workflow „iOS Build“ auf dem Branch starten. Er legt Simulator-Screenshots
  als Release `ci-screens-<branch>` ab (`screenshots.zip`).

## Vergleichsbilder im Repo

`docs/bilder/`: `Vorschau_wach.jpg`, `Vorschau_schlaf.jpg`, `Uebersicht_Teile.jpg`,
`CI_Screens_Rive_Eule.jpg` (App im Simulator, Version 0.7.0), `Lumi_Vorschau.mp4`.
