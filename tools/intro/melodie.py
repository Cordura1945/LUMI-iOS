#!/usr/bin/env python3
"""Lumis Startmelodie: eigene, kleine Komposition (F-Dur, 3/4), vollständig hier erzeugt, ohne fremde Klänge.

Spieluhr und Celesta tragen die Melodie, darunter weiche Streicherflächen und eine gezupfte Begleitung.
Aufruf: melodie.py <Ausgabe.wav> [--lang]     --lang: 3 s länger, für die Vorstellung
"""
import sys
import wave

import numpy as np
from scipy.signal import butter, fftconvolve, sosfilt

RATE = 44100
LANG = "--lang" in sys.argv
DAUER = 17.0 if LANG else 14.0
SCHLAG = 0.5  # Viertel; der Schriftzug erscheint bei 4,0 s auf Takt 3, das Fenster leuchtet ab 8,3 s
spur = np.zeros((int(RATE * (DAUER + 1)), 2))
zufall = np.random.default_rng(3)


def frequenz(note):
    return 440 * 2 ** ((note - 69) / 12)


def lege(ton, beginn, laut, seite=0.0):
    i = int(beginn * RATE)
    ton = ton[: len(spur) - i]
    spur[i:i + len(ton), 0] += ton * laut * np.cos((seite + 1) * np.pi / 4)
    spur[i:i + len(ton), 1] += ton * laut * np.sin((seite + 1) * np.pi / 4)


def spieluhr(note, laenge=2.6):
    t = np.arange(int(RATE * laenge)) / RATE
    f = frequenz(note)
    ton = sum(a * np.sin(2 * np.pi * f * m * t) * np.exp(-t * d) for m, a, d in ((1, 1, 2.0), (2.0, .32, 3.2), (3.01, .14, 5.5), (5.4, .06, 11)))
    return ton * np.minimum(1, t / .004)


def zupfen(note, laenge=1.6):
    t = np.arange(int(RATE * laenge)) / RATE
    f = frequenz(note)
    ton = sum(np.sin(2 * np.pi * f * m * t) / m ** 1.7 * np.exp(-t * (2.6 + m * .9)) for m in range(1, 7))
    return ton * np.minimum(1, t / .006)


def flaeche(note, laenge, an=.9, aus=1.2):
    t = np.arange(int(RATE * laenge)) / RATE
    f = frequenz(note)
    ton = np.zeros_like(t)
    for verstimmt in (-.0022, 0, .0025):
        phase = 2 * np.pi * f * (1 + verstimmt) * t + .25 * np.sin(2 * np.pi * 4.6 * t + verstimmt * 900)
        ton += sum(np.sin(phase * m) / m ** 2.1 for m in range(1, 6))
    return ton / 3 * np.clip(t / an, 0, 1) ** 1.5 * np.clip((laenge - t) / aus, 0, 1) ** 1.3


def hauch(laenge, mitte):
    """Leiser Flügelwind"""
    n = int(RATE * laenge)
    t = np.arange(n) / RATE
    laut = np.exp(-((t - laenge * .5) / (laenge * .2)) ** 2)
    return sosfilt(butter(2, [mitte * .6, mitte * 1.6], "band", fs=RATE, output="sos"), zufall.standard_normal(n)) * laut


F4, G4, A4, B4, C5, D5, E5, F5, G5, A5, B5, C6, D6, F6 = 65, 67, 69, 70, 72, 74, 76, 77, 79, 81, 82, 84, 86, 89
# (Beginn in Schlägen, Note, Lautstärke). Aufsteigend, während Lumi näher kommt; das Motiv C-F-A-G erklingt mit dem Namen.
melodie = [
    (1, C5, .55), (2, F5, .6), (2.5, G5, .5), (3, A5, .7), (4.5, G5, .5), (5, F5, .55), (6, D5, .55), (6.5, F5, .5), (7, G5, .7),
    (8, C5, .7), (8.5, F5, .75), (9, A5, .85), (10, C6, .95), (11.5, B5, .6), (12, A5, .75), (13, G5, .7), (14, D5, .55), (14.5, F5, .6), (15, A5, .75),
    (16, G5, .65), (16.5, A5, .65), (17, B5, .75), (18, G5, .6), (18.5, E5, .55), (19, F5, .85), (20.5, A5, .5), (21, C6, .6), (22, F6, .5),
]
if LANG:  # sechs Schläge F und B mehr, während Lumi spricht
    melodie = [(s + 6 * (s >= 14), n, v) for s, n, v in melodie] + [(14, A5, .6), (15, C6, .6), (16, A5, .55), (17, B5, .6), (18, D6, .5), (18.5, B5, .5), (19, G5, .55)]
for schlag, note, laut in melodie:
    beginn = schlag * SCHLAG + zufall.uniform(-.008, .008)
    lege(spieluhr(note), beginn, .20 * laut, .15)
    if schlag >= 8:
        lege(spieluhr(note + 12, 1.6), beginn + .006, .045 * laut, -.35)

# Harmonie: F, Dm, C, F, B, C7, Dm, C7, F
akkorde = [(1, 53, (57, 60, 65)), (4, 50, (57, 62, 65)), (7, 48, (55, 60, 64)), (9, 53, (57, 60, 65)), (11.5, 46, (58, 62, 65)), (13, 48, (58, 60, 64)), (14, 50, (57, 62, 65)), (16, 48, (58, 60, 64)), (19, 53, (57, 60, 65))]
if LANG:
    akkorde = [(s + 6 * (s >= 14), b, t) for s, b, t in akkorde] + [(14, 53, (57, 60, 65)), (17, 46, (58, 62, 65))]
    akkorde.sort()
for nummer, (schlag, bass, toene) in enumerate(akkorde):
    ende = akkorde[nummer + 1][0] if nummer + 1 < len(akkorde) else (31 if LANG else 25)
    laenge = (ende - schlag) * SCHLAG + 1.0
    kraft = .5 + .5 * min(1, schlag / 9)
    for note in toene:
        lege(flaeche(note, laenge, .6 if schlag > 1 else 1.0), schlag * SCHLAG - .1, .030 * kraft, (note - 61) / 14)
    lege(flaeche(bass, laenge, .5), schlag * SCHLAG - .1, .045 * kraft)
    if schlag >= 4:
        lege(zupfen(bass, 2.0), schlag * SCHLAG, .11 * kraft, -.1)
        for i, note in enumerate(toene):
            zeit = schlag + (i + 1) * .5
            if zeit < ende:
                lege(zupfen(note), zeit * SCHLAG, .055 * kraft, -.3 + i * .25)

# Flügelwind beim Heranfliegen und beim Abflug, ein Glitzern zum Schriftzug und beim Fenster
for beginn, laenge, mitte, laut in ((2.4, 1.6, 620, .05), (3.2, 1.2, 800, .06), (9.0 if LANG else 6.0, 1.7, 700, .06)):
    lege(hauch(laenge, mitte), beginn, laut, zufall.uniform(-.4, .4))
for start, noten in ((3.92, (C6, F6, 93, 96)), (11.25 if LANG else 8.25, (C6, 88, 91, C6 + 12))):
    for i, note in enumerate(noten):
        lege(spieluhr(note, 1.4), start + i * .075, .030, -.4 + i * .25)

# Weicher Raum
t = np.arange(int(RATE * 1.9)) / RATE
raum = np.stack([zufall.standard_normal(len(t)) * np.exp(-t * 3.4) for _ in range(2)], 1)
raum = sosfilt(butter(2, [250, 5200], "band", fs=RATE, output="sos"), raum, axis=0)
raum /= np.sqrt((raum ** 2).sum(0))
nass = np.stack([fftconvolve(spur[:, k], raum[:, k])[: len(spur)] for k in range(2)], 1)
klang = sosfilt(butter(2, 9000, "low", fs=RATE, output="sos"), spur + .30 * nass, axis=0)[: int(DAUER * RATE)]
zeit = np.arange(len(klang)) / RATE
klang *= (np.clip(zeit / .05, 0, 1) * np.clip((DAUER - zeit) / 2.4, 0, 1) ** 1.4)[:, None]
klang *= .5 / np.abs(klang).max()
with wave.open(sys.argv[1], "wb") as datei:
    datei.setnchannels(2)
    datei.setsampwidth(2)
    datei.setframerate(RATE)
    datei.writeframes((klang * 32767).astype("<i2").tobytes())
