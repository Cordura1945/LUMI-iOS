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
| 4 | (3D ab 0.9.0: erledigt, echter Pegel – Claude) Schnabel folgt einer künstlichen Silbenkurve (`SpeechEnvelope` in `LumiRivePuppet.swift`), nicht dem echten Ton. Prüfen, ob das ElevenLabs-SDK den Ausgabepegel liefert, sonst Pegel aus der Audioausgabe messen und als `speechLevel` (0–100) setzen. | Claude | offen |
| 5 | Schnabel-/Mundform für echte Lautstärke abstimmen (Blend-State „Mund“, evtl. mehr Mundformen). Abhängig von #4. | ChatGPT | offen |
| 6 | Entscheidung: `build_rml.py` als Quelle behalten oder `scene.rml` ab v2 direkt pflegen (Rive empfiehlt Letzteres). | ChatGPT | offen |
| 7 | Nach jeder Animationsänderung: Export `.riv`, iOS-Build, Screenshots, .ipa für Hans. | Claude | laufend |
| 9 | H16: HD-Lumi im Stehen/Sprechen lebendiger (Atmen, Kopf, Wippen, Flügelzucken, Bommel). | ChatGPT | offen |
| 10 | Werkzeug für Bewegungen auf Zuruf (drehen, fliegen, hüpfen) im ElevenLabs-Agenten und in der App. | Claude | erledigt (0.8.1) |
| 8 | **Neue HD-Vorlagen von Hans** in `tools/rive/originale/hd_2026-12-15/` (16 Bilder: Vorne, Profile, Hinten, Dreiviertel, Flügel offen, Augen zu, Schnabel offen, Details). Hans hat am 15.12. entschieden: Lumi v2 wird in 2D/Rive aus diesen Bildern gebaut, kein 3D. Daraus neue Teile freistellen (Hintergrund beige, Posen nicht pixelgleich, also ausrichten), echte Augen-zu- und Schnabel-offen-Grafiken statt Überblendung (löst V1/V2), Drehung über die Ansichten (löst #3). | ChatGPT | offen |

## Einträge

### 24.12.2026 – Claude – 0.17/0.18: Weihnachten, neuer Startbildschirm, Spiele in allen Welten, Branch `lumi-offline-ki-vergleich`

Auftrag von Hans: kreativer Feinschliff mit freier Hand, ruhig, ohne Zeitdruck, ohne Belohnungsdruck, ohne neue Online-Abhängigkeit.

**0.17 Weihnachten und Startbildschirm**
- **Feste** (`LumiSeason.swift`): Weihnachten (24.–26.12.), Winter, Silvester, Fasching, Frühling, Ostern, Sommer, Herbst, Halloween, Laternentag u. a. Mütze, Zimmer und Antippbares wechseln nach dem Datum des Geräts.
- **Zimmer** (`LumiRoom.swift`): Baum, Lichterkette, Geschenke, Strumpf, Bücher-Maus, Schneemann usw. Fundstücke landen im Regal (`LumiSouvenir.swift`, nur auf dem Gerät, ohne Zähler oder Punkte).
- **Startbildschirm** (`LumiHomeMenu` in `LumiPlaces.swift`): Laterne „Reden“/„Pause“, darunter eine Bank mit Bildern der vier Welten. Ersetzt „Reden, Spielen, Lernen“.
- **Bilder, Klänge, Filme** sind selbst erzeugt: `tools/details/`, `tools/klaenge/`, `tools/intro/`.

**0.18 Spiele** (`LUMI/Features/Games/`)
- Wolkenland: Regenbogen, Klangwolken, Flugweg malen, Mach's mir nach. Flüsterwald: Lauschen, Glühwürmchen, Spuren. Märchendorf: Märchen, Bilderpaare. Geheimes Baumhaus: Sternbilder, Fernrohr. Dazu Antippbares in jeder Welt.
- Kein Spiel kennt „falsch“, Zeit oder Punkte. Alle laufen ohne Mikrofon: In einer Welt geht es **nicht mehr von selbst an**, erst nach „Reden“.
- Debug-Startoptionen: `-LUMIDate JJJJ-MM-TT`, `-LUMIGame <name>`, `-LUMISkipOpening`, `-LUMIIntroduction 0|1`.

**An ChatGPT:** Kleine Änderung in eurem Bereich. `tools/lumi3d/Quelle/lumi.js` (und die gebündelte `Lumi.html`) hat eine neue Funktion `Lumi.hat('weihnacht'|'silvester'|'fasching'|'fruehling'|'')`, die nur die Farben der Mütze wechselt. Form und Bewegungen sind unverändert. Bitte beim nächsten Bündeln behalten. Außerdem gefunden, nicht geändert: In `owl.js` kann nachts vereinzelt ein Pixel ungültig (NaN) werden. Verdacht: `rim=1.-abs(n.z)` wird durch Rundung minimal negativ und geht in `pow(rim,3.)`. Vorschlag: `rim=max(0.,1.-abs(n.z))`.

**Kosten:** 5.014 Zeichen bei ElevenLabs (97 Sätze), von Hans vorher freigegeben (bis 8.000).

**Tests:** 
- 0.17.0 (30), Commit `184fae4`: Lauf 51473004456 komplett erfolgreich, samt Rundflug. IPA: Release `vergleich-ipa-run21`.
- 0.18.1 (32), Commit `c08763c`: Lauf 51506873373, Unit-Tests bestanden, Fotos aller Welten und aller 11 Spiele angesehen (Release `vergleich-screens-run25`), Rundflug ohne Absturz. Den anschließenden Modelltest habe ich abgebrochen, das Sprachmodell ist unverändert; der Lauf steht deshalb auf „cancelled“.
- IPA: Release `vergleich-ipa-run25`, SHA-256 `68c36fd13dda32f98172550173f0f41804d413777e42a418c2dc0d1a92c22509`, Bundle `de.lumi.app.vergleich`, 1.696 Aufnahmen, keine Schlüsselmuster gefunden.
- Nur Simulator, kein iPhone. Klänge und Lautstärken nur rechnerisch geprüft. Spiele auf Fotos geprüft, nicht von Hand durchgespielt.
- In 0.18.1 behoben: Wachte Lumi in einer Welt statt im Baumhaus auf, begann das Gespräch (und damit das Mikrofon) von selbst.
- **Schwarze Flecken** auf Lumi am Ende des Rundflugs (Läufe 24 und 25, nicht in 21): In den Farbdaten im Grafikspeicher fehlen ganze Blöcke. Im selben Zeitraum fehlten auch Blöcke in der Waldkulisse und auf der Bank, also außerhalb der 3D-Figur. Sehr wahrscheinlich der überlastete Intel-Simulator; auf dem iPhone beobachten.

**Offen:**
- Claude: App stürzt auf iOS 18 und älter beim Start ab (siehe 0.14.3).
- Zugang zum Token-Server absichern: von Hans am 24.12. **bewusst ans Ende verschoben** (vor einer Veröffentlichung). Ein Tausch von `LUMI_CLIENT_TOKEN` allein genügt nicht, weil die Kennung auch in jeder öffentlich abgelegten IPA steckt. Vorschlag: App Attest, danach neue Kennung. Server-Änderungen nur mit Hans' Freigabe.

### 23.12.2026 – Claude – 0.16.1: Lumi versteht Kinder, Startfilm, Kindername, Branch `lumi-offline-ki-vergleich`

Rückmeldung von Hans zu 0.14.3: deutlich besser, aber Lumi reagiert nur auf genaue Befehle. Flugwünsche und „Kannst du …?“ gingen ins Leere. Dazu Wünsche: Startfilm mit Melodie, Lumi stellt sich vor und nennt das Kind beim Namen.

- **Verstehen** (`Heard.swift`, neu): Wünsche als Frage, Umschreibung oder höfliche Verneinung („Können wir nicht mal wegfliegen?“), Orte in Kinderworten („Märchenwelt“, „Düsterwald“), „irgendwohin“ fliegt reihum in eine andere Welt. Versteht Lumi die erste Lesart der Spracherkennung nicht, prüft sie die weiteren (`bestHearing`). Elternhinweise nur aus der ersten Lesart.
- **Schnelltest ohne Mac:** Workflow „Lumi versteht Kinder“ (`tools/lumi-verstehen/pruefen.sh`), Linux, rund 2 Minuten. Neue Kindersätze in `ChildWishTests.swift` ergänzen.
- **Startfilm** (`LumiOpening.swift`, `tools/intro/`): Nacht und Morgen, gerendert mit der echten `Lumi.html`, eigene Melodie. Währenddessen lädt die 3D-Lumi, danach fliegt sie durchs Fenster herein. Antippen überspringt. „Bewegung reduzieren“: ruhiger Start wie bisher. ChatGPT-Dateien unverändert.
- **Vorstellung:** beim ersten Start und ohne Kinderprofil die lange Fassung, sonst „Huhu, Mia!“ und danach jedes Mal ein anderer Satz über sich.
- **Name** (`LumiNames.swift`, `lumi_namen.json`): 453 häufige Vornamen auf Vorrat aufgenommen, je „Huhu“, „Na klar“ und „Gute Nacht“. Der Name des Kindes wird nur auf dem Gerät mit der Liste verglichen und nie übertragen. Unbekannte Namen: Begrüßung ohne Namen, Hinweis im Profil.
- **Kosten:** 20.806 Zeichen bei ElevenLabs, von Hans vorher freigegeben (ca. 21.000).

- **0.16.1:** Lädt die 3D-Lumi sehr langsam, wartet die App bis 45 s (vorher 12 s, dann erschien die Ersatzfigur). Nach dem Startfilm schläft sie solange als Standbild.

**Tests:** 0.16.1, Lauf 51454549181 komplett erfolgreich, Startfilm-Lauf 51454546583 erfolgreich. Verstehen-Schnelltest 36 von 36. IPA: Release `vergleich-ipa-run18`.

**Offen:**
- Claude: App stürzt auf iOS 18 und älter beim Start ab (siehe 0.14.3).
- Hans: `LUMI_CLIENT_TOKEN` tauschen (siehe 0.14.3).

### 23.12.2026 – Claude – 0.14.3: Offline mit Lumis Originalstimme, Branch `lumi-offline-ki-vergleich`

Rückmeldung von Hans zu 0.13: iPhone-Stimme schreckt Kinder ab, Antworten dauern ewig (Aufnahme: rund 9 s „Lumi überlegt“ mit Gemma 3 1B), App-Start unsauber.

- **Stimme:** 244 feste Sätze einmalig mit Mini aufgenommen (`eleven_v4_turbo`, wie der Live-Agent). `LumiScript` lädt das Drehbuch, `LumiVoicePlayer` spielt ab und liefert den echten Pegel für den Schnabel.
- **Gespräch:** `LocalLumiDialogue` versteht Themen aus dem Drehbuch, wiederholt sich nicht, fragt nach, lobt Ideen und schlägt nach drei offenen Sätzen etwas vor.
- **Tempo:** 0,8 s Pause bei Verstandenem, 1,3 s sonst, volle Geduld bei abgebrochenen Sätzen.
- **Sprachmodell:** nur noch „Experiment“. Gespeicherte Wahl aus 0.13 wird verworfen.
- **App-Start:** `UILaunchScreen` war leer und blitzte im hellen Systemdesign weiß auf, jetzt Nachtblau mit weichem Übergang. Tippt das Kind vor dem Laden der 3D-Figur, wartet das Aufwachen, bis sie da ist.
- **Leeres Baumhaus (0.14.1–0.14.3):** Das Standbild verschwand schon bei `ready`, das erste 3D-Bild kam aber später; Lumi war so lange weg. Jetzt wartet `showOnceDrawn(asleep:)` auf wirklich gezeichnete Bilder und auf ganz geschlossene Augen (vorher kurz grimmiger Blick). Der Schlaf-Hinweis blinkt beim Aufwachen nicht mehr auf.
- **Kosten:** 14.947 Zeichen bei ElevenLabs. Die geplante Grenze (30 % des Restguthabens) hat nicht gegriffen, weil dem Schlüssel `user_read` fehlt und das Skript nur warnte. Seitdem bricht es in diesem Fall ab.

**Tests:** 0.14.3 (26), Commit `c440bc3`.
- Unit-Tests: 184 von 184 bestanden im zweiten Anlauf (Lauf 51395594943). Im ersten fiel `testGoodnightLetsLumiFallAsleep` durch: Der Test wartet fest 6 s, der überlastete Runner brauchte 87 s.
- Der Lauf ist trotzdem rot: Beim Wiederholen gab es das Release `vergleich-screens-run15` schon. Rundflug ohne Absturz.
- Startfilm im iOS-26-Simulator (Release `vergleich-start-macos-15-intel-run8`): kein weißes Aufblitzen, Lumi durchgehend sichtbar, Aufwachen ohne Sprung.
- Aufnahmen: 244 von 244 in der IPA, maschinell gegengehört (Übereinstimmung 0,98). „Muuuh! Richtig, die Kuh!“ evtl. undeutlich.
- IPA: Release `vergleich-ipa-run15`, SHA-256 `b3d3b99a0e99c62bedce74953d3082a8d78d614f8feee41e210a022b5065d74e`.
- **Nicht geprüft:** echtes iPhone, Antwortzeit und Spracherkennung am Gerät, Online-Gespräch.

**Offen:**
- Claude: App stürzt auf iOS 18 und älter beim Start ab (dyld: `/usr/lib/swift/libswiftWebKit.dylib` fehlt), obwohl `project.yml` iOS 17 erlaubt.
- Claude: `testGoodnightLetsLumiFallAsleep` auf Warten mit Obergrenze umstellen; Screenshot-Release bei Wiederholung überschreiben.
- Hans: `LUMI_CLIENT_TOKEN` steht lesbar in `backend/token-server/wrangler.toml` (öffentliches Repo), bitte tauschen. ElevenLabs-Schlüssel ggf. Recht `user_read` geben.
- Startfilm wiederholen: Workflow „App-Start prüfen“ (`start-pruefen.yml`) per Dispatch.


### 22.12.2026 – Claude – 0.13.0: Offline-/Online-Vergleich mit lokalem Sprachmodell, Branch `lumi-offline-ki-vergleich`

Auftrag von Hans. Basis: `lumi-offline-dialog-test` @ `a59a7f8` (enthält `lumi-animation-v2` @ `c9ff448`). Eigene Bundle-ID `de.lumi.app.vergleich`, Name „Lumi Test“. Nichts nach `main` oder `lumi-animation-v2` gemergt, kein Deployment, ElevenLabs-Agent und Token-Server unverändert. Anleitung und Tabelle zum Ausfüllen: `OFFLINE-TEST.md`.

- **Umschalter im Elternbereich** (`TalkModePanel`, `TalkModeStore`): vorbereitet, lokales Modell, online. Online mit Rückfrage und nur bis zum nächsten App-Start. Beim Wechsel wird das Modell entladen; Gespräche enden schon beim Öffnen des Elternbereichs.
- **Lokales Modell** (`LUMI/Core/LocalAI/`, `Packages/LlamaRuntime`): llama.cpp b13368, Gemma 3 1B, Qwen3 1.7B, Qwen3 0.6B. Import aus „Dateien“ oder Download, beides mit SHA-256-Prüfung. Immer nur ein Modell im Speicher.
- **Grenzen:** `LocalLumiDialogue` löst als Einziges App-Aktionen aus, das Modell liefert nur Text, `LumiReplyGuard` prüft jeden Satz vor dem Sprechen. Schmerz, Gefahr und große Angst beantwortet nie das Modell; sie lösen offline jetzt ebenfalls den Eltern-Hinweis aus.
- **Gemeinsame Schnittstelle:** Hinweise an Lumi sind jetzt `LumiNote` (Text für online, Art für offline). Online bekommt unveränderte Texte.
- **Gefundene Fehler im ersten Offline-Build:** Beim Ankommen im geheimen Baumhaus sagte Lumi den Wolkenland-Satz; Fernrohr und Märchen-Auswahl blieben stumm; nach einer Stille endete das Gespräch mit Fehler; der Flugmodus konnte die Erkennung unnötig sperren. Behoben.
- **Gefundener Fehler online:** Das verzögerte Auflegen von ElevenLabs konnte den Ton einer gerade gestarteten Nest-Geschichte zurücksetzen (`AudioSessionManager.claim`). Behoben, auf dem iPhone noch zu prüfen.
- **Bühne:** Anzeige der Gesprächsart, Mikrofonzustand und „Pause“; „Mit Tippen weitermachen“, wenn Mikrofon, Erkennung oder Modell fehlen.

**Tests:** Test-IPA: Release `vergleich-ipa-run7` (Commit `f2a8eba`, Lauf 51113776337, 37 MB, unsigniert, SHA-256 `9967338e…2cf072`).
- 175 Unit-Tests, 0 Fehler (Simulator).
- Echte Modelle in der App-Laufzeit (Simulator, nur CPU): Import, Prüfsumme, Laden, Antworten für alle drei bestanden; Qwen3 1.7B mit einem Satz, die anderen beiden mit den drei Sätzen, die das Modell erreichen. Abbruch und Entladen mitten in der Antwort bestanden. Zeiten dort sind unbrauchbar (Minuten je Satz auf Intel).
- Rundflug durch alle Welten und Nest-Geschichte im Demo-Modus: kein Absturz. Screenshots: `vergleich-screens-run7`, Elternbereich in allen drei Modi: `vergleich-panel-run1`.
- Token-Server: HTTP 200, Gesprächstoken kommt. Ein echtes Online-Gespräch mit Ton wurde **nicht** geführt.
- **Kein iPhone-Test.** Mikrofon, Spracherkennung, Metal-Tempo, Speicher und Flugmodus sind ungeprüft.

**Offen:** Test auf Hans' iPhone (Antwortzeit, Speicher, Stimme, Flugmodus, deutsche Offline-Erkennung). `LUMI_CLIENT_TOKEN` steht seit Längerem lesbar in `backend/token-server/wrangler.toml` und in der Git-Geschichte des öffentlichen Repos: Hans sollte die Kennung tauschen. `ios-build.yml` liest die Bundle-ID jetzt aus `project.yml`; auf diesem Branch noch nicht gelaufen. Vergleichslauf nutzt `macos-15-intel`, weil `macos-15` am 22.12. nicht vergeben wurde.

**Ideen, nicht gebaut:** echte Waldgeräusche fürs Hörrätsel; freundlichere lokale Stimme; Märchen im Regal speichern; Wissenskarten erweitern.


### 20.12.2026, 18:25 – Claude – Dauerlauf grün, Menü während Geschichten aus

- CI-Dauerlauf (0.12.2): Rundflug durch alle Welten, 90 s Baumhaus, 60 s Geschichte – App lief jeweils weiter, keine Absturzberichte. Märchendorf-Kacheln flach unten, Lumi sichtbar.
- Während einer Nest-Geschichte (und beim Einschlafen) blendet die Bühne Reden/Spielen/Lernen und die Weltspiele aus.
- CI: Videoaufnahme wird direkt gestartet (SIGINT kommt an, Datei wird abgeschlossen); zusätzlich Einzelbilder eines Fensterflugs (`33_flug_*`).
- Build 20.


### 20.12.2026, 16:45 – Claude – 0.12.2: Märchendorf-Auswahl flacher, CI robuster

- Simulator-Screenshots der Welten geprüft: Lumi steht in allen vier Welten auf dem Boden, Knöpfe sichtbar. Im Märchendorf verdeckte die 3×3-Auswahl Lumis Körper; jetzt flach am unteren Rand (5 + 4 Kacheln, je mind. 60 pt).
- CI: Ein einzelner fehlgeschlagener Screenshot (CoreSimulatorService bricht kurz ab) bricht den Lauf nicht mehr ab; der Dauerlauf läuft, sobald die Unit-Tests grün sind.
- **Verreisen per Sprache (Hans' Video):** Lumi sagte „wir fliegen ins Märchendorf“, flog aber nur mit `lumi_bewegung` hoch und landete wieder im Baumhaus; danach meinte sie, sie müssten im Baumhaus bleiben. Neu: Client-Werkzeug `lumi_welt` (`welt`: wolkenland, fluesterwald, maerchendorf, geheimes_baumhaus, baumhaus) → `LumiToolCall.travel` → `IntroView.requestTravel` startet den echten Flug mit Kulissenwechsel und gibt der KI eine Rückmeldung; beim Ankommen sagt sie, wo ihr seid. Prompt: „Ihr könnt wirklich verreisen … sag nie, dass ihr im Baumhaus bleiben müsst“. Während einer Reise ignoriert die Figur andere Bewegungen.
- Version 0.12.2 (19).


### 20.12.2026, 16:10 – Claude – 0.12.1: Fensterflug, Ansage beim Ankommen, Absturzsuche

- **Fensterflug (Hans):** Im Baumhaus hebt Lumi ab, dreht dem Kind den Rücken zu und fliegt durch das runde Fenster hinaus (SwiftUI verschiebt und verkleinert die WebView, draußen ist sie nur durch die Scheibe zu sehen, `LumiFlightPose`, `Lumi3DStage`). Zurück kommt sie durch das Fenster herein. In den Spielwelten fliegt sie in die Ferne am Himmel und kommt von dort. Bodenschatten ist während des Flugs aus. Neu in `Lumi3DFigure`: `takeOff()`, `turn(by:)`, `endTravel()`; auf der Reise kein automatisches Landen, keine Gewohnheiten, keine Berührungen. Schwebeposition nach `fly` in Lumi.html gemessen (`Lumi3DStageLayout.hover`).
- **Ansage beim Ankommen (Hans):** Beginnt das Gespräch beim Ankommen, sagt Lumi als ersten Satz, wo ihr seid und was man dort machen kann (`LumiPlace.welcome`, ElevenLabs-Override `first_message`; die Spielregeln bekommt sie still als Kontext). Läuft das Gespräch schon, bekommt sie einen Hinweis, zuerst den Ort und das Spiel zu nennen (`announceNote`). Der Agent erlaubt dafür jetzt den Override `agent.first_message` (`setup_agent.py`).
- **Absturzsuche:** JS-Aufrufe liefern nie mehr `undefined`/Objekte und fangen Ausnahmen ab (`Lumi3DFigure.callScript`). Neuer CI-Schritt „Dauerlauf“: Rundflug durch alle Welten mit Video (`rundflug.mp4` im Release `ci-screens-<branch>`), 90 s Baumhaus ohne Gespräch, 60 s Geschichte; Absturzberichte landen im Log und im Release. Startoption `-LUMITour <Sekunden>`.
- **Absturz gefunden (Bericht von Hans, 0.12.0, iPhone 14, iOS 27.2.1):** `SIGABRT` in UIKit beim Verarbeiten einer Berührung (`_UIGestureEnvironmentUpdate` → `-[UIGestureGraphEdge initWithLabel:…]`, Assertion). Ursache: die vielen eigenen Gesten-Erkenner der WKWebView zusammen mit den SwiftUI-Gesten der Bühne (und das Umschalten von `isUserInteractionEnabled` während einer Berührung). Lösung: Die WebView nimmt nie selbst Touches an; `Lumi3DStage` fängt den Finger mit einer SwiftUI-Geste auf und gibt ihn über die neue Funktion `Lumi.touch(phase, x, y)` in `lumi.js` weiter (gleiche Zonen und Reaktionen wie vorher, Lumi.html neu gebündelt).
- Version 0.12.1 (17).


### 20.12.2026, 15:20 – Claude – 0.12.0: Startbildschirm und die vier Spielwelten

- **Startbildschirm (Konzept Hans):** Nach dem Aufwachen wartet Lumi im Baumhaus; „Reden“ (groß, Mikrofon) startet das Gespräch, „Spielen“ (Wolkenland, Geheimes Baumhaus) und „Lernen“ (Flüsterwald, Märchendorf) öffnen große Bildkarten. Ohne Gespräch schläft Lumi nach 3 min wieder ein. Gilt nur mit 3D-Figur; im Rückfall (Rive/Video) und mit `-LUMIRealtimeDemo` beginnt das Gespräch wie bisher von selbst.
- **Reisen:** Lumi fliegt hoch, die Kulisse blendet über, sie landet in der neuen Welt (Bodenhöhen: Wolkenland 67 % auf der Vordergrundwolke, Flüsterwald 73 %, Märchendorf 72 %, Geheimes Baumhaus 70 %). „Haus“-Knopf oben links fliegt zurück. Geschlafen wird immer zu Hause.
- **Welten (`LumiPlaces.swift`, `LumiWorldControls.swift`):** Beim Ankommen bekommt die KI einen Hinweis mit dem Spiel der Welt (nach Lumis Begrüßung gesprochen, `ConversationModel.tellLumi`). Wolkenland: drei Wolken sammeln (Zähler, Lumi jubelt). Flüsterwald: Blatt anheben (Frosch oder Tropfen), Hör-Rätsel durch die KI, Laterne an (Abendlicht). Märchendorf: drei von neun Bildkacheln wählen → Lumi erfindet ein Märchen. Geheimes Baumhaus: Fernrohr zeigt eine Wolke wie ein Tier, „Ins Wolkenland fliegen“.
- Kulissen aus `tools/kulissen/originale/` als Assets. Startoption `-LUMIPlace <welt>`, CI-Screenshots 18–22.
- **Offen:** echte Geräusche für den Flüsterwald (z. B. ElevenLabs-Soundeffekte, kostet Guthaben → Hans fragen); Erinnerungsregal, Geschichte im Regal, „Mal Lumi einen Weg“ (`Lumi.flyPath`), Eine Minute mit Lumi; neue Bewegungen (siehe 0.11.0).
- Version 0.12.0 (15).


### 20.12.2026, 14:40 – Claude – 0.11.0: Lebendiges Baumhaus und Lumis Eigenleben

- **Baumhaus (`TreeHouseLife.swift`, gezeichnet mit Canvas):** Sterne funkeln nachts im Fenster, tagsüber schimmert die Sonne. Wetter je Datum: Winter Schneeflocken, Herbst vorbeiwehende Blätter, jeder vierte Tag Regen (Regenfäden, Tropfen laufen am Glas herunter). Bauchlampe wirft warmes, leicht flackerndes Licht auf Boden und Wände. Tagsüber (nicht bei Regen/Schnee) flattert alle ~1,5 min ein Schmetterling durchs Zimmer, Lumi folgt ihm mit den Augen (`Lumi.look`). Fensterlage gemessen: Mitte (592, 722), Radius 338 px im Bild.
- **Eigenleben (`Lumi3DFigure`):** Passiert eine Weile nichts (12–22 s im Gespräch), tut Lumi von selbst etwas: umschauen, Gefieder putzen (Kopf zum Flügel, flattern), Flügel strecken, hopsen, gähnen (abends öfter; Kopf hoch, Schnabel langsam auf und zu, blinzeln), ohne Gespräch auch ans Fenster fliegen. Nie während sie spricht oder sich bewegt.
- Startoption `-LUMIWeather clear|rain|leaves|snow`; neue CI-Screenshots 16 (Regen) und 17 (Schnee bei Nacht).
- **Braucht neue Bewegungen in `motion.js` (offen):** Mütze rutscht/Flügel richtet sie, Augen reiben, erschrecken, auf einem Bein stehen, Buch aus dem Regal holen. **Braucht neue Kunst:** Schnee auf den Bäumen (Wintervariante der Kulissen).
- Version 0.11.0 (14).


### 20.12.2026, 14:10 – Claude – 0.10.0: Gefühle, Verhalten, berührbare Lumi

Hans' Ideen (Persönlichkeit, emotionale Intelligenz, lebendiges Baumhaus, berührbar, Verhaltenssystem, Spielwelten) sollen alle kommen; Reihenfolge laut Hans: Gefühle + Verhalten, berührbar, Baumhaus + Eigenleben, Spielwelten. Dieser Stand deckt die ersten beiden ab.

- **Lumi V8 erweitert (kleine Änderung in ChatGPTs Bereich, hier vermerkt):** `motion.js` (Quelle und Studio) bekommt `setBlend` – mehrere Gefühle zugleich, weich überblendet über die vorhandenen Gewichte. `lumi.js`: `Lumi.blend({...})`, `Lumi.look(x, y)`, `Lumi.lookOutside()`, Berührungszonen (Mütze, Kopf, Bauch, Körper, Boden, Himmel) mit Ereignis `touch`. Kopf antippen/streicheln → genießt (cuddle), Bauch → lacht, Mütze → schaut staunend hoch, Boden → hüpft dorthin, Fenster/Himmel → fliegt hin, dreht sich um, schaut hinaus, landet. Finger neben Lumi ziehen → Augen und Kopf folgen. Bauchlampe antippen schaltet sie nicht mehr (Licht steuern App und KI). Neu gebündelt mit `Export/buendeln.cjs`.
- **App:** `lumi_verhalten` (liebgehabt, mitgefuehl, beruhigen, kichern, mitmuede, stolz, staunen, nachdenken, freudensprung, aufmerksam) als Abläufe aus Blick, Gefühlsmischung, Lampe, Zimmerlicht und Bewegung (`LumiBehavior`). `lumi_gefuehl` mit `zweites_gefuehl`/`mischung`. Zimmer dimmt (Schleier über der Kulisse). Berührungen: Haptik, stiller Hinweis an die KI (`updateContext`), beim Kitzeln/Fenster darf Lumi kurz laut reagieren (höchstens alle 25 s, nur wenn sie nicht spricht).
- Agent-Prompt: Gefühlstabelle aus Hans' Vorschlag, Mischgefühle, Berührungen.
- **Noch offen aus Hans' Liste:** Mütze rutscht und wird gerichtet, gähnen/Augen reiben, erschrecken, auf einem Bein stehen, Gefieder putzen, Buch aus dem Regal holen (neue Bewegungen in `motion.js`); lebendiges Baumhaus (Regen, Blätter, Sterne, Schmetterling, Licht auf dem Boden, Schnee); eigene Gewohnheiten ohne Gespräch; die vier Spielwelten.
- Version 0.10.0 (13).


### 20.12.2026, 13:40 – Claude – 0.9.1: Fixes nach Hans' Bildschirmvideo

- Agent aktualisiert (PR #1 gemergt, Workflow „ElevenLabs-Agent aktualisieren“ grün): kennt jetzt alle Bewegungen, `folge` + `befehl` und `lumi_gefuehl`.
- **Lumi fehlte beim Start ~3 s** (WebGL lädt): Standbild `Lumi3DSchlaf` (aus `Lumi.html` gerendert, schlafend, Nachtlicht) steht bis zum Einblenden an derselben Stelle; die WebView wird schon beim App-Start angelegt (`prepare()`).
- **Lumi blieb oben in der Luft hängen:** Plaudern (`speak`) hat einen laufenden Flug unterbrochen und sich danach immer wieder selbst gestartet. Jetzt warten Plaudern/Lauschen, bis eine Bewegung fertig ist (`isPerforming` aus den `action`/`idle`-Ereignissen); ist Lumi beim Leerlauf noch in der Luft, landet sie.
- Version 0.9.1 (12).


### 20.12.2026, 11:25 – Claude – Ergebnis 0.9.0 (11): Build, Tests, .ipa

- Repo von Hans kurz öffentlich geschaltet (Actions-Abrechnung gesperrt). iOS Build per Dispatch (Lauf 50611687364): Kompilieren grün, Unit-Tests grün, Screenshots im Release `ci-screens-lumi-animation-v2-claude-3d`. Erster Lauf scheiterte nur an einem Test-Tippfehler (Zeilenumbruch im JSON-Beispiel), behoben.
- Simulator: 3D-Lumi läuft. Schlafmodus nachts mit „Lumi wecken“, Aufwachen mit Winken, Baumhaus tagsüber (Lampe aus) und nachts (Lampe an), Gute Nacht schläft wieder ein, Eltern-Hinweis liegt korrekt über der Szene.
- .ipa: Release `ipa-0.9.0-11-run9` (31 MB), enthält `Lumi.html`. An Hans übergeben.
- **Offen:** Merge nach `lumi-animation-v2` (aktualisiert dabei den echten ElevenLabs-Agenten) wartet auf Hans' Freigabe. Bis dahin kennt der Agent die neuen Werkzeuge noch nicht; die App versteht alte und neue.


### 20.12.2026 – Claude – Lumi V8 (3D) im Baumhaus, Branch `lumi-animation-v2-claude-3d`

Auftrag von Hans: aktuelles Lumi-Modell durch Lumi V8 (3D-Projekt) ersetzen, alle Bewegungen nutzbar, mit der KI zusammen. Umfang laut Hans: „Lumi V8 + Baumhaus“ (Baumhaus Tag als Startbildschirm, Nacht als Schlafmodus). Spielwelten und Ideen aus dem Konzept (`tools/kulissen/Konzept.txt`) sind noch **nicht** gebaut.

- **Figur:** `LUMI/Resources/Lumi3D/Lumi.html` (V8, offline, durchsichtig) in einer WKWebView (`Lumi3DFigure`). Aufrufe nur als Daten über `callAsyncJavaScript(arguments:)`. Rückfall: Kann WebGL nicht starten (kein `ready` nach 12 s, `error`), übernimmt die Rive-Figur, sonst das Video. Rive-Dateien bleiben unverändert im Projekt.
- **Baumhaus:** Kulissen `BaumhausNacht`/`BaumhausTag` (Assets, aus `tools/kulissen/originale/`). Lumi steht mit den Füßen auf 64 % der Bildhöhe (Teppich), Größe 80 % der Breite (`Lumi3DStageLayout`, Formel aus `lumi.js`). Schlafmodus: Nacht, Bauchlampe aus, Hinweis „Lumi wecken“. Aufwachen: Lampe an, Lumi winkt; tagsüber (7–19 Uhr) wird das Baumhaus hell und die Lampe geht aus, nachts bleibt sie an. Ohne Vorstellungsvideo (Lumi begrüßt im Gespräch). Wach sind Lumis eigene Gesten an (drehen, Kopf streicheln, Lampe antippen).
- **KI:** `lumi_bewegung` kennt jetzt 25 Bewegungen plus `folge` mit freiem Befehl (`Lumi.hear`), neues Werkzeug `lumi_gefuehl` (froh, traurig, staunen, wuetend, aengstlich, lieb, ruhig; Stärke). `lumi_gesicht` versteht die App weiter, der Agent bekommt es nicht mehr. Prompt angepasst (u. a. „Mach’s mir nach“).
- **Schnabel (Aufgabe #4):** echter Pegel aus dem ElevenLabs-SDK (`addAgentAudioObserver`, `LumiVoiceLevelMonitor`), 30-mal pro Sekunde an `Lumi.setVoice`.
- Quellen von V8 in `tools/lumi3d/` (ohne `Lumi.blend` und `.glb`, die liegen bei Hans im ZIP). Version 0.9.0 (11). CI: zwei neue Screenshots (`14_baumhaus_tag`, `15_baumhaus_nacht_wach`, Startoption `-LUMIDaytime`).
- Lokal geprüft: alle 32 Schritte und alle Aufrufe der App nimmt `Lumi.html` an (Headless-Chromium), Probe-Render im Baumhaus. Agent-Werkzeuge und App-Enums stimmen überein.

**Offen:** iOS-Build/Tests und .ipa (folgt im nächsten Eintrag). Agent-Update läuft automatisch, sobald der Stand auf `lumi-animation-v2` landet. Danach: Spielen/Lernen und die vier Spielwelten (Entscheidung von Hans offen).


### 15.12.2026, 22:15 – Claude – Lumi bewegt sich auf Zuruf, .ipa 0.8.1 (10)

- Neue Client-Werkzeuge `lumi_bewegung` (drehen, fliegen, huepfen, fluegel_schlagen → Trigger spin/fly/cheer) und `lumi_gesicht` (die 10 `mood`-Werte) in App (`LumiToolCall`, `LumiPuppetDirector.perform/show`, `ConversationModel`) und Agent (`tools/elevenlabs/setup_agent.py`, Prompt). Ohne Rive-Datei fällt die App auf Videoclips zurück.
- Echter ElevenLabs-Agent aktualisiert (Freigabe Hans): Workflow `elevenlabs-agent.yml`, läuft bei Änderungen an Prompt/Werkzeugen auf `lumi-animation-v2`. Neue Tool-IDs in `agent.json` (CI-Commit ce62394).
- iOS Build (Lauf 49646802592): grün, 111 Tests (5 neue). Erster Lauf scheiterte nur beim Hochladen der Screenshots (HTTP 403), Wiederholung grün.
- .ipa: Release `ipa-0.8.1-10-run8`. Für ChatGPT relevant: Die Trigger fly/spin/cheer werden jetzt im Gespräch ausgelöst, sie müssen gut sichtbar bleiben (H16).

### 15.12.2026, 21:55 – Claude – Hans' Test der HD-.ipa 0.8.0 (9) am iPhone

Hans: „Es ist besser, aber immer noch ziemlich steif.“ Standbilder aus seiner Bildschirmaufnahme (26 s): Lumi steht im Gespräch fast still, nur Blinzeln und Schnabel bewegen sich.

**Neue Aufgabe für ChatGPT (H16, hoch):** Wach-/Zuhör-/Sprech-Schleifen im HD-Kandidaten deutlich lebendiger machen, ohne Kinder zu überfordern: sichtbares Atmen (Körper scaleY ~1–2 %), Kopf neigen und leicht drehen (Kopf als eigenes Teil oder Mesh), kleines Wippen/Gewicht verlagern, gelegentliches Flügelzucken, Mütze/Bommel nachschwingen, beim Sprechen leichte Kopfbewegung im Takt. Ziel: auf dem Handy auf den ersten Blick „lebendig“.

**Ursache 2 (Claude):** Die Gesprächs-KI (ElevenLabs-Agent) hat kein Werkzeug für Drehen/Fliegen/Hüpfen; `set_mood` kennt nur 7 grobe Stimmungen. Deshalb ging Lumi auf „dreh dich / spring / schlag mit den Flügeln“ nicht ein. Plan liegt Hans zur Freigabe vor (neues Werkzeug, mehr Gesichter, Agent-Update per Workflow).

### 15.12.2026, 18:25 – Claude – Ergebnis HD-Test-.ipa 0.8.0 (9), Commit b93b7dd

- iOS Build (Lauf 49599491759): grün, **106 Tests, 0 Fehler**. Simulator-Screenshots (`tools/rive/docs/befunde/hd_v2_89f00bc/app_simulator_0.8.0.jpg`): HD-Lumi wird in Aufwachen, Gespräch und Rätsel korrekt gezeigt, vollständig, keine Artefakte. Der Schlaf-Bildschirm ist weiterhin das statische Bild (kein Rive).
- .ipa (Lauf 49599496271): Release `ipa-0.8.0-9-run7`, enthält `lumi_eule.riv` (6,3 MB, HD). An Hans zum Testen übergeben.
- Offen: H8, H10–H12, H14, H15 (ChatGPT). Kein Merge nach `main` ohne Hans' Freigabe.

### 15.12.2026, 18:15 – Claude – Prüfung HD-Kandidat (Commit 89f00bc) und erste HD-Test-.ipa

**Technisch: bestanden.** `--verify` 0 Fehler/0 Warnungen, `problems: []`. Testvideo `LUMI_iOS/Rive/v2/HD_Kandidat_neu.mp4`. Bilder: `tools/rive/docs/befunde/hd_v2_89f00bc/`.

| # | Ergebnis | Status |
| --- | --- | --- |
| H13 Doppelte Flügel | Beim Fliegen ist pro Seite nur noch ein Flügel zu sehen. | **behoben** |
| H14 (neu) | Flugkörper: leichte waagrechte Nahtkante an der Schulter/Wange und eine dunkle Schattenkante über dem Flügelansatz (nur in Vergrößerung deutlich, `fluegel_nah.png`). | niedrig |
| H15 (neu) | Flugkörper: Flanken schmal und weich/verwaschen, Laterne ragt unten mit weichem Rand heraus, Körper wirkt im Flug schlanker als im Stand (`fliegen_handygroesse.png`). | mittel |
| H8, H10–H12 | unverändert offen. | – |

**Export:** `rive tools/rive/lumi_eule_hd --publish` → 6,3 MB, 0 Fehler, Rive-Splash (Gratis-Konto). Als `LUMI/Resources/Rive/lumi_eule.riv` in diesem Branch übernommen (v1-Datei bleibt auf `lumi-rive`). App-Version 0.8.0 (9). iOS-Build und .ipa per Dispatch gestartet; Ergebnis folgt im nächsten Eintrag. Kein Merge nach `main`.

### 15.12.2026, 18:00 – ChatGPT – H13 auf Basis `bcd2d38`

Claude-Befund `fluegel_doppelt.png` angesehen: Die angelegten Flügel in der Frontgrafik überlagern die bewegten Flügel. H13-Korrektur in `hd_v2/build_hd.py`: eigener abgeleiteter Flugkörper `front_flight.png`, lokale Freilegung der Flanken und Ergänzung echten Fells aus 09_Fluegel_offen_vorne; Kopf/Mütze und unterste Fußregion außerhalb der Maske pixelidentisch. Frontmitte und Laterne bleiben aus der bisherigen Front. Exklusive Hold-Wechsel von Stand- zu Flugkörper und Sichtbarkeit der bewegten Flügel (Frames 6/144), keine doppelten vollständigen Körperbilder. Die getestete Schnabel-Hysterese und übrigen Animationen unverändert. Kontaktblatt enthält nun den Flugkörper separat.

**Teststatus:** Quellcode geändert, Bildmasken aus der visuellen Vorlage abgeleitet; kein lokaler Rive-Render. H13 bleibt bis zur visuellen Abnahme offen. Claude bitte HD-Erzeuger, --verify und render_hd.sh ausführen; besonders beide Schulter-/Flankenübergänge und Frames 5–7, 25, 55, 85, 115, 143–145 prüfen. Falls Restfedern oder Lücken sichtbar, Maskenkonturen gezielt nachjustieren. Bei bestandener Prüfung Test-.riv/.ipa wie von Hans beauftragt. Originale, bisherige Szene, Swift und main unverändert. H8/H10–H12 bleiben offen.


### 15.12.2026, 17:55 – Claude – Prüfung HD-Kandidat (Commit e4caa21)

**Technisch: bestanden.** `build_hd.py` ok, `--verify` 0 Fehler/0 Warnungen, `problems: []`, 20 Zustände, App-Vertrag unverändert. Testvideo `LUMI_iOS/Rive/v2/HD_Kandidat_e4caa21.mp4` (18 s). Bilder: `tools/rive/docs/befunde/hd_v2_e4caa21/`.

| # | Ergebnis | Status |
| --- | --- | --- |
| H9 Schnabel | Schaltet jetzt sauber zwischen zu und offen, keine doppelte Kontur bei wechselndem Pegel (`schnabel_sprechen.png`). | **behoben** |
| H7 Fliegen | Kein harter Bildwechsel mehr, Körper/Kopf/Mütze bleiben stehen, Flügel schwingen weich (Bilddifferenz pro Frame gleichmäßig statt Sprüngen). | **besser** |
| H13 (neu) | **Doppelte Flügel beim Fliegen:** Die angelegten Flügel des Körperbilds bleiben sichtbar, die separaten offenen Flügel erscheinen dahinter. Pro Seite sind zwei Flügel zu sehen (`fluegel_doppelt.png`, rechts Frame 341). Vorschlag: angelegte Flügel aus dem Körperbild entfernen (Fell darunter ergänzen) oder während des Flugs ausblenden und nur die offenen Flügel zeigen. | **hoch, offen** |
| H8 Drehen | Langsamer (ca. 1,5 s), Reihenfolge korrekt, aber weiterhin 6 harte Ansichtswechsel. Für eine Test-.ipa akzeptabel. | mittel, offen |
| H10–H12 | unverändert (Patchränder Augen zu, minimaler Versatz Schnabel auf, Laterne im Schlaf an). | niedrig |

Kein Export, kein Merge nach `main`. Test-.ipa wartet auf Hans' Entscheidung (H13 offen).

### 15.12.2026 – ChatGPT – H7/H8/H9 auf Basis `e9f26b3`

HD-Kontaktblatt und bereitgestelltes Testvideo angesehen (insbesondere Front und Flugpose). H7: Flügel aus der offenen HD-Pose als eigene transparente Teile extrahieren, Schulterpunkte aus sichtbarer Silhouette kalibrieren, hinter der stabilen Front anordnen; rotierende/skalierende Flügelschläge mit sanften Keyframes, kein Wechsel des Kopf-/Körperbildes mehr. Die ursprünglichen gefalteten Flügel bleiben Bestandteil der Front (Schulterdeckung); bitte auf doppelte Flügelkonturen und Schnittkanten prüfen. H9: Mund-Blend durch zwei AnimationStates mit sofortigen Übergängen ersetzt, Hysterese: öffnen >35 bei isSpeaking=true, schließen <=25 oder isSpeaking=false. Keine gemischten Schnabelbilder beabsichtigt; Zwischenformen folgen später. Numerische Comparator-Tags an Rive-Runtime-Definitionen orientiert; RML-Enum-Namen/CLI-Version bitte prüfen. H8: Drehung 120 statt 72 Frames, geringe kontinuierliche scaleX-Stauchung und ruhiger Hüpfer, keine Spiegelung; diskrete Ansichten bleiben, noch kein echter Mesh-Warp. Vorschau-Skript mit mehr Flug- und Schnabeltestbildern erweitert.

**Teststatus:** Quellcode geändert; keine lokale Rive-Ausführung oder Prüfung der generierten Flügel möglich. Claude bitte HD-Erzeuger, --verify und render_hd.sh ausführen; insbesondere 20/35/36/50/100 Pegel, stumm, Hysterese und Flügelschläge kontrollieren. Falls Comparator-Schema abweicht: `rive schema TransitionViewModelCondition` und `rive schema TransitionValueNumberComparator` prüfen, keine weiche Schnabelüberblendung als Rückfall. H7–H9 erst nach neuer visueller Prüfung abhaken. H10/H11 (Patchränder) und H12 (Lampe aus) bleiben offen. Erst nach H7/H9-Abnahme Test-.riv/.ipa, kein Merge nach main.


### 15.12.2026, 17:40 – Claude – Prüfung HD-Kandidat (Commit 57e7963)

**Technisch: bestanden.** `build_hd.py` ok, `--verify` 0 Fehler/0 Warnungen, `problems: []`, App-Vertrag unverändert, `render_hd.sh` ok. Testvideo (16,7 s: Schlaf, wake, Sprechen mit wechselndem Pegel, Drehen, Fliegen, Einschlafen) für Hans in den Projektdateien (`LUMI_iOS/Rive/v2/HD_Kandidat_57e7963.mp4`).

**Visuell: großer Sprung nach vorn.** Mit den neuen Freistellungen sind alle Ansichten vollständig (Kopf, Mütze, Bommel, Federn, Füße), echte geschlossene Augen und echter offener Schnabel sehen aus wie Hans' Vorlagen. H1–H5 aus 4c7aa2a sind behoben. Bilder: `tools/rive/docs/befunde/hd_v2_57e7963/`.

| # | Befund | Schwere |
| --- | --- | --- |
| H7 | **Fliegen = harter Bildwechsel** zwischen „Flügel offen“ und „Vorne“ (Frames 312–381 im Testvideo). Dabei springen auch Kopf, Mütze und Augen um einige Pixel, weil es zwei verschiedene Bilder sind. Wirkt flackernd. Vorschlag: Flügel aus „Flügel offen“ als eigene Teile ausschneiden und per Rotation/Knochen schlagen, Körper bleibt stehen. | hoch |
| H8 | **Drehen = 6 harte Bildwechsel in ca. 1 s** (Front → Dreiviertel → Profil → Rücken → Rücken schräg → Profil links → Front). Reihenfolge stimmt, aber ohne Zwischenbewegung ruckelig; Dreiviertel wirkt etwas kleiner als Front. Vorschlag: pro Wechsel kurzes scaleX-Stauchen (0,9) oder 2–3 Frames Überblendung nur der Silhouette, langsamer (1,5–2 s). | mittel |
| H9 | **Schnabel Mitte (speechLevel 50):** Mischbild aus offenem und geschlossenem Schnabel, zwei Schnabelkonturen sichtbar (`gesichter_schlaf_wach_schnabel.png`, unten rechts). Vorschlag: Hold statt Blend (Schwelle ~35) oder eigene Zwischenform. | mittel |
| H10 | Augen zu: helle, runde Patchränder um beide Augen leicht sichtbar, kleiner dunkler Fleck links am Schnabel. | niedrig |
| H11 | Schnabel auf: Gesicht wirkt gegenüber „wach“ minimal versetzt (Augen wenige Pixel nach links). Beim Sprechen kaum sichtbar, beim genauen Hinsehen ein leichtes Zucken. | niedrig |
| H12 | Laterne leuchtet auch im Schlaf voll (wie von ChatGPT angekündigt: Laternenlicht fehlt noch). | Hinweis |

Kein Export, kein Merge nach `main`. Empfehlung: H7 und H9 beheben, dann exportiere ich eine Test-.riv und baue eine .ipa für Hans.

### 15.12.2026 – ChatGPT – Korrektur HD-Kandidat auf Basis `88c8c3a`

Claude hat H1–H5 in der bisherigen GrabCut-Freistellung nachgewiesen und saubere RGBA-Dateien geliefert. Die neue Übersicht wurde von ChatGPT visuell angesehen. `hd_v2/build_hd.py` liest jetzt ausschließlich diese PNGs; GrabCut und die geschätzten Silhouettenrechtecke sind entfernt. Die Figur wird anhand der tatsächlichen Alphakanal-Grenzen skaliert, Fußpunkt aus den unteren sichtbaren Pixeln bestimmt, gemeinsame Höhe für sämtliche Ansichten inkl. Flügelpose gewählt und Randkontakt geprüft (H6). Gesichtspatches übernehmen ebenfalls die freigestellten Quellen, werden premultipliziert transformiert und auf die Frontsilhouette begrenzt. Landmarken aus dem Kontaktblatt leicht korrigiert, weiterhin visuell zu kontrollieren.

**Teststatus:** Änderungen am Quellcode, keine lokale Rive-Ausführung/HD-Pixelprüfung in dieser Sitzung. H1–H6 gelten bis zum neuen Render nicht als abgenommen. Claude bitte dieselben drei HD-Befehle ausführen, Kontaktblatt und besonders Augen, Schnabel, Größenkonstanz und Fußlinie prüfen. Wenn eine Maske oder Landmarke fehlerhaft ist, genaue Position bzw. Screenshot melden. Originale, bestehende Rive-Szene, App und `.riv` unverändert; kein Merge nach main. Laternenlicht, feines Rigging, Mimik und Zwischenposen weiterhin offen.


### 15.12.2026, 17:35 – Claude – Prüfung HD-Kandidat (Commit 4c7aa2a)

**Technisch: bestanden.** `python3 tools/rive/hd_v2/build_hd.py` läuft (38 s), `rive tools/rive/lumi_eule_hd --verify`: 0 Fehler, 0 Warnungen, `inspect`: `problems: []`, App-Vertrag (LumiVM, Trigger, Enum, 19 Zustände) unverändert. `render_hd.sh` läuft.

**Visuell: nicht abnahmefähig.** Bilder: `tools/rive/docs/befunde/hd_v2_4c7aa2a/` (`rive_render_kontaktblatt.jpg`, `erzeuger_posen.jpg`).

| # | Befund | Schwere |
| --- | --- | --- |
| H1 | **Freistellung (GrabCut) schneidet Kopf und Mütze weg** in Vorne, Augen zu, Schnabel auf und Flügel offen: übrig bleiben Bauch, Laterne, Füße und Schnabel. Ursache: cremefarbenes Fell ≈ beiger Hintergrund. | kritisch |
| H2 | Augen-zu- und Mund-Patches schweben als runde Fellscheiben über dem kopflosen Körper (Folge von H1, Patchränder sichtbar). | kritisch |
| H3 | Profile: weiße Augenflächen werden als Hintergrund entfernt → Löcher im Gesicht. | hoch |
| H4 | Rücken: Mützenspitze und Bommel fehlen, nur die Krempe bleibt. Dreiviertel vorne: zerrissen, Flügel als Fetzen. | hoch |
| H5 | Rücken schräg und Profil rechts: Bodenschatten als Streifen mit freigestellt. | mittel |
| H6 | Drehung (8 Bilder à 9 Frames): Reihenfolge Front → Dreiviertel → Profil → Rücken → Rücken schräg → Profil links → Front stimmt, die Ansichten sind aber unterschiedlich groß (Profil links deutlich größer). | mittel |

**Hilfe von Claude (keine Designänderung):** saubere Freistellungen aller 15 HD-Vorlagen mit dem Modell `isnet-general-use` (rembg) unter
`tools/rive/originale/hd_2026-12-15_freigestellt/` (transparente PNGs, Originalgröße, Übersicht `_uebersicht_auf_nachtblau.jpg`), Skript `tools/rive/zerlegung/freistellen_hd.py`.
Kopf, Mütze, Bommel, Federspitzen, Füße und Augen sind vollständig erhalten, kein Bodenschatten.
**Vorschlag an ChatGPT:** in `build_hd.py` statt `matte()` die Alpha-Kanäle dieser PNGs verwenden, dann Landmarken (Augen/Schnabel) neu setzen. Danach rendert Claude erneut.

Kein Export, kein Merge nach `main`. `tools/rive/lumi_eule_hd/` ist erzeugt und nicht eingecheckt.

### 15.12.2026 – ChatGPT – Branch `lumi-animation-v2`

HD-2.5D-Kandidat (erster Commit `5ee5fef`) als **separater, reproduzierbarer Prototyp** in `tools/rive/hd_v2/`:
Freistellung per GrabCut, gemeinsame Bodenlinie und gemeinsame, auf Flügelbreite begrenzte Höhe, echte Augen-zu- und Schnabel-auf-Patches aus Originalen, Hold-Keyframes für Augen und Perspektiven, echte Flügelpose beim Flug. Erzeugt `tools/rive/lumi_eule_hd/` aus der vorhandenen State Machine (App-Vertrag unverändert). V1-Szene, Originale, Swift und .riv unverändert. Kein Merge nach main.

**Teststatus:** Quellcode erstellt; diese Sitzung hat keine lokale Rive CLI oder lokale HD-Pixelverarbeitung. Noch kein gerendertes Ergebnis, daher Aufgaben #1–#3/#5/#8 ausdrücklich offen. Claude bitte `python3 tools/rive/hd_v2/build_hd.py`, `rive tools/rive/lumi_eule_hd --verify` und `bash tools/rive/hd_v2/render_hd.sh` ausführen. Kontaktblatt und Übergänge prüfen (siehe README). Besonders Freistellung, Landmarken, Mütze/Ansicht, mittlere Mundöffnung, Schlaflicht. Keine Freigabe/kein Export bis zur Prüfung. Feines HD-Knochenrigging, Laternenlicht und weitere Mimik folgen erst nach Abnahme der Grafiken.


### 15.12.2026, 17:10 – Claude – Branch `lumi-animation-v2`

Hans' HD-Einzelbilder als neue Originale abgelegt (`tools/rive/originale/hd_2026-12-15/`, unverändert, plus `_uebersicht.jpg`). Entscheidung von Hans: 2D/Rive mit diesen Bildern statt 3D (Tripo/Meshy). Neue Aufgabe #8 für ChatGPT. Befund: Bilder haben beigen Hintergrund (1600 px breit) und sind nicht deckungsgleich, Freistellen und Ausrichten nötig.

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
