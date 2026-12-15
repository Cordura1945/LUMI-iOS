# Rig, Skelett, Animationen und State Machine

Alles hier wird von `erzeuger/build_rml.py` in `lumi_eule/scene.rml` geschrieben.
Koordinaten im Erzeuger: Artboard-Pixel von `positionen.json` (941×1040). Im Artboard
selbst liegt alles in der Gruppe `Buehne`, 130 px tiefer (Artboard 941×1170, damit Lumi
beim Fliegen nicht oben herausfliegt).

## Hierarchie (oben = vorne)

```text
Artboard "Lumi" 941×1170
└─ Buehne (y = 130)
   └─ Wurzel (495, 940)            ← Drehen (scaleX), Fliegen (y), Hüpfen
      ├─ Fuss_links, Fuss_rechts
      ├─ Koerper (Node)
      │  ├─ Kopf (Node, Drehpunkt 500, 600)   ← Kopfneigung, Atmen
      │  │  ├─ Muetze (Mesh, 3 Knochen Muetze_1..3 → schwingt)
      │  │  ├─ Braue_L / Braue_R
      │  │  ├─ Schnabel_oben, Schnabel_unten (Drehpunkt 507, 490), Mund
      │  │  ├─ Lachauge_L/R, Lid_L/R, Halblid_L/R
      │  │  ├─ Auge_L / Auge_R (je AugeBild + Glanz)   ← Blickrichtung
      │  │  ├─ Wange_L / Wange_R
      │  │  └─ Kopf (Bild)
      │  ├─ Laterne (Leuchten 0.85, Laterne_aus)
      │  ├─ Koerper (Bild)
      │  └─ Fluegel_L / Fluegel_R (Meshes, je 2 Knochen)
      ├─ Sprechglanz
      └─ Lichtschein
```

## Knochen (Weltkoordinaten im Erzeuger)

| Kette | Punkte | Hängt an |
| --- | --- | --- |
| Mütze `HAT` | (480,230) → (300,110) → (190,260) → (135,395) | Kopf |
| Flügel links `WL` | (290,560) → (237,725) → (185,890) | Körper |
| Flügel rechts `WR` | (700,555) → (750,718) → (800,880) | Körper |

## Meshes und Gewichte

- Umriss aus dem Alphakanal (Maske schließen 31 px, erweitern 7 px, `approxPolyDP`),
  dazu Reihen von Innenpunkten quer zur Knochenkette, Delaunay-Dreiecke (nur innerhalb des Umrisses).
- Gewichte: weicher Übergang (smoothstep) entlang der Kette, jeder Punkt an höchstens 2 Knochen.
- Kontrolle: `python3 -I erzeuger/meshviz.py lumi_eule/scene.rml Muetze` zeichnet das Netz.
- Regeln für gute Meshes: `rive docs rigging`.

## Animationen (Ebene „Verhalten“, 60 fps)

| Name | Frames | Schleife | Inhalt |
| --- | --- | --- | --- |
| schlafen | 240 | ja | Augen zu, ruhiges Atmen |
| aufwachen | 96 | nein | Augen öffnen sich |
| wach | 300 | ja | Atmen, Blinzeln |
| zuhoeren | 180 | ja | aufmerksame Haltung |
| freuen | 72 | nein | Hüpfer, Flügel |
| fliegen | 150 | nein | Flügelschläge, 82 px hoch und zurück |
| drehen | 72 | nein | Wurzel scaleX 1 → 0,06 → −1 → 0,06 → 1 |
| einschlafen | 150 | nein | Augen schließen sich, dann schlafen |

## State Machine „Lumi“ (3 Ebenen)

1. **Verhalten**: Entry → schlafen. `wake` → aufwachen → wach. `isListening` wechselt
   wach ↔ zuhoeren. Aus wach/zuhoeren: `cheer` → freuen, `fly` → fliegen, `spin` → drehen,
   `sleep` → einschlafen → schlafen. Einmal-Animationen kehren nach Ende zu wach zurück.
2. **Mund**: stumm ↔ Blend-State auf `speechLevel` (0 = zu, 100 = Schnabel unten +5 px,
   Mund sichtbar und 1,3-fach hoch, Sprechglanz 0,45), umgeschaltet mit `isSpeaking`.
3. **Stimmung**: 10 Pose-Zustände, jeder mit Übergang zu jedem anderen (300 ms), gesteuert von `mood`.
   Posen setzen Brauen, Lachaugen, Halblider, Wangen und Blick (AugeBild x/y/Größe).

## View Model „LumiVM“ (Instanz „Standard“)

| Eigenschaft | Typ | Bedeutung |
| --- | --- | --- |
| wake, sleep, cheer, fly, spin | Trigger | aufwachen, einschlafen, freuen, fliegen, drehen |
| isListening, isSpeaking | Boolean | zuhören, sprechen |
| speechLevel | Number 0–100 | Schnabelöffnung |
| mood | Enum `LumiMood` | ruhig, froh, lachen, traurig, muede, wach, neugierig, ueberrascht, nachdenklich, schuechtern |

**Diese Namen sind ein Vertrag mit der App** (`LUMI/Core/Puppet/LumiRivePuppet.swift`,
`LumiPuppetDirector.swift`, Test `LumiPuppetDirectorTests.testMoodKeysMatchRiveEnum`).
Wer einen Namen ändert oder entfernt, muss App und Test im selben Branch anpassen.
Neue Eigenschaften hinzufügen ist ungefährlich.
