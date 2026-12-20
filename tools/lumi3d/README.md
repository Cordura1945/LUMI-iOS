# Lumi · 3D-Projekt V8

**Für die App mit der gleichen Mimik und Beleuchtung wie im Studio** eignet sich die eigenständige Datei `Lumi.html`. Sie enthält das 3D-Modell und die gesamte Bewegungslogik, arbeitet offline und hat einen transparenten Hintergrund. Nur diese Datei muss in die WebView. Die Anleitung und die JavaScript-Schnittstelle stehen in `Einbindung.md`.

**Für eine eigene 3D-Engine** verwende `Modelle/Lumi-Mobil.glb` oder die höher aufgelöste Fassung `Modelle/Lumi.glb`. Jede GLB enthält dieselben 26 auswählbaren Clips, inklusive der kompletten Dreh- und Flugfolge. Die Figurenhöhe liegt bei rund 45 cm. Wähle im Importer eine Animation zur Zeit aus. Bei der Flugfolge steuert der Knoten Owl auch den Ortswechsel. Ein zusätzlicher Ortswechsel der App würde sich dazu addieren.

**Für die Bearbeitung** öffne `Modelle/Lumi.blend`. Die Kamera und die Beleuchtung sind eingerichtet. Die Zeitleiste enthält alle Bewegungen bei 30 Bildern pro Sekunde. Die Marker und der Textblock „Lumi lesen“ geben Orientierung. Du kannst im Vorschauzeitraum die gewünschten Start- und Endbilder wählen. Die Figur verwendet eine Hierarchie beweglicher Einzelteile und Formschlüssel für Schnabel, Lider, Brauen und Flügel. Änderungen in Blender fließen nicht automatisch in die JavaScript-Quelle zurück.

**Zum Ausprobieren** öffne `Studio/Lumi-Studio.html` in einem Browser mit JavaScript und WebGL. Im Reiter „Gefühle“ lassen sich Stärke und Dauer der Reaktion steuern. Bei „Ich bin traurig“ reagiert Lumi mitfühlend. „Sei traurig“ zeigt ihre eigene Traurigkeit. Ein guter Bewegungstest ist „Hüpf zweimal nach links, dreh dich und hüpf zur Mitte“.

## Was wo gesteuert wird

Die GLB-Clips enthalten Transformationen und Formschlüssel. Die frei berechneten Übergänge, die deutsche Befehlserkennung, Sprachpegel, Laternenlicht, Wangenfarbe und das besondere Material der Federn laufen im WebGL-Modul. Beleuchtung und Farben können in Blender und in anderen 3D-Engines abweichen. Für eine native Engine müssen diese Effekte und die Anbindung an die App dort umgesetzt werden. Für Spracherkennung und Ton sorgt in beiden Varianten die aufrufende App.

## Quellen und Export

- `Quelle/owl.js` erzeugt das Modell mit Geometrie, Materialien und beweglichen Teilen. `Quelle/motion.js` enthält die Steuerung. `Quelle/lumi.js` richtet die transparente Ansicht und die Schnittstelle ein.
- `Studio/Quelle` enthält die getrennten Dateien des Studios. Änderungen an owl.js oder motion.js in beide Quellordner übernehmen, damit Studio und App gleich bleiben.
- `Export` enthält die Werkzeuge zum erneuten Erzeugen der Dateien. Three.js r160 und der GLTFExporter sind mit ihrer MIT-Lizenz enthalten.

In diesem Ordner mit Node.js ab Version 20 und Blender 4.3.2 ausführen. Die ersten beiden Befehle erstellen die HTML-Dateien neu und erzeugen die Modelle in einem eigenen Ordner. Der letzte Befehl baut daraus die Blender-Datei.

```sh
node Export/buendeln.cjs
node Export/animationen.cjs Lumi-Export
blender -b --factory-startup --python-exit-code 1 -P Export/blender.py -- Lumi-Export
```

Der Export erzeugt zusätzlich Zeitleiste.glb als Zwischenformat. In den mitgelieferten Modellen ist die lange Zeitleiste bereits in der Blender-Datei gespeichert.

## Prüfung

Beide GLBs wurden mit dem glTF-Validator und durch erneuten Import in Blender geprüft. Beide enthalten 77 Meshes und jeweils 26 Animationen. Die Blender-Datei wurde erneut geöffnet und an ausgewählten Zeitpunkten auf Gesichts- und Körperbewegungen geprüft. Die HTML-Steuerung wurde in einer simulierten Browserumgebung getestet. Vor dem Einsatz in der App sind Darstellung, Speicherverbrauch und Bildrate auf dem Zielgerät zu prüfen.

## Bewegungen in der Blender-Datei

- **Ruhe** · Bild 0 bis 126
- **Blinzeln** · Bild 127 bis 158
- **Zuhören** · Bild 159 bis 261
- **Sprechen** · Bild 262 bis 372
- **Nicken** · Bild 373 bis 434
- **Kopfschütteln** · Bild 435 bis 502
- **Winken** · Bild 503 bis 594
- **Kuscheln** · Bild 595 bis 686
- **Traurig** · Bild 687 bis 843
- **Trösten** · Bild 844 bis 1022
- **Fröhlich** · Bild 1023 bis 1133
- **Staunen** · Bild 1134 bis 1260
- **Wütend** · Bild 1261 bis 1387
- **Ängstlich** · Bild 1388 bis 1514
- **Liebevoll** · Bild 1515 bis 1656
- **Hüpfen** · Bild 1657 bis 1698
- **Hüpfen links** · Bild 1699 bis 1736
- **Hüpfen rechts** · Bild 1737 bis 1774
- **Drehung mit vier Hüpfern** · Bild 1775 bis 1866
- **Flattern** · Bild 1867 bis 1950
- **Abheben** · Bild 1951 bis 2015
- **Schweben** · Bild 2016 bis 2130
- **Landen** · Bild 2131 bis 2204
- **Drehen und fliegen** · Bild 2205 bis 2570
- **Einschlafen** · Bild 2571 bis 2635
- **Aufwachen** · Bild 2636 bis 2683
