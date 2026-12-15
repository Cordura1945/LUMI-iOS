#!/usr/bin/env python3
"""Erzeugt die abgeleiteten Zusatzteile in lumi_eule/bilder/.

22_Lachauge_links/rechts = senkrecht gespiegelte Lider (10/11), ergibt die
geschlossenen "Lach-Augen" (Bogen nach oben).

Nicht von diesem Skript erzeugt (von Hand gemalt, Originale im Repo):
20_Mund_innen.png (weiche dunkelbraune Mundöffnung), 23_Halblid_links/rechts.png
(obere Lidhälfte mit Wimpernlinie), 24_Wange.png (rosa Wangenhauch).

Aufruf: python3 -I tools/rive/zerlegung/zusatzteile.py tools/rive/lumi_eule/bilder
"""
import os
import sys

from PIL import Image, ImageOps

bilder = sys.argv[1]
for seite, lid in (("links", "10_Lid_zu_links"), ("rechts", "11_Lid_zu_rechts")):
    quelle = Image.open(os.path.join(bilder, lid + ".png"))
    ziel = os.path.join(bilder, f"22_Lachauge_{seite}.png")
    ImageOps.flip(quelle).save(ziel, optimize=True)
    print("geschrieben:", ziel)
