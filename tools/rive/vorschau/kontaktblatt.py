#!/usr/bin/env python3
"""Legt alle PNGs eines Ordners beschriftet in ein Raster (zum schnellen Ansehen)."""
import glob
import os
import sys

from PIL import Image, ImageDraw

ordner, ziel = sys.argv[1], sys.argv[2]
dateien = sorted(glob.glob(os.path.join(ordner, "*.png")))
if not dateien:
    sys.exit("keine PNGs in " + ordner)
kachel_b = 280
bilder = []
for pfad in dateien:
    bild = Image.open(pfad).convert("RGBA")
    hoehe = int(bild.height * kachel_b / bild.width)
    flaeche = Image.new("RGBA", bild.size, (11, 16, 38, 255))  # Nachtblau #0B1026
    flaeche.alpha_composite(bild)
    kachel = flaeche.convert("RGB").resize((kachel_b, hoehe))
    ImageDraw.Draw(kachel).text((8, 8), os.path.basename(pfad)[:-4], fill=(245, 196, 81))
    bilder.append(kachel)
spalten = 5
zeilen = (len(bilder) + spalten - 1) // spalten
kachel_h = max(b.height for b in bilder)
blatt = Image.new("RGB", (spalten * kachel_b, zeilen * kachel_h), (11, 16, 38))
for i, kachel in enumerate(bilder):
    blatt.paste(kachel, ((i % spalten) * kachel_b, (i // spalten) * kachel_h))
blatt.save(ziel, quality=85)
print("geschrieben:", ziel)
