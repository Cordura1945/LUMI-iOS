# AGENTS.md: LUMI für alle KI-Agenten

Gemeinsame Anleitung für **ChatGPT**, **Claude** und jeden weiteren Agenten in diesem Repo.
Auftraggeber und einzige Freigabe-Instanz ist **Hans** (GitHub: Cordura1945).
Kommunikation, Commits und Doku auf **Deutsch**.

Jede Sitzung beginnt mit: diese Datei lesen → `HANDOVER.md` lesen → Branch aktualisieren (`git pull --rebase`).
Jede Sitzung endet mit: Eintrag in `HANDOVER.md` → Commit → Push (nie Force-Push).

## 1. Was LUMI ist

Deutsche iOS-App für Kinder von 2 bis 7 Jahren. Lumi ist eine cremeweiße, flauschige Eule mit
blauer Strick-Zipfelmütze und leuchtender Papierlaterne. Kinder sprechen mit ihr im Vollbild
(Live-Gespräch über ElevenLabs), hören Nest-Geschichten offline. Lumi wird ab 0.9.0 als
**3D-Figur (Lumi V8, `Lumi.html` in einer WKWebView)** im Baumhaus gezeigt; Rive-Figur und Video bleiben Rückfall.

## 2. Zuständigkeiten

| Bereich | Zuständig | Dateien |
| --- | --- | --- |
| 3D-Lumi V8: Modell und Bewegungen (`owl.js`, `motion.js`), neu gebündelt mit `Export/buendeln.cjs` | **ChatGPT** | `tools/lumi3d/` |
| Einbau der 3D-Lumi, `LUMI/Resources/Lumi3D/Lumi.html`, Kulissen | **Claude** | `LUMI/Core/Puppet/Lumi3DFigure.swift`, `LUMI/Features/Intro/TreeHouseStage.swift`, `tools/kulissen/` |
| Charakterdesign, Grafiken der Teile, Mimik | **ChatGPT** | `tools/rive/lumi_eule/bilder/`, `tools/rive/originale/`, `tools/rive/zerlegung/` |
| Rigging, Meshes, Bewegungsabläufe, Animationsquellcode | **ChatGPT** | `tools/rive/erzeuger/`, `tools/rive/lumi_eule/scene.rml` |
| Rive CLI ausführen, Rendern, technische Prüfung | **Claude** (und CI für alle) | `tools/rive/pruefen.sh`, `tools/rive/vorschau/`, `.github/workflows/rive-check.yml` |
| Export der `.riv` (Rive-Login von Hans) | **Claude** | `LUMI/Resources/Rive/lumi_eule.riv` |
| iOS-Einbau, Swift, Tests, Builds, .ipa | **Claude** | `LUMI/`, `LUMITests/`, `project.yml`, `.github/workflows/ios-build.yml`, `ipa-build.yml` |
| Backend (Token-Server), Stimme, Geschichten-Audio | **Claude** | `backend/`, `tools/elevenlabs/`, `tools/story-audio/` |
| Freigabe für `main`, Kosten, Konten, Schlüssel | **Hans** | – |

Gemeinsame Dateien: `AGENTS.md`, `CLAUDE.md`, `HANDOVER.md`, `tools/rive/docs/`.
Wer eine Datei aus dem Bereich des anderen ändern muss, schreibt das vorher als offene Aufgabe in
`HANDOVER.md` oder macht eine kleine, klar beschriebene Änderung und vermerkt sie dort.

## 3. Branches und Regeln gegen Überschreiben

- `main`: nur nach erfolgreicher Prüfung **und Hans' ausdrücklicher Freigabe**. Kein Agent pusht ohne sie auf `main`.
- `lumi-rive`: Version 1 der Rive-Eule (Stand 0.7.0). **Bleibt unverändert** als Vergleich und Rückfall.
- `lumi-animation-v2`: gemeinsamer Arbeitsbranch für Lumi v2. ChatGPT arbeitet hier an Kunst und Animation,
  Claude ergänzt Prüfung, Export und App-Einbau.
- Optional für größere Umbauten: eigener Branch `lumi-animation-v2-<agent>-<thema>` und danach Merge in `lumi-animation-v2`.
- Vor jedem Push: `git pull --rebase origin <branch>`. **Nie** `--force`, nie fremde Commits umschreiben oder löschen.
- Kleine Commits mit klarer Nachricht, Präfix `[ChatGPT]` oder `[Claude]`.
- Keine bestehenden Dateien löschen. Veraltetes umbenennen oder in der Doku als veraltet markieren.
- Konflikt in einer Datei des anderen Agenten: nicht auflösen, sondern in `HANDOVER.md` melden.

## 4. Sicherheit und Kinderschutz (verbindlich)

- **Niemals** API-Schlüssel, Tokens, Passwörter, Rive-Login oder Gerätecodes ins Repo, in Commits, Logs oder die App.
  Schlüssel liegen nur als GitHub-Secrets (`ELEVENLABS_API_KEY`, `OPENAI_API_KEY`, …) oder Worker-Secrets.
  Die App bekommt nur kurzlebige Gesprächs-Tokens vom eigenen Token-Server.
- Keine Kinderdaten in die Cloud. Profile und Gedächtnis bleiben auf dem Gerät (SwiftData).
- Lumi spricht Deutsch, warm, 25–45 Wörter pro Antwort. Bilder und Bewegungen ruhig und nicht überfordernd.
- Design: Nachtblau `#0B1026`, Gold `#F5C451`, Amber `#E88D2A`. Glas-Knöpfe mit mindestens 60 pt Tippfläche.
- Code vollständig und kompilierbar, ohne `TODO` oder Platzhalter.

## 5. Projektstruktur

```text
AGENTS.md / CLAUDE.md / HANDOVER.md   Anleitung, Claude-Einstieg, gemeinsames Übergabeprotokoll
project.yml                           XcodeGen-Projekt (LUMI.xcodeproj ist nicht im Repo)
LUMI/
  App/            Einstieg (LUMIApp.swift), AppCoordinator, Debug-Startoptionen
  Core/Audio/     Audio-Session
  Core/Media/     LumiVideoEngine (Videoclips + Steuerung der Rive-Figur), LumiClip
  Core/Puppet/    LumiPuppetDirector (Ereignis → Bewegung/Gesicht), LumiRivePuppet (Rive-Runtime, View Model)
  Core/Realtime/  Live-Gespräch (ElevenLabs Agents)
  Core/Persistence/, Core/Security/, Core/Stories/
  DesignSystem/   Farben, Schriften, Glas-Knöpfe, Sternenhimmel
  Features/       Intro (Aufwachen, Bühne), Stage (Gespräch), Parents (Elternbereich)
  Resources/      Rive/lumi_eule.riv, Video/, Stories/, Fonts/, Assets.xcassets
LUMITests/        Unit-Tests (u. a. LumiPuppetDirectorTests)
backend/token-server/   Cloudflare Worker: gibt kurzlebige Tokens aus
tools/rive/       Rive-Projekt (siehe unten)
tools/elevenlabs/ Agent-Prompt und Einrichtung
tools/story-audio/ Erzeugung der Geschichten-Audios
.github/workflows/ ios-build, ipa-build, rive-check, story-audio, deploy-token-server
```

### Rive-Projekt `tools/rive/`

```text
tools/rive/
  README.md              Kurzüberblick
  pruefen.sh             EIN Befehl: Szene erzeugen, prüfen, alle Zustände rendern
  lumi_eule/             Rive-CLI-Projekt: rive.yaml, scene.rml (erzeugt), bilder/ (Teile als PNG)
  erzeuger/              build_rml.py (schreibt scene.rml), positionen.json, meshviz.py
  originale/             gemalte Ausgangsbilder und Freistellmaske
  zerlegung/             Skripte: Bild → Teile (seg, parts, export, zusatzteile, Hilfen)
  vorschau/              zustaende.sh, video.sh, geschichte.py, kontaktblatt.py
  docs/                  RIVE_CLI.md, RIG_UND_ANIMATION.md, RENDERN_UND_TESTEN.md, ZERLEGUNG.md, bilder/
```

Quelle der Wahrheit ist derzeit `erzeuger/build_rml.py` → `scene.rml`. Wer `scene.rml` von Hand ändert,
muss die Änderung in den Erzeuger übernehmen oder (Entscheidung von ChatGPT, in HANDOVER.md vermerken)
den Erzeuger stilllegen und ab dann nur noch RML von Hand pflegen (`rive docs workflow` beschreibt das).

## 6. Werkzeuge und Befehle

| Zweck | Befehl |
| --- | --- |
| Rive CLI installieren | `curl -fsSL https://releases.rive.app/cli/install.sh \| sh` (Details: `tools/rive/docs/RIVE_CLI.md`) |
| Szene erzeugen + prüfen + rendern | `tools/rive/pruefen.sh` |
| Nur prüfen | `tools/rive/pruefen.sh --nur-check` |
| Vorschauvideo | `tools/rive/vorschau/video.sh /tmp/lumi.mp4` |
| Rive-Doku | `rive docs --list`, `rive docs rigging`, `rive schema <Typ>` |
| .riv exportieren (Login nötig, nur Claude) | `rive tools/rive/lumi_eule --publish --output-dir=LUMI/Resources/Rive` |
| App bauen + Tests + Screenshots | Workflow „iOS Build“ per Dispatch auf dem Branch (macOS-Runner) |
| .ipa für Hans | Workflow „iPhone-App (.ipa) bauen“ per Dispatch → Release `ipa-<version>-run<n>` |
| Rive prüfen ohne eigene CLI | Push auf `lumi-*` mit Änderung in `tools/rive/` → Workflow „Rive prüfen und rendern“ → Release `rive-preview-<branch>` (Kontaktblatt, Einzelbilder, Video) |

Python-Abhängigkeiten für die Rive-Skripte: `numpy`, `opencv-python`, `scipy`, `pillow`; dazu `ffmpeg`.
Hans hat keinen Mac: Alles Kompilieren läuft über GitHub Actions.

## 7. Schnittstelle Rive ↔ App (Vertrag)

Artboard `Lumi`, State Machine `Lumi`, View Model `LumiVM` mit:
Trigger `wake`, `sleep`, `cheer`, `fly`, `spin` · Boolean `isListening`, `isSpeaking` ·
Number `speechLevel` (0–100, Schnabelöffnung) · Enum `mood` (`ruhig`, `froh`, `lachen`, `traurig`,
`muede`, `wach`, `neugierig`, `ueberrascht`, `nachdenklich`, `schuechtern`).

Neue Eigenschaften, Zustände und Gesichter dürfen dazukommen. Bestehende Namen umbenennen oder
entfernen nur zusammen mit App-Code und Tests (`LUMI/Core/Puppet/`, `LUMITests/LumiPuppetDirectorTests.swift`).
Neue Eigenschaften in `HANDOVER.md` eintragen, damit Claude sie in der App anschließt.

## 8. Definition von „fertig“ für eine Animationsänderung

1. `tools/rive/pruefen.sh` ohne Fehler, `scene.rml` passt zum Erzeuger.
2. Kontaktblatt und Video angesehen (lokal oder Release `rive-preview-<branch>`), nichts abgeschnitten, keine Sprünge.
3. Claude exportiert die `.riv`, iOS-Build mit Tests grün, Simulator-Screenshots geprüft.
4. Eintrag in `HANDOVER.md` mit Testergebnis.
5. Hans testet die .ipa und gibt frei. Erst dann kommt es auf `main`.
