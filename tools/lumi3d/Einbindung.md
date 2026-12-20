# Lumi V8 für die App

**Zum Einbauen genügt Lumi.html.** Die Datei enthält das 3D-Modell, die Bewegungssteuerung und Three.js. Sie funktioniert lokal, ohne Server, mit transparentem Hintergrund. Die App kann ihre eigene Szene hinter Lumi zeichnen. Es gibt keine Menüs und keinen automatischen Zugriff auf Mikrofon oder Netzwerk.

## Schnellstart

1. Lumi.html als lokale Ressource in die App aufnehmen. Für WebGL und JavaScript eine transparente WebView verwenden. Auf iOS auch isOpaque der WKWebView auf false und die Hintergrundfarben von WebView und ScrollView auf clear setzen. Android benötigt eine WebView mit eingeschaltetem JavaScript, WebGL und Hardwarebeschleunigung.
2. Nach dem Laden im JavaScript-Kontext der Datei prüfen, ob window.Lumi verfügbar ist. In einer Website die Datei in einem eigenen iframe gleicher Herkunft laden. Die Schnittstelle liegt dann unter frame.contentWindow.Lumi.
3. Eine Zeile des folgenden Beispiels ausführen. Jeder Aufruf von run oder hear startet eine neue Folge. Mehrere Schritte als ein Array senden.

```js
window.Lumi.hear("Dreh dich im Kreis und flieg erst nach oben und dann nach links und dann nach rechts")
```

```js
window.Lumi.run(['hopLeft','hopLeft','spin','hopCenter','wave'])
```

## Kopplung an die Stimme

Die aufrufende App stellt Spracherkennung und Ton bereit. Für gesprochene Befehle das Transkript an hear übergeben. Die eingebaute Erkennung basiert auf deutschen Schlüsselwörtern. Für Dialoge kann die App die passende Bewegung direkt wählen. Übergebe freie Texte als Daten, etwa über die Argumente von callAsyncJavaScript in WKWebView.

- `Lumi.feel('sad', 1)` zeigt eine einzelne Reaktion. Auch joy, wonder, mad, fear und love sind möglich.
- `Lumi.setEmotion('joy', 0.8)` hält ein Gefühl beim Sprechen und Fliegen. `Lumi.setEmotion('neutral')` löst es wieder.
- `Lumi.setVoice(0.7)` steuert den Schnabel mit dem aktuellen Sprachpegel von 0 bis 1. Während der Wiedergabe beispielsweise 30 Werte pro Sekunde senden, auch Nullen in den Pausen. Nach dem letzten Wert kehrt die Eule zum normalen Ausdruck zurück.
- `Lumi.run(['listen','nod','say_joy'])` führt eine stumme Beispielreaktion aus.
- `Lumi.run(['sleep','wake'])` zeigt Einschlafen und Aufwachen. Beide Befehle lassen sich auch getrennt auslösen.
- `Lumi.follow(-0.4,0.7)` steuert den Flug zu einem laufend aktualisierbaren Ziel. X reicht von −1 bis 1, Y von 0,2 bis 1. Mit `Lumi.finishFollow()` die Zielverfolgung beenden und mit `Lumi.run('land')` landen.
- `Lumi.flyPath([[0,1],[-1,.6],[1,.5]])` fliegt einen individuellen Weg.
- `Lumi.lamp(0)` schaltet die Laterne aus. `Lumi.lamp(1)` schaltet sie an. `Lumi.night(true)` aktiviert die Nachtbeleuchtung.
- `Lumi.shadow(false)` deaktiviert den Bodenschatten. `Lumi.interactive(false)` deaktiviert die eingebauten Gesten.
- `Lumi.pause()`, `Lumi.resume()`, `Lumi.stop()` und `Lumi.reset()` steuern die Wiedergabe und setzen den Zustand zurück.
- `Lumi.status()` liefert den Zustand. Ereignisse am Fenster heißen lumi:ready, lumi:action, lumi:idle und lumi:error. Ein optionaler iOS-Nachrichtenkanal mit dem Namen lumi erhält diese Ereignisse ebenfalls.

Für eine reduzierte Geometrie kann die WebView die Adresse Lumi.html?quality=mobile laden, sofern ihr lokaler Ressourcenlader URL-Parameter zulässt. Alternativ in Quelle/lumi.js compact auf true setzen und die HTML-Datei neu bündeln. Die Vollversion ist voreingestellt. Auf dem Zielgerät die Leistung prüfen.

**Test ohne App**  Öffne Lumi.html in einem Browser mit WebGL. Zum Drehen ziehen, Kopf oder Laterne antippen. Eine reine Dateivorschau führt JavaScript eventuell nicht aus. Das separate Lumi-Studio.html bietet zusätzlich die Regler, das Befehlsfeld und den Flugweg.
