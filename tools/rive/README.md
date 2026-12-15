# Lumi als Rive-Figur

`lumi_eule/` ist ein Rive-CLI-Projekt (RML). Daraus entsteht `LUMI/Resources/Rive/lumi_eule.riv`.

- `lumi_eule/scene.rml` wird von `erzeuger/build_rml.py` erzeugt (Meshes, Gewichte, Animationen, State Machine).
- `lumi_eule/bilder/` sind die ausgeschnittenen Teile der Eule (transparente PNGs).

Neu erzeugen und prüfen:

```bash
python3 -I tools/rive/erzeuger/build_rml.py tools/rive/lumi_eule tools/rive/erzeuger/positionen.json
rive tools/rive/lumi_eule --verify
rive tools/rive/lumi_eule --screenshot=lumi.png --advance=500ms --data=wake=1 --advance=2s
rive tools/rive/lumi_eule --publish --output-dir=LUMI/Resources/Rive   # braucht `rive login`
```

View Model `LumiVM` (die App setzt es über `LumiRivePuppet`):

| Eigenschaft | Typ | Bedeutung |
| --- | --- | --- |
| wake, sleep, cheer, fly, spin | Trigger | aufwachen, einschlafen, freuen, fliegen, drehen |
| isListening, isSpeaking | Boolean | zuhören, sprechen |
| speechLevel | Number 0–100 | Schnabelöffnung |
| mood | Enum | ruhig, froh, lachen, traurig, muede, wach, neugierig, ueberrascht, nachdenklich, schuechtern |
