#!/usr/bin/env python3
"""Erzeugt Lumis Geräusche und Töne selbst (keine fremden Aufnahmen) nach LUMI/Resources/Klaenge.

Aufruf: klaenge.py   (braucht numpy, scipy, ffmpeg)
"""
import pathlib
import subprocess
import tempfile
import wave

import numpy as np
from scipy.signal import butter, fftconvolve, sosfilt

ZIEL = pathlib.Path(__file__).resolve().parents[2] / "LUMI/Resources/Klaenge"
R = 32000
z = np.random.default_rng(5)


def zeit(s):
    return np.arange(int(R * s)) / R


def band(x, tief, hoch, ordnung=2):
    return sosfilt(butter(ordnung, [tief, hoch], "band", fs=R, output="sos"), x)


def rauschen(s):
    return z.standard_normal(int(R * s))


def lege(spur, ton, ab, laut=1.0):
    i = int(ab * R)
    n = min(len(ton), len(spur) - i)
    if n > 0:
        spur[i:i + n] += ton[:n] * laut


def huelle(t, an, aus):
    return np.minimum(1, t / an) * np.exp(-t * aus)


def glockenton(f, s=2.2, abkling=2.4):
    t = zeit(s)
    return sum(a * np.sin(2 * np.pi * f * m * t) * np.exp(-t * abkling * d) for m, a, d in ((1, 1, 1), (2.01, .35, 1.6), (3.02, .15, 2.6), (5.4, .06, 5))) * np.minimum(1, t / .004)


def raum(x, laenge=1.1, anteil=.22):
    t = zeit(laenge)
    hall = band(z.standard_normal(len(t)) * np.exp(-t * 5), 300, 5000)
    hall /= np.sqrt((hall ** 2).sum())
    return x + anteil * fftconvolve(np.concatenate([x, np.zeros(int(R * .0))]), hall)[: len(x)]


def note(n):
    return 440 * 2 ** ((n - 69) / 12)


K = {}
for i, n in enumerate((72, 74, 76, 79, 81, 84, 86, 88), 1):  # fünf Töne reichen: klingt immer schön zusammen
    K[f"ton{i}"] = raum(glockenton(note(n)))
s = np.zeros(int(R * 2.2))
for i, n in enumerate((84, 88, 91, 96, 100)):
    lege(s, glockenton(note(n), 1.4, 4), i * .075, .5)
K["glitzer"] = raum(s)
s = np.zeros(int(R * 2.6))
for i in range(9):
    lege(s, glockenton(note(91 + (i * 5) % 7), 1.0, 6), .05 + i * .16 + z.uniform(-.02, .02), .5)
    lege(s, band(rauschen(.12), 5000, 11000) * huelle(zeit(.12), .003, 40), .05 + i * .16, .5)
K["schellen"] = raum(s)
t = zeit(.22)
K["plopp"] = np.sin(2 * np.pi * np.cumsum(420 + 900 * t / .22) / R) * huelle(t, .004, 18)
t = zeit(.5)
K["klopf"] = (np.sin(2 * np.pi * 190 * t) + .5 * np.sin(2 * np.pi * 410 * t)) * huelle(t, .002, 26) + band(rauschen(.5), 600, 2400) * huelle(t, .001, 60) * .4
s = np.zeros(int(R * .9))
for ab, l in ((0, .28), (.2, .22), (.42, .4)):
    lege(s, band(rauschen(l), 1800, 7800) * np.sin(np.pi * zeit(l) / l) ** 2 * (1 + .6 * np.sign(np.sin(2 * np.pi * 38 * zeit(l)))), ab, .5)
K["papier"] = s
s = np.zeros(int(R * 1.1))
for i in range(6):
    l = z.uniform(.1, .25)
    lege(s, band(rauschen(l), 2200, 9000) * np.sin(np.pi * zeit(l) / l) ** 2, i * .14 + z.uniform(0, .05), z.uniform(.3, .7))
K["rascheln"] = s
s = np.zeros(int(R * .7))
for ab, f in ((0, 2500), (.2, 2900), (.36, 2700)):
    t = zeit(.13)
    lege(s, np.sin(2 * np.pi * np.cumsum(f + 700 * np.sin(np.pi * t / .13)) / R) * np.sin(np.pi * t / .13) ** 1.5, ab, .5)
K["maus"] = s
t = zeit(1.0)
K["platsch"] = band(rauschen(1.0), 500, 5000) * huelle(t, .012, 7) + .5 * np.sin(2 * np.pi * np.cumsum(700 - 380 * t) / R) * huelle(t, .01, 9)
t = zeit(.9)
K["wusch"] = band(rauschen(.9), 300, 1500) * np.sin(np.pi * t / .9) ** 2
s = np.zeros(int(R * 1.4))
for i in range(26):
    t = zeit(.05)
    lege(s, np.sin(2 * np.pi * (330 + 6 * i) * t) * huelle(t, .003, 60), .1 + i * .035 + .0006 * i * i, .4)
K["knarren"] = band(s, 200, 1800) + band(rauschen(1.4), 300, 900) * .03
# Waldgeräusche zum Raten, je rund vier Sekunden
s = band(rauschen(4.4), 350, 2600) * .16
for _ in range(120):
    f, l = z.uniform(500, 1700), z.uniform(.03, .09)
    t = zeit(l)
    lege(s, np.sin(2 * np.pi * np.cumsum(f * (1 + 1.2 * t / l)) / R) * np.sin(np.pi * t / l) ** 2, z.uniform(0, 4.3), z.uniform(.1, .45))
K["wald_bach"] = s
t = zeit(4.6)
w = rauschen(4.6)
K["wald_wind"] = band(w, 180, 700) * (.35 + .65 * np.sin(2 * np.pi * .3 * t - 1) ** 2) + band(w, 700, 1500) * .5 * np.sin(2 * np.pi * .3 * t - 1.2) ** 4
s = np.zeros(int(R * 4.0))
for ab in (.15, .75, 1.95, 2.55, 3.2):
    t = zeit(.38)
    lege(s, sum(np.sin(2 * np.pi * 150 * m * t) * np.exp(-((m * 150 - 900) / 620) ** 2) for m in range(2, 22)) * np.sin(np.pi * t / .38) ** .7 * (.55 + .45 * np.sin(2 * np.pi * 27 * t)), ab, .5)
K["wald_frosch"] = raum(s, .8, .12)
s = np.zeros(int(R * 3.9))
for start in (.2, 2.1):
    for i in range(15):
        t = zeit(.07)
        lege(s, (np.sin(2 * np.pi * 820 * t) + .7 * np.sin(2 * np.pi * 1260 * t)) * huelle(t, .001, 75), start + i * .058, .75 - .025 * i)
K["wald_specht"] = raum(s, 1.2, .35)
s = band(rauschen(4.4), 2500, 8000) * .035
for _ in range(95):
    t = zeit(.05)
    f = z.uniform(1100, 2600)
    lege(s, np.sin(2 * np.pi * np.cumsum(f * (1 + .5 * t / .05)) / R) * huelle(t, .002, 70), z.uniform(0, 4.3), z.uniform(.12, .6))
K["wald_regen"] = s
s = np.zeros(int(R * 4.2))
for ab in (.2, 1.6, 3.0):
    for versatz, f, l in ((0, 660, .22), (.36, 524, .34)):
        t = zeit(l)
        lege(s, (np.sin(2 * np.pi * f * t) + .12 * np.sin(4 * np.pi * f * t)) * np.sin(np.pi * t / l) ** .6, ab + versatz, .6)
K["wald_kuckuck"] = raum(s, 1.5, .35)
s = np.zeros(int(R * 4.0))
for i in range(9):
    for k in range(4):
        t = zeit(.035)
        lege(s, np.sin(2 * np.pi * 4300 * t) * np.sin(np.pi * t / .035) ** 2, .1 + i * .43 + k * .052, .5)
K["wald_grille"] = raum(s, .6, .12)

ZIEL.mkdir(parents=True, exist_ok=True)
for name, x in K.items():
    x = np.asarray(x, float)
    n = len(x)
    rand = int(R * .02)
    x[-rand * 3:] *= np.linspace(1, 0, rand * 3)
    x[:32] *= np.linspace(0, 1, 32)
    ziel_rms = .1 if name.startswith("wald") else .07
    rms = np.sqrt((x[np.abs(x) > np.abs(x).max() * .05] ** 2).mean())
    x *= min(ziel_rms / rms * 1.3, .6 / np.abs(x).max())
    with tempfile.NamedTemporaryFile(suffix=".wav") as f:
        with wave.open(f.name, "wb") as d:
            d.setnchannels(1); d.setsampwidth(2); d.setframerate(R)
            d.writeframes((x * 32767).astype("<i2").tobytes())
        subprocess.run(["ffmpeg", "-v", "error", "-y", "-i", f.name, "-c:a", "aac", "-b:a", "72k", str(ZIEL / f"klang_{name}.m4a")], check=True)
print(len(K), "Klänge", sum(f.stat().st_size for f in ZIEL.iterdir()) // 1024, "KB")
