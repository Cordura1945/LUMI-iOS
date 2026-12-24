# Lumi Test 0.18.1: Weihnachten und Spiele

IPA: `Lumi-Test-0.18.1-32-run25.ipa` (Release `vergleich-ipa-run25`)

1. Über die alte „Lumi Test“ installieren. Zwischen 24. und 26. Dezember tragen Lumi und das Baumhaus Weihnachten.
2. Im Baumhaus alles antippen: Geschenke, Strumpf, Baum, Stern, Bücher, Schneemann im Fenster. Findet das Kind die Dinge von allein?
3. Auf der Bank ein Bild antippen: Lumi fliegt in die Welt, dort liegen die Spiele auf der Bank. Das Mikrofon bleibt aus, bis man „Reden“ tippt.
4. Jedes Spiel einmal anfangen und mit dem runden Pfeil oben links wieder aufhören.
5. Klang prüfen (Lautstärke der Geräusche neben Lumis Stimme). Das konnte ich nur rechnerisch prüfen.
6. Auf schwarze Flecken auf Lumi achten (im Simulator gesehen, auf dem iPhone nicht erwartet). Bitte Bildschirmfoto machen.
7. Aufschreiben: Was wurde langweilig, was war zu schwer, wo hat ein Kind vergeblich getippt?

---

# Lumi Test 0.16.0: Verstehen, Startfilm, Name

IPA: Release `vergleich-ipa-run18`

1. Über die alte „Lumi Test“ installieren. Beim ersten Start stellt Lumi sich im Film vor. App ganz schließen und neu öffnen: Jetzt begrüßt sie das Kind mit Namen.
2. Im Kinderprofil steht unter dem Namen, ob Lumi ihn sagen kann.
3. „Reden“, dann frei fragen: „Können wir irgendwo hinfliegen?“, „Können wir in die Märchenwelt?“, „Kannst du hüpfen?“, „Kannst du dein Licht ausmachen?“
4. Aufschreiben, welcher Satz nicht klappt, möglichst wörtlich. Er kommt in `LUMITests/ChildWishTests.swift`.

---

# Lumi Test: offline mit Originalstimme (0.14.3)

**Neu seit 0.13:** Offline spricht Lumi mit Aufnahmen ihrer Originalstimme Mini (gleiche Stimme und gleiches Sprachmodell wie online) und antwortet ohne Rechenpause.

- Alle Sätze stehen im Drehbuch `LUMI/Resources/Stimme/lumi_stimme.json`: 244 Sätze, rund 75 Themen, 10 Rätsel, Märchen aus Bausteinen. Neue Sätze dort ergänzen; der Workflow „Lumis Offline-Stimme aufnehmen“ nimmt nur Fehlendes auf.
- Kosten: Der ElevenLabs-Schlüssel darf das Guthaben nicht lesen (Recht `user_read` fehlt). Ohne dieses Recht nimmt der Workflow nichts Neues auf, außer er wird von Hand mit freigegebener Zeichenzahl gestartet.
- Wartezeit nach dem letzten Wort: 0,8 s, wenn Lumi verstanden hat; 1,3 s sonst; bei abgebrochenen Sätzen („und dann …“) die eingestellte Zuhör-Geduld.
- Grenze: Lumi kann offline nur sagen, was im Drehbuch steht. Kennt sie etwas nicht, hört sie zu, fragt nach oder schlägt etwas vor.
- Milly gibt es offline nicht, nur Mini.
- Das lokale Sprachmodell ist nur noch ein Experiment im Elternbereich (langsam, iPhone-Stimme). Nach dem Update ist automatisch wieder „Lumi offline“ gewählt.

## Test auf dem iPhone

1. `Lumi-Test-0.14.3-26-run15.ipa` (Release `vergleich-ipa-run15`) über die alte „Lumi Test“ installieren.
2. App öffnen: kein weißes Aufblitzen, weicher Übergang. Lumi gleich antippen, während sie noch lädt: Sie soll ohne Sprung aufwachen.
3. Flugmodus an, „Reden“: Klingt sie wie die Online-Lumi? Kommt die Antwort etwa eine Sekunde nach dem letzten Wort?
4. Frei erzählen (Tiere, Kindergarten, Weihnachten), ein Rätsel, „Erzähl einen Witz“, „Flieg in den Flüsterwald“.
5. Aufschreiben, was Lumi falsch verstanden hat oder wo ihr etwas fehlt. Das ergänzt das Drehbuch.

---

# Stand 0.13: Vergleich der drei Modi

Branch `lumi-offline-ki-vergleich`, aufgesetzt auf `lumi-offline-dialog-test` (enthält den 3D-Stand `lumi-animation-v2` @ `c9ff448`).
App **Lumi Test**, Bundle-ID `de.lumi.app.vergleich`. Sie lässt sich neben Lumi (`de.lumi.app`) und Lumi Offline (`de.lumi.app.offlinetest`) installieren.
Unverändert: 3D-Eule, Icon, Kulissen, Fensterflug, ElevenLabs-Agent, Token-Server.

## Was wo läuft

| | Vorbereitet | Lokales Modell | Online |
| --- | --- | --- | --- |
| Spracherkennung | Apple, nur auf dem Gerät | Apple, nur auf dem Gerät | ElevenLabs |
| Freie Antworten | feste Sätze | Gemma 3 1B, Qwen3 1.7B oder Qwen3 0.6B auf dem Gerät (llama.cpp) | ElevenLabs-Agent |
| Stimme | deutsche iPhone-Stimme | deutsche iPhone-Stimme | Mini oder Milly |
| Flug, Laterne, Nest-Geschichte, Gute Nacht | geprüfte Regeln der App | dieselben Regeln, nie das Modell | geprüfte Werkzeugaufrufe |
| Rätsel | fester Satz an Rätseln, im Flüsterwald Hörrätsel in Worten | ebenso | der Agent erfindet sie |

- Umschalten nur im Elternbereich unter „Gesprächsart“. „Online“ muss bestätigt werden und gilt nur bis zum nächsten App-Start.
- Kein Offline-Modus wechselt zu Online. Fehlt etwas, erscheint ein Hinweis mit „Mit Tippen weitermachen“ (ohne Mikrofon).
- Beim Öffnen des Elternbereichs endet jedes Gespräch. Beim Umschalten wird das Modell aus dem Speicher genommen.
- Jeder Satz des Modells wird vor dem Sprechen geprüft (`LumiReplyGuard`). Bleibt nichts übrig, sagt Lumi den vorbereiteten Satz.
- Das Modell liefert nur Text. Fragt es „Soll ich meine Laterne anmachen?“, löst erst das „Ja“ des Kindes die geprüfte Aktion aus.

## Modelle

Die Dateien liegen nicht im Repo und nicht in der IPA. Größe und SHA-256 sind in `LocalModelCatalog.swift` festgelegt; nur passende Dateien werden übernommen.

| Modell | Datei | Größe | Quelle |
| --- | --- | --- | --- |
| Gemma 3 1B IT | `gemma-3-1b-it-Q4_K_M.gguf` | 806 MB | huggingface.co/ggml-org/gemma-3-1b-it-GGUF (Gemma-Nutzungsbedingungen) |
| Qwen3 1.7B | `Qwen3-1.7B-Q4_K_M.gguf` | 1,28 GB | huggingface.co/ggml-org/Qwen3-1.7B-GGUF (Apache 2.0) |
| Qwen3 0.6B | `Qwen3-0.6B-Q4_0.gguf` | 429 MB | huggingface.co/ggml-org/Qwen3-0.6B-GGUF (Apache 2.0) |

Vergleich auf einem Linux-Rechner (22.12.2026, je Satz drei Versuche, Skript `tools/lokale-ki/modelltest.py`). Das sind **keine iPhone-Zeiten**.

- **Gemma 3 1B:** meist sauberes, kurzes Deutsch. Etwas blass, hält sich nicht immer an mitgegebenes Wissen.
- **Qwen3 1.7B:** geht am besten auf Vorgaben ein („Dann bleiben wir hier im Licht. Soll ich meine Laterne anmachen?“). Rechnet langsamer als Gemma, macht Grammatikfehler und erfindet manchmal etwas.
- **Qwen3 0.6B:** am schnellsten, aber viele Sätze ergeben keinen Sinn. Nicht für Kinder.
- **Mond und Banane:** Ohne Hilfe erklärt es keines der drei richtig, mit Wissenskarte nur manchmal. Für Kinder deshalb „Geprüftes Wissen wörtlich sagen“ einschalten.

## Erster Test auf dem iPhone

1. `Lumi-Test-0.13.0-22-run7.ipa` aus dem Release `vergleich-ipa-run7` laden. IPA mit Sideloadly oder AltStore installieren, App einmal öffnen. Im Elternbereich (oben rechts 3 Sekunden halten) ein erfundenes Testkind anlegen.
2. Unter „Gesprächsart“ „Lokales Modell“ wählen, bei Gemma 3 1B „Laden“ antippen (WLAN) oder die Datei „Aus Dateien“ übernehmen. Warten auf „Bereit, Prüfsumme bestätigt“.
3. „Offline still durchspielen“ antippen. Danach „Ergebnis kopieren“ und aufheben: Das sind die ersten echten iPhone-Zeiten.
4. Mit WLAN einmal „Reden“ antippen und Mikrofon und Spracherkennung erlauben.
5. App schließen, Flugmodus an, WLAN aus, App öffnen, Lumi wecken, „Reden“. Die fünf Sätze sprechen.
6. „Vorbereitete Antworten“ wählen und dieselben fünf Sätze sprechen.
7. Flugmodus aus, „Online“ einschalten, dieselben Sätze als Erwachsener sprechen. „Im Gespräch zum Antippen einblenden“ schickt in allen Modi exakt denselben Text.
8. Im Elternbereich stehen danach die Antwortzeiten je Modus.

Zum Eintragen:

| | Vorbereitet | Gemma 3 1B | Qwen3 1.7B | Online |
| --- | --- | --- | --- | --- |
| Antwortzeit (Mitte) | | | | |
| Deutsch natürlich? (1–5) | | | | |
| Stimme angenehm? (1–5) | | | | |
| Kind richtig verstanden? (von 5) | | | | |
| Handy warm, App beendet? | | | | |

Die Antwortzeit zählt ab dem letzten Wort. Offline steckt darin die „Zuhör-Geduld“ aus den Einstellungen (voreingestellt 2,5 s). Für einen fairen Tempovergleich dort 1,8 s wählen.

Weitere Fälle: Mikrofon verweigern, Modell löschen und „Reden“, während einer Antwort den Elternbereich öffnen und umschalten, App sperren, Kopfhörer abziehen, Anruf.
