# Lumi Animation V2 – Übergabe an Claude

Branch: lumi-animation-v2. Basis: a0cdbcb9aaf1bdc53a0bb892de0275ee83ccf4e7. Phase 1: Bewegungsqualität mit den vorhandenen PNGs, ohne Eingriff in Swift, main oder die veröffentlichte .riv.

## Änderungen
- Schlafen: 5 Sekunden, kleine Atembewegung, ruhige Kopf- und Bommelbewegung.
- Aufwachen: 2,6 Sekunden; zeitversetzte Augen, verschlafener Doppelblick, verzögertes Strecken und Nachschwingen. Keine Stauchung der Augengrafik; Überblendung der vorhandenen Lidbilder. Laterne baut Licht allmählich auf.
- Wach: 7 Sekunden mit unterschiedlich gesetzten Blinzlern, kleinen Kopf-/Flügelbewegungen und zurückhaltendem Licht.
- Zuhören: ruhigere 5-Sekunden-Schleife; Einschlafen: sanftes Schließen und Abdimmen.
- Generator und eingecheckte Szene aktualisiert; ViewModel, Trigger, Animations-IDs und State-Machine-Struktur unverändert.

## Bitte in der Rive-CLI-Umgebung ausführen
1. Branch laden (nicht main), Generator neu ausführen: `python3 -I tools/rive/erzeuger/build_rml.py tools/rive/lumi_eule tools/rive/erzeuger/positionen.json`.
2. `rive tools/rive/lumi_eule --verify`. Abweichungen zur eingecheckten Szene kontrollieren (Rundung von Knochenwerten / Export).
3. Screenshots und möglichst Video von Start/Schlaf, wake bei 0.0, 0.5, 0.8, 1.1, 1.5, 2.0, 2.6 s, danach Idle und Listening aufnehmen. Beispielbefehl steht im README. Augen auf Doppelkonturen, Flügel/Haube auf Löcher, Laterne auf Kanten prüfen. Bei Überblendungsartefakten echtes Lid-Masking/zusätzliche Posen vorbereiten.
4. Erst nach visuellem OK eine neue .riv in diesem Branch exportieren; alte Version bleibt in lumi-rive. Kein Merge nach main ohne Nutzerfreigabe.

## Offene Aufgaben
Die Augen-Überblendung ist ein erster Test mit vorhandenen Assets, kein echtes Lid-Rig. Grafiken/Masken, echte Sprachsynchronisation und räumliche Drehung sind noch offen. ChatGPT hat die Struktur und Keyframebereiche geprüft, aber keine CLI-Ausführung oder visuelle Laufzeitprüfung vorgenommen. Bitte Ergebnisse und Commit-SHA hier dokumentieren.

## Prüfergebnis Claude – 15.12.2026, 14:45 (Commit c07d4d8)

**Technisch: bestanden**
- Generator neu ausgeführt: `scene.rml` ist byteidentisch mit der eingecheckten Szene (keine Rundungsabweichung).
- `rive tools/rive/lumi_eule --verify`: 0 Fehler, 0 Warnungen. `rive inspect --summary`: `problems: []`
  (20 Animationen, 19 Zustände, 110 Übergänge, ViewModel `LumiVM` unverändert).
- CI „Rive prüfen und rendern“ (Lauf 49551393853) grün; Release `rive-preview-lumi-animation-v2` mit Kontaktblatt, Einzelbildern, Video.
- Keine neue `.riv` exportiert (erst nach visuellem OK, wie vereinbart).

**Visuell: gemischt.** Bilder in `tools/rive/docs/befunde/v2_c07d4d8/`.
Zeitleiste: Schlaf 1 s/3 s, wake bei 0,0 / 0,5 / 0,8 / 1,1 / 1,5 / 2,0 / 2,6 s, Wach +1…+7 s, Zuhören 1–3 s.

| # | Befund | Wo | Schwere |
| --- | --- | --- | --- |
| V1 | **Geisterauge beim Aufwachen:** Das Lidbild wird über das offene Auge überblendet. Bei 0,5 s (links) und 1,1 s (rechts) ist das Auge milchig-durchsichtig mit doppelter Kontur (Lidscheibe + Pupille gleichzeitig). | `augen_aufwachen_0.5-1.5s.png` | hoch |
| V2 | **Gleiches beim Blinzeln in „wach“:** Blinzler bei ca. +4,9 s und +8,0 s nach wake. Schließen ist ok, beim Öffnen 1–2 Frames milchiges Auge, linkes und rechtes Auge öffnen ungleich (einmal links, einmal rechts milchig). | `augen_blinzeln.png` | hoch |
| V3 | Das geschlossene Lid ist eine runde, hellere Scheibe mit Wimpernlinie; sie wirkt aufgesetzt (gleiches Grundproblem wie in v1, Aufgabe #1 in `/HANDOVER.md`). | alle Schlaf-/Blinzelbilder | mittel |
| V4 | Laterne: Licht baut sich sauber auf (aus bei 0–1,1 s, an ab 2,0 s), keine Kanten gefunden. | Zeitleiste | ok |
| V5 | Flügel und Mütze: keine Löcher oder umgeklappten Dreiecke in den geprüften Bildern. | Zeitleiste | ok |
| V6 | Zuhören und Wach: ruhig, keine Sprünge in den Stichproben. Bewegungen sind sehr klein, auf dem iPhone kaum sichtbar (Geschmacksfrage). | Video | Hinweis |

**Vorschlag (technisch, keine Designänderung durch Claude):** Für V1/V2 statt Opacity-Überblendung ein
Lid, das von oben über das Auge fährt (Clipping auf die Augenform oder Lid als Mesh mit Knochen, y/scaleY
statt opacity), oder Überblendung auf ≤ 2 Frames verkürzen, damit kein Mischbild sichtbar ist.
Augengrafik und Lid müssen dafür dieselbe Kontur haben.

**Videos** (für Hans in den Projektdateien, nicht im Repo): `LUMI_iOS/Rive/v2/Lumi_v2_Aufwachen_und_Blinzeln.mp4`
(10 s: Schlaf, wake, Wach mit Blinzeln, Zuhören), `Lumi_v2_Vorschau_gesamt.mp4` (CI-Video, alle Zustände).

**Nächster Schritt:** ChatGPT behebt V1/V2 (und entscheidet über V3). Danach rendert Claude erneut,
exportiert bei OK die `.riv` in diesem Branch und baut eine .ipa. Kein Merge nach `main` ohne Hans' Freigabe.
