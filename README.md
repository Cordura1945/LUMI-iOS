# LUMI – iOS-App (Module 1–4)

## Inhalt
```text
LUMI/
├── App/            LUMIApp.swift (Entry-Point + RootView), AppCoordinator.swift
├── Core/Audio/     AudioSessionManager.swift (ruhige Wiedergabe, respektiert Stummschalter)
├── Core/Media/     LumiClip.swift, LumiVideoEngine.swift, LumiVideoView.swift
├── DesignSystem/   Theme.swift, GlowingGlassButton.swift, NightSkyBackground.swift
├── Features/Intro/ IntroView.swift (inkl. MainMenuView)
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

## Modul 3: Live-Gespräch mit Lumi
```text
LUMI/
├── Core/Audio/
│   ├── AudioSessionManager.swift          .ambient / .playback, Mikrofon-Erlaubnis
│   └── SessionTimerManager.swift          15 min (Abschied ab 13:30), 2 min Stille, Tageslimit
├── Core/Realtime/
│   ├── LumiToolCall.swift                 7 Tool-Calls, streng geprüft
│   ├── LumiRealtimeSession.swift          Schnittstelle für echte und Demo-Verbindung
│   ├── ElevenLabsLumiSession.swift        Gespräch mit Lumis ElevenLabs-Agenten (WebRTC)
│   └── DemoRealtimeSession.swift          Offline-Lumi für Simulator, CI und Tests
├── Core/Security/TokenService.swift       Kurzlebiger Gesprächs-Token vom eigenen Server
├── Core/Persistence/Models/ConversationLog.swift   Gesprächsdauer, Geschichtentitel, Eltern-Hinweise
├── Features/Conversation/                 ConversationStageView + ConversationModel
└── Features/Parents/ConversationInsightsPanel.swift  Hinweise, Gesprächszeit, gemerkte Fakten
backend/token-server/                      Cloudflare Worker: einziger Ort mit den API-Keys
```

### Datenschutz
- In der App steckt **kein** API-Key. Sie kennt nur die Adresse des Token-Servers und eine App-Kennung (beides Build-Einstellungen in `project.yml`).
- An den Token-Server gehen nur Alter, Lieblingsthemen, Stimme, Tempo und Zuhör-Geduld – nie Name, Fakten oder Geräte-IDs. Der Server speichert nichts.
- Lokal gespeichert werden nur Dauer, Geschichtentitel, Eltern-Hinweise und gemerkte Fakten; keine Tonaufnahmen, keine Mitschrift. Die Spracheingabe des Kindes wird nicht transkribiert.

### Token-Server einrichten (einmalig, alles im Browser)
1. Kostenloses Cloudflare-Konto anlegen. Unter **My Profile → API Tokens → Create Token** die Vorlage **„Edit Cloudflare Workers“** wählen. Die **Account ID** steht in der Workers-Übersicht rechts.
2. Im GitHub-Repo unter **Settings → Secrets and variables → Actions** diese Secrets anlegen: `CLOUDFLARE_API_TOKEN`, `CLOUDFLARE_ACCOUNT_ID`, `ELEVENLABS_API_KEY`, `OPENAI_API_KEY`. (Die App-Kennung `LUMI_CLIENT_TOKEN` steht bereits in `wrangler.toml` und `project.yml`; sie ist kein Geheimnis.)
3. **Actions → „Token-Server deployen“ → Run workflow.** Der Lauf zeigt am Ende die Worker-Adresse und prüft, ob ein gültiges Kurzzeit-Token kommt.
4. Die Adresse mit `/session` am Ende in `project.yml` bei `LUMI_TOKEN_SERVER_URL` eintragen. Ab dann bauen alle Builds mit echter Verbindung; ohne Adresse läuft im Debug-Build die Offline-Demo.

### Verhalten
- Nach der Begrüßung hört Lumi zu. Spricht das Kind los, verstummt Lumi sofort (Barge-In) und das Video wechselt aufs Zuhören.
- Rätselkarte, Antwort-Knöpfe, Geschichtentitel und Stimmung steuert das Modell über Tool-Calls. `alert_parents` zeigt „Bitte hol kurz Mama oder Papa ans Handy“ und legt einen Hinweis im Elternbereich ab.
- Fehlen Clips wie `speaking.mp4` oder `happy.mp4`, läuft `idle_loop` ruhig weiter. Neue Clips werden automatisch genutzt, sobald die Datei mit passendem Namen im Bundle liegt.
- CI-Screenshots `08`–`10` zeigen Begrüßung, Rätsel und Eltern-Hinweis im Demo-Modus (`-LUMIStartScreen conversation -LUMIRealtimeDemo greeting|riddle|alert`).

## Modul 4: Nest-Geschichten (offline)

```text
LUMI/
├── Core/Stories/NestStory.swift             # Geschichte, Katalog aus stories.json, Dauer-Cache
├── Core/Stories/StoryNarrator.swift         # Abspielen: Audiodatei (Lumis Stimme) oder Systemstimme als Ersatz
├── Core/Persistence/Models/StoryListenRecord.swift  # „Zuletzt gehört“ (Titel + Datum, lokal)
├── Features/OfflineStories/OfflineStoriesView.swift  # Liste der drei Geschichten
├── Features/OfflineStories/StoryPlayerView.swift     # Player mit Titelkarte, Fortschritt, Gute-Nacht-Ende
├── Features/OfflineStories/StoryPlayerModel.swift    # Zustände bereit → läuft ⇄ pausiert → zu Ende
└── Resources/Stories/stories.json + story_<id>.m4a   # Texte und fertige Audiodateien
tools/story-audio/generate_story_audio.py    # erzeugt die .m4a einmalig (ElevenLabs, Stimme „Mini“)
.github/workflows/story-audio.yml            # läuft bei Textänderungen und committet die Audiodateien
```

### Verhalten
- **Geschichten** im Hauptmenü öffnet drei große Karten. Ein Tipp öffnet den Player; Abspielen startet die Geschichte.
- Während der Geschichte läuft Lumis ruhige Augen-zu-Schleife stumm. Die Geschichte läuft auch bei Stummschalter und gesperrtem Bildschirm weiter (Hintergrund-Audio).
- Am Ende wird der Bildschirm dunkel („Gute Nacht!“), nach 12 Sekunden schläft Lumi wieder ein (Start-Ritual).
- Ohne Audiodatei liest die deutsche Systemstimme des iPhones vor, damit die App nie stumm bleibt.

### Datenschutz
- Kein Netzwerk, kein Mikrofon. An ElevenLabs gehen nur einmalig im Workflow die fest geschriebenen Geschichtentexte, nie Kinderdaten.
- „Zuletzt gehört“ wird nur lokal gespeichert und nur, wenn im Nest ein Kind ausgewählt wurde. Eltern sehen und löschen die Einträge im Elternbereich.

### Geschichten ändern
Text in `LUMI/Resources/Stories/stories.json` ändern und pushen. Der Workflow „Geschichten-Audio erzeugen“ spricht nur geänderte Geschichten neu (Repo-Secret `ELEVENLABS_API_KEY`) und committet die Dateien in denselben Branch.

### CI
Screenshots `12_geschichten`, `13_geschichte_bereit`, `14_geschichte_laeuft`, `15_geschichte_gute_nacht` (`-LUMIStartScreen stories|story`, `-LUMIStoryDemo playing|finished`).

## Lumis Stimme: ElevenLabs Agents

```text
LUMI/Core/Realtime/ElevenLabsLumiSession.swift   # ElevenLabs Swift SDK (4.0.0): Gespräch, Sprechzustand, Client-Tools
tools/elevenlabs/lumi_prompt.md                  # Lumis System-Prompt mit {{child_age}}, {{age_style}}, {{child_topics}}
tools/elevenlabs/setup_agent.py                  # legt den Agenten samt Werkzeugen an bzw. gleicht ihn ab (idempotent)
tools/elevenlabs/agent.json                      # Agent-ID, Standardstimme, Werkzeug-IDs
```

- **Stimmen:** „Mini“ (hell & hoch, Standard, erzählt auch die Nest-Geschichten) und „Milly“ (neugierig & sanft), auswählbar im Elternbereich unter **Stimme**. Die App schickt nur die Stimmen-ID und das Tempo als erlaubte Überschreibung mit.
- **Ablauf:** App → Token-Server (`provider: "elevenlabs"`) → kurzlebiger Gesprächs-Token + Alter/Themen als Prompt-Variablen → WebRTC-Gespräch mit dem Agenten. Der ElevenLabs-API-Key liegt nur als Secret im Worker.
- **Datenschutz:** Agent mit Zero-Retention-Modus und ohne Sprachaufnahme; Name und gemerkte Fakten verlassen das Gerät nie.
- **Agent ändern:** `ELEVENLABS_API_KEY=… python3 tools/elevenlabs/setup_agent.py` (Prompt in `lumi_prompt.md` anpassen, dann erneut ausführen).

