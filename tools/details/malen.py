#!/usr/bin/env python3
"""Malt Lumis Requisiten (pinsel.js, feste.js, zuhause.js, welten.js) und legt sie als Bilder in Assets.xcassets/Details ab.

Aufruf: malen.py                 alle Bilder schreiben
        malen.py --bogen x.jpg   zusätzlich ein Übersichtsbogen auf Holz- und Nachtgrund
"""
import base64
import io
import json
import pathlib
import sys

from PIL import Image
from playwright.sync_api import sync_playwright

HIER = pathlib.Path(__file__).resolve().parent
ZIEL = HIER.parents[1] / "LUMI/Resources/Assets.xcassets/Details"

with sync_playwright() as p:
    browser = p.chromium.launch()
    seite = browser.new_page()
    seite.on("pageerror", lambda e: print("Fehler:", e))
    seite.set_content("<body></body>")
    for datei in ("pinsel.js", "feste.js", "zuhause.js", "welten.js"):
        if (HIER / datei).exists():
            seite.add_script_tag(path=str(HIER / datei))
    daten = seite.evaluate("() => Object.fromEntries(Object.entries(window.bilder).map(([n, c]) => [n, c.toDataURL('image/png').split(',')[1]]))")
    browser.close()

ZIEL.mkdir(parents=True, exist_ok=True)
(ZIEL / "Contents.json").write_text('{ "info" : { "author" : "xcode", "version" : 1 } }\n')
bilder = {}
for name, b64 in daten.items():
    bild = Image.open(io.BytesIO(base64.b64decode(b64))).convert("RGBA")
    bilder[name] = bild
    ordner = ZIEL / f"{name}.imageset"
    ordner.mkdir(exist_ok=True)
    bild.save(ordner / f"{name}.png")
    (ordner / "Contents.json").write_text(json.dumps({"images": [{"idiom": "universal", "filename": f"{name}.png", "scale": "3x"}], "info": {"author": "xcode", "version": 1}}) + "\n")
print(len(bilder), "Bilder,", sum(f.stat().st_size for f in ZIEL.rglob("*.png")) // 1024, "KB")

if "--bogen" in sys.argv:
    auswahl = [b for n, b in bilder.items() if len(sys.argv) <= sys.argv.index("--bogen") + 2 or any(w in n for w in sys.argv[sys.argv.index("--bogen") + 2:])]
    bogen = Image.new("RGB", (1960, 2400), (176, 120, 88))
    x = y = zeile = 10
    for b in auswahl:
        if x + b.width > 1950:
            x, y, zeile = 10, y + zeile + 10, 0
        bogen.paste(b, (x, y), b)
        x, zeile = x + b.width + 10, max(zeile, b.height)
    bogen.crop((0, 0, 1960, min(2400, y + zeile + 10))).save(sys.argv[sys.argv.index("--bogen") + 1], quality=88)
