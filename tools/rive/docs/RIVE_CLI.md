# Rive CLI: Einrichtung und Befehle

Die Rive CLI baut aus Text (RML, `scene.rml`) eine Rive-Datei (`.riv`). Damit ist kein
Rive-Editor und kein Mac nötig: Szene als Text beschreiben, prüfen, rendern, exportieren.

Getestete Version: **1.14.1** (Linux x86_64, Cloud-Container und GitHub `ubuntu-latest`).

## Installieren

```bash
curl -fsSL https://releases.rive.app/cli/install.sh | sh
export PATH="$HOME/.rive/bin:$PATH"
rive switch 1.14.1          # auf die getestete Version festlegen (optional)
rive analytics off          # keine Nutzungsdaten senden
rive --version && rive doctor
```

Linux braucht für das Rendern ohne Bildschirm OpenGL/EGL-Bibliotheken:

```bash
sudo apt-get install -y libegl1 libgl1 libgles2 libgl1-mesa-dri
```

Netzwerk: `releases.rive.app` (Installation) und `api.rive.app` (Login, Export).
In einer abgeschotteten Umgebung beide Hosts freigeben.

## Die wichtigsten Befehle für dieses Projekt

Alle Pfade relativ zur Repo-Wurzel; `P=tools/rive/lumi_eule`.

| Zweck | Befehl | Login nötig |
| --- | --- | --- |
| Szene prüfen (kompiliert sie, schreibt nichts) | `rive $P --verify` | nein |
| Problemliste und Inhalt nach Typ | `rive inspect $P --summary` | nein |
| Ganzer aufgelöster Baum als JSON | `rive inspect $P --json` | nein |
| Ein Standbild | `rive $P --screenshot=a.png --advance=500ms --data=wake=1 --advance=2s` | nein |
| Viele Bilder in einem Lauf | `befehle \| rive $P --commands` (siehe RENDERN_UND_TESTEN.md) | nein |
| Typen und Eigenschaften nachschlagen | `rive schema Bone`, `rive schema --search mesh` | nein |
| Offizielle Doku lesen | `rive docs --list`, `rive docs rigging`, `rive docs state-machines` | nein |
| Vorschaufenster (nur mit Bildschirm) | `rive $P` | nein |
| **.riv exportieren** | `rive $P --publish --output-dir=LUMI/Resources/Rive` | **ja** |
| Anmelden / prüfen | `rive login`, `rive whoami`, `rive logout` | – |

`--data=<eigenschaft>=<wert>` setzt eine Eigenschaft des View Models (`LumiVM`),
z. B. `--data=mood=lachen`, `--data=isSpeaking=true`, `--data=speechLevel=80`,
Trigger mit `--data=fly=1`.

## Export (.riv) und Login

- `--publish` schreibt `LUMI/Resources/Rive/lumi_eule.riv`. Dafür braucht es `rive login`
  (Gerätecode-Verfahren: die CLI zeigt eine URL mit Code, eine Person bestätigt ihn im
  Browser bei rive.app). **Der Code läuft nach wenigen Minuten ab**: erst starten, wenn
  jemand bereitsteht.
- Das Konto ist ein **Gratis-Konto**: Die .riv trägt den Rive-Startbildschirm (Splash),
  höchstens 50 Exporte im Monat. Ein bezahlter Plan entfernt den Splash.
- Die Anmeldung liegt in `~/.rive/` des Rechners, **nie im Repo**. Keine Zugangsdaten,
  Tokens oder Gerätecodes committen.
- Das Projekt hat keine Skripte, deshalb ist die .riv unsigniert. Das ist für die
  iOS-Runtime in Ordnung.

Ohne Login kann jeder Agent alles außer dem Export: prüfen, rendern, Videos bauen. Den
Export macht, wer Zugriff auf das Rive-Konto von Hans hat (bisher Claude mit Hans' Bestätigung).

## Fallen, die wir schon kennen

- Rotation in RML ist in **Radiant**, nicht Grad.
- Bilder: Das erste Geschwister wird **oben** gezeichnet (Reihenfolge = Zeichenreihenfolge von oben nach unten).
- Animationen zählen in Frames bei `fps="60"`, Übergangsdauern in Millisekunden.
- Das Attribut `exitTimeIsPercetange` ist im Rive-Format wirklich so falsch geschrieben.
- `ViewModelInstanceEnum propertyValue` erwartet die **id** des `DataEnumValue`, nicht den Index.
- Ein sauberes `--verify` heißt nur „kompiliert“. Immer Bilder rendern und ansehen.
- Mehr in `rive docs gotchas`.
