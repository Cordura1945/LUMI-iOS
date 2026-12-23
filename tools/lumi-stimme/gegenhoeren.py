#!/usr/bin/env python3
"""Lässt eine Spracherkennung alle Aufnahmen gegenhören und nennt auffällige Sätze."""
import difflib
import re
import subprocess

import numpy
from faster_whisper import WhisperModel

from zeilen import ORDNER, alle_saetze, dateiname, namenssaetze


def glatt(text):
    return " ".join(re.findall(r"\w+", text.lower()))


modell = WhisperModel("small", device="cpu", compute_type="int8")
werte, laengen = [], []
namen = set(namenssaetze())
for satz in alle_saetze() + namenssaetze():
    datei = ORDNER / dateiname(satz)
    dauer = float(subprocess.check_output(["ffprobe", "-v", "error", "-show_entries", "format=duration", "-of", "csv=p=0", datei]))
    roh = subprocess.check_output(["ffmpeg", "-loglevel", "error", "-i", datei, "-f", "s16le", "-ar", "16000", "-ac", "1", "-"])
    ton = numpy.frombuffer(roh, dtype=numpy.int16).astype(numpy.float32) / 32768
    teile, _ = modell.transcribe(ton, language="de", beam_size=1)
    gehoert = " ".join(t.text.strip() for t in teile)
    aehnlich = difflib.SequenceMatcher(None, glatt(satz), glatt(gehoert)).ratio()
    werte.append(aehnlich)
    laengen.append(dauer)
    tempo = len(satz) / dauer
    # Vornamen schreibt die Erkennung oft anders, dort zählt nur grobe Ähnlichkeit.
    if aehnlich < (0.6 if satz in namen else 0.8) or not (4 if satz in namen else 6) < tempo < 26:
        print(f"AUFFÄLLIG {aehnlich:.2f} {dauer:.1f}s {tempo:.0f} Z/s {datei.name}\n   soll: {satz}\n   ist:  {gehoert}")
print(f"{len(werte)} Aufnahmen, mittlere Übereinstimmung {sum(werte) / len(werte):.2f}, gesamt {sum(laengen):.0f} s, längste {max(laengen):.1f} s")
