# Lumis Startfilm

- `szene.js` malt die Kulisse (Nacht und Morgen) und setzt die echte 3D-Lumi aus `LUMI/Resources/Lumi3D/Lumi.html` hinein.
- `film.py nacht|tag <Datei.mp4>` rendert den Film (9,2 s, 1080 × 2340). Mit Zeiten statt Datei entstehen Einzelbilder: `film.py nacht /tmp/bilder 1.5 4.8`.
- `melodie.py <Datei.wav>` erzeugt die Melodie. Eigene Komposition, keine fremden Klänge. In die App kommt sie als AAC: `ffmpeg -i x.wav -c:a aac -b:a 128k LumiStartMelodie.m4a`.
- Ziel: `LUMI/Resources/Video/LumiStartNacht.mp4`, `LumiStartTag.mp4`, `LumiStartMelodie.m4a`. Ändert sich die Länge, `LumiOpening.filmSeconds` anpassen.
- Ablauf in der App: `LumiOpening.swift` und `IntroView.playOpening`. Die 3D-Lumi lädt während des Films und fliegt danach durchs Baumhausfenster herein.
