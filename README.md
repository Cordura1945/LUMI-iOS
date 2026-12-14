# LUMI – iOS-App (Modul 1 + 2)

## Inhalt
```text
LUMI/
├── App/            LUMIApp.swift (Entry-Point + RootView), AppCoordinator.swift
├── Core/Audio/     AudioSessionManager.swift (ruhige Wiedergabe, respektiert Stummschalter)
├── Core/Media/     LumiClip.swift, LumiVideoEngine.swift, LumiVideoView.swift
├── DesignSystem/   Theme.swift, GlowingGlassButton.swift, NightSkyBackground.swift
├── Features/Intro/ IntroView.swift (inkl. MainMenuView)
├── Features/Shared/UpcomingModuleView.swift (Zwischen-Screen bis Nest/Geschichten/Eltern gebaut sind)
└── Resources/Video/ intro_landing.mp4, idle_loop.mp4
```

## Bauen ohne Mac (GitHub Actions)
Jeder Push auf `main` startet den Workflow **iOS Build** (`.github/workflows/ios-build.yml`) auf einem macOS-Runner:
1. `xcodegen generate` erzeugt `LUMI.xcodeproj` aus `project.yml` (das Projekt liegt deshalb nicht im Repo).
2. `xcodebuild` kompiliert die App für den iPhone-Simulator.
3. Die App startet im Simulator; nach 4 s und nach 22 s entsteht je ein Screenshot (Intro und Hauptmenü).
4. Build-Log und Screenshots liegen danach unter *Actions → Lauf → Artifacts*.

Manuell starten: *Actions → iOS Build → Run workflow*.

## Videos austauschen
Neue Datei mit **gleichem Namen** nach `LUMI/Resources/Video/` legen (`intro_landing`, `idle_loop`; erlaubt `.mp4`, `.mov`, `.m4v`). Der Code bleibt gleich.

## Schriften
`LUMI/Resources/Fonts/` enthält Fraunces und Nunito als variable Schriften von Google Fonts (SIL Open Font License, Lizenztexte liegen daneben). Sie sind in `project.yml` unter `UIAppFonts` eingetragen.

## Verhalten
- Das Intro (`intro_landing.mp4`, Originalvideo, unverändert, mit Ton) läuft einmal; **Antippen irgendwo** überspringt es sofort.
- Danach läuft ohne schwarzes Bild die ruhige Schleife `idle_loop.mp4`: Lumi hält ihre Laterne, schließt langsam die Augen und öffnet sie wieder (3,5 s, aus dem Ende deines Videos geschnitten, ohne Ton).
- Danach erscheinen nacheinander die Glas-Knöpfe **Sprechen**, **Geschichten** und der kleinere **Eltern**-Knopf (60 pt). Sie öffnen vorerst einen Zwischen-Screen mit **Zurück**-Knopf.
- „Bewegung reduzieren“ (iOS-Bedienungshilfen) stoppt das Sternenglimmen und die Knopf-Animationen.
- Kein Netzwerk, keine Datenspeicherung, kein Tracking.

## Modul 2: Nest, Kinderprofile, Eltern-Sperre
```text
LUMI/
├── App/DebugLaunchOptions.swift          Startoptionen für CI-Screenshots (nur DEBUG)
├── Core/Persistence/
│   ├── Models/ChildProfile.swift          Name, Alter 2–7, max. 3 Lieblingsthemen, Bild-Symbol
│   ├── Models/ChildProfileOptions.swift   ChildAvatar, ChildTopic (feste Auswahl, kein Freitext)
│   ├── Models/ParentSettings.swift        Stimme, Sprechtempo, Zuhör-Geduld, Tageslimit
│   ├── ChildProfileDraft.swift            Prüfregeln für Profile
│   ├── LocalMemoryStore.swift             Anlegen, Ändern, Löschen, „Alle Daten löschen“
│   └── LumiPersistence.swift              SwiftData-Container (lokal, Dateischutz, kein Backup)
├── DesignSystem/LumiScreenHeader.swift    Kopfzeile, Karten, Chips, Profil-Symbol
├── Features/Nest/NestProfileView.swift    „Wer hört heute zu?“
└── Features/Parents/                      Eltern-Sperre, Elternbereich, Profil-Editor
LUMITests/                                 Unit-Tests (Prüfregeln, Rechenaufgabe, Speicher)
```

### Verhalten
- **Sprechen** öffnet das Nest. Große Kacheln (Bild + Name) zeigen die Kinder; ein Tipp merkt sich das Kind und öffnet vorerst den Zwischen-Screen fürs Gespräch (Modul 3).
- **Kind hinzufügen** liegt bewusst hinter der Eltern-Sperre, weil Kinder noch nicht tippen und ein Namensfeld in Elternhand gehört.
- **Eltern-Sperre:** wechselnde Aufgabe (zweistellige Addition oder z. B. 7 × 14). Nach jedem Fehlversuch neue Aufgabe, nach 3 Fehlversuchen 30 s Pause.
- **Elternbereich:** Profile anlegen/bearbeiten/löschen (max. 6), Stimme, Sprechtempo, Zuhör-Geduld (1,8–3,5 s), Tageslimit (10–90 min), **Alle Daten löschen** mit Bestätigung. Er schließt sich automatisch, wenn die App in den Hintergrund geht.
- **Datenschutz:** SwiftData-Datei in `Application Support/LUMIStore`, Dateischutz `completeUnlessOpen`, vom Backup ausgenommen, kein CloudKit, kein Netzwerk.

### CI
Der Workflow führt zusätzlich die Unit-Tests aus und macht Screenshots `03_nest_leer` bis `07_kind_hinzufuegen`. Dafür startet die App im Debug-Build mit `-LUMIInMemoryStore`, `-LUMISeedDemoProfiles` und `-LUMIStartScreen nest|gate|parents|editor`; echte Daten werden dabei nicht berührt.
