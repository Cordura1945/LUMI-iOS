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
