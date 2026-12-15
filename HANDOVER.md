# HANDOVER.md: Übergabeprotokoll zwischen den Agenten

Neueste Einträge **oben**. Jeder Agent schreibt am Ende seiner Sitzung einen Eintrag:
Datum/Uhrzeit (Europe/Berlin), Agent, Branch + Commit, Änderungen, Testergebnisse, offene Aufgaben.
Einträge anderer nie löschen oder umschreiben; Erledigtes in der Aufgabenliste abhaken und mit Kürzel versehen.

## Offene Aufgaben

| # | Aufgabe | Zuständig | Status |
| --- | --- | --- | --- |
| 1 | Grafikqualität: Teile sind aus einem gemalten Bild geschnitten. Hans' Befund am iPhone (0.7.0): „Lumi ist schlecht gemacht“. Konkret: Lach-Augen wirken wie aufgeklebte Scheiben, Mützenkante ausgefranst, eingesetzte Augen wirken fremd. Lösung offen: Teile neu in Ebenen malen oder einzelne Teile ersetzen. | ChatGPT | offen |
| 2 | Augen: Blinzeln, Blickrichtung, Lach-/Halblider überarbeiten (Ebene „Stimmung“ + `wach`). | ChatGPT | offen |
| 3 | Drehen wirkt künstlich (nur `scaleX` der Wurzel, flacher Moment). Bessere Drehung, z. B. mit Rückenansicht oder Hüpfdrehung. | ChatGPT | offen |
| 4 | Schnabel folgt einer künstlichen Silbenkurve (`SpeechEnvelope` in `LumiRivePuppet.swift`), nicht dem echten Ton. Prüfen, ob das ElevenLabs-SDK den Ausgabepegel liefert, sonst Pegel aus der Audioausgabe messen und als `speechLevel` (0–100) setzen. | Claude | offen |
| 5 | Schnabel-/Mundform für echte Lautstärke abstimmen (Blend-State „Mund“, evtl. mehr Mundformen). Abhängig von #4. | ChatGPT | offen |
| 6 | Entscheidung: `build_rml.py` als Quelle behalten oder `scene.rml` ab v2 direkt pflegen (Rive empfiehlt Letzteres). | ChatGPT | offen |
| 7 | Nach jeder Animationsänderung: Export `.riv`, iOS-Build, Screenshots, .ipa für Hans. | Claude | laufend |

## Einträge

### 15.12.2026, 14:30 – Claude – Branch `lumi-animation-v2`

**Ausgangslage:** Branch war von ChatGPT/Hans angelegt und identisch mit `lumi-rive` (Commit `fbd64d9`, Version 0.7.0-8).
Nur ergänzt, nichts gelöscht oder umgeschrieben.

**Änderungen**
- `AGENTS.md` (gemeinsam), `CLAUDE.md`, `HANDOVER.md` neu.
- `tools/rive/` vervollständigt: `originale/` (Hans' Ausgangsbilder, Maske, Referenz), `zerlegung/`
  (Skripte Bild → Teile, inkl. `zusatzteile.py`), `vorschau/` (Zustände, Kontaktblatt, Video), `pruefen.sh`,
  `erzeuger/meshviz.py`, `docs/` (RIVE_CLI, RIG_UND_ANIMATION, RENDERN_UND_TESTEN, ZERLEGUNG, Vergleichsbilder).
- Workflow `.github/workflows/rive-check.yml`: prüft und rendert bei jedem Push in `tools/rive/` auf `lumi-*`
  und legt das Ergebnis als Release `rive-preview-<branch>` ab. So sieht auch ChatGPT Ergebnisse ohne eigene CLI.
- App-Stand (aus `lumi-rive` übernommen): Rive-Figur in der Bühne, Video-Ton im Intro stumm, wenn die Figur aktiv ist.

**Testergebnisse**
- `tools/rive/pruefen.sh`: `--verify` 0 Fehler, 0 Warnungen; `scene.rml` unverändert durch den Erzeuger (deterministisch);
  23 Zustandsbilder + Kontaktblatt gerendert (`docs/bilder/` enthält Vergleichsbilder).
- `vorschau/video.sh`: 25,5 s Video, ca. 4 Minuten Renderzeit im Container.
- Zerlegung nachgestellt: `seg.py` → `parts.py` → `export.py` ergibt exakt die eingecheckte `positionen.json`.
- iOS Build auf `lumi-rive` (Lauf 49538643553): grün, 106 Tests, Simulator-Screenshots zeigen die Rive-Eule.
- .ipa 0.7.0-8 (Release `ipa-0.7.0-8-run6`) von Hans auf dem iPhone getestet: läuft, Aussehen ungenügend (Aufgabe #1).

**Offen:** Aufgaben #4 und #7 (Claude). Wartet auf erste Kunst-/Animationsänderungen von ChatGPT.
