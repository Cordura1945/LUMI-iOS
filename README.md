# LUMI – Modul 1: Design-System, Video-Engine, Intro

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
