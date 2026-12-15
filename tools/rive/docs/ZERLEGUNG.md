# Zerlegung: vom gemalten Bild zu Rive-Teilen

Lumi stammt aus **einem** gemalten Bild. Die Teile wurden daraus ausgeschnitten und
verdeckte Stellen ergänzt. Das ist die Grenze der Version 1: Ausgeschnittene Teile sehen
an den Kanten und bei starken Verformungen schlechter aus als in Ebenen gemalte Kunst.

## Originale (`tools/rive/originale/`)

| Datei | Herkunft | Zweck |
| --- | --- | --- |
| `lumi_schlaeft_screen.png` (941×1672) | Hans' Entwurf „Pssst … Lumi schläft“ | Basis für alle Teile (Eule sauber vom Nachtblau trennbar) |
| `lumi_app_icon_entwurf.png` (1254×1254) | Hans' App-Icon-Entwurf | Offene Augen, Glanzlichter, Laternenleuchten |
| `maske_eule.png` | Ergebnis von `seg.py` | Freistellmaske der Eule |
| `referenz_komplett.png` | Ergebnis von `export.py` | Gesamtbild zum Vergleichen |

## Ablauf (alle Skripte in `tools/rive/zerlegung/`)

```bash
cd tools/rive
T=$(mktemp -d)
python3 -I zerlegung/seg.py originale/lumi_schlaeft_screen.png $T                # -> maske_eule.png (GrabCut)
python3 -I zerlegung/parts.py originale/lumi_schlaeft_screen.png originale/lumi_app_icon_entwurf.png $T/teile $T/maske_eule.png
python3 -I zerlegung/export.py $T/teile $T/zugeschnitten                           # -> PNGs + _positionen.json
python3 -I zerlegung/zusatzteile.py lumi_eule/bilder                               # Lach-Augen = gespiegelte Lider
```

- `parts.py` schneidet 22 Ebenen in voller Bildgröße aus (Körper, Laterne an/aus/Schein,
  Füße, Flügel, Kopf, Lider, Augen, Glanz, Brauen, Schnabel oben/unten, Mund, Mütze) und
  füllt verdeckte Bereiche (z. B. Körper hinter der Laterne).
- `export.py` schneidet jede Ebene auf ihren Inhalt zu und schreibt die Mittelpunkte nach
  `_positionen.json` (Artboard 941×1040 = Bildpixel mit y − 200). Diese Datei liegt als
  `erzeuger/positionen.json` im Repo.
- Hilfen zum Ansehen: `sheet.py` (Teile-Übersicht), `preview.py` (Teile zusammensetzen),
  `grid.py` (Koordinatenraster), `contact.py` (Bilder nebeneinander).
- Von Hand gemalt und **nur als Original im Repo**: `20_Mund_innen.png` (weiche Version),
  `23_Halblid_*.png`, `24_Wange.png`. Nicht überschreiben, ohne sie neu zu malen.

**Achtung:** Diese Skripte nur ausführen, wenn sich die Originale ändern. Die gültigen
Teile liegen in `tools/rive/lumi_eule/bilder/` und sind die Quelle für den Erzeuger.
