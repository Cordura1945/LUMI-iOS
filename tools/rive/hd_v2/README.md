# Lumi HD – separater 2.5D-Kandidat

Originale bleiben unverändert. V1 und der bestehende Rive-Build bleiben unangetastet.
Der Kandidat übernimmt die vorhandene App-Schnittstelle (Lumi/LumiVM, Trigger, Enum)
und ersetzt nur seine Grafik-/Animationsobjekte. Er ist **noch nicht für die App freigegeben**.

## Erzeugen und prüfen

```bash
python3 tools/rive/hd_v2/build_hd.py
rive tools/rive/lumi_eule_hd --verify
bash tools/rive/hd_v2/render_hd.sh
```

Der Erzeuger erstellt freigestellte HD-Ansichten, registriert sie auf einer Bodenlinie,
setzt echte geschlossene Augen und einen echten offenen Schnabel als lokale,
weich begrenzte Fellpatches ein und baut einen separaten Rive-Kandidaten.
Augen werden mit Hold-Keyframes gewechselt, nicht über die Pupillen überblendet.
Drehung nutzt Front, Dreiviertel, beide Profile und Rücken statt scaleX.
Der Kandidat nutzt bei Flug echte Flügelposen.

**Noch zu prüfen:** Freistellmaske (besonders helle Federspitzen und Füße), Landmarken
und Patchränder, Standhöhe, Wechsel der Ansichten und Rive-CLI-Schema. Die Bilder
sind nicht pixelgleich. Keine fehlende Dreiviertelansicht spiegeln: asymmetrische
Mütze würde springen. Die aktuelle Drehung ist deshalb diskret; weitere Zwischenposen
oder ein Mesh-Warp sind der nächste Schritt. Der Mund-Blend kann bei mittleren
Pegelwerten noch eine Mischform erzeugen; echte Zwischenformen sind offen.
Separates Laternenlicht, feines Knochenrigging und vollständige Mimik fehlen in
diesem HD-Prototyp (V1 bleibt unverändert).

Claude: zuerst Kontaktblatt anschauen, bei Fehlern Landmarken/Masken korrigieren
oder ChatGPT melden. Erst nach visuellem OK und weiterem Rigging Export/Integration.
