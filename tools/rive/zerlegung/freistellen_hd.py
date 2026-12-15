#!/usr/bin/env python3
"""Stellt die HD-Vorlagen frei (transparenter Hintergrund) mit einem Freistell-Modell.

GrabCut scheitert an diesen Bildern, weil Lumis cremefarbenes Fell fast dieselbe Farbe
wie der beige Hintergrund hat. Das Modell "isnet-general-use" (rembg) trennt sauber.

Einrichtung (einmalig, lädt das Modell ~180 MB von github.com):
    python3 -m venv /tmp/rb && /tmp/rb/bin/pip install "rembg[cpu]"
Aufruf:
    /tmp/rb/bin/python tools/rive/zerlegung/freistellen_hd.py \
        tools/rive/originale/hd_2026-12-15 tools/rive/originale/hd_2026-12-15_freigestellt
"""
import glob
import os
import sys

from PIL import Image
from rembg import new_session, remove

quelle, ziel = sys.argv[1], sys.argv[2]
os.makedirs(ziel, exist_ok=True)
sitzung = new_session("isnet-general-use")
for pfad in sorted(glob.glob(os.path.join(quelle, "*.png"))):
    bild = Image.open(pfad).convert("RGB")
    remove(bild, session=sitzung).save(os.path.join(ziel, os.path.basename(pfad)))
    print("freigestellt:", os.path.basename(pfad), flush=True)
