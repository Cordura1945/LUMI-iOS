#!/usr/bin/env python3
"""Rendert Lumis Startfilm (Nacht und Morgen) aus szene.js und der 3D-Lumi in Lumi.html.

Aufruf: film.py nacht|tag <Ausgabe.mp4> --ton <Aufnahme.m4a> [--vorstellung]
        film.py nacht|tag <Ordner> --ton … 1.5 3.2 4.8     nur einzelne Bilder zum Ansehen
--ton: Aufnahme, zu der sich Lumis Schnabel ab 4,2 s bewegt (der Ton selbst kommt in der App dazu).
--vorstellung: Lumi bleibt 3 s länger vor ihrem Schriftzug, damit sie sich vorstellen kann.
Braucht playwright mit Chromium und ffmpeg.
"""
import argparse
import base64
import pathlib
import subprocess

import numpy as np
from playwright.sync_api import sync_playwright

WURZEL = pathlib.Path(__file__).resolve().parents[2]
BILDER_JE_SEKUNDE = 30
DAUER = 9.2
HALT = 5.2
LAENGER = 3.0
STIMME_AB = 4.2  # wie LumiOpening.voiceSeconds
VORLAUF = 3.0
# Zeit im Film → was Lumi dann tut
DREHUNGEN = [(0.9, .5, -.5), (2.1, .8, 1.0), (3.1, .8, -.5), (5.95, .85, 3.14159265)]  # Beginn, Dauer, Winkel


def drehschritte(beginn, dauer, winkel):
    """Weich an- und auslaufende Drehung aus kleinen Schritten"""
    n = round(dauer * BILDER_JE_SEKUNDE)
    stand = [winkel * (i / n) ** 2 * (3 - 2 * i / n) for i in range(n + 1)]
    return [(beginn + i / BILDER_JE_SEKUNDE, f"Lumi.turnBy({stand[i + 1] - stand[i]})") for i in range(n)]


ABLAUF = sorted([(4.5, "Lumi.run(['wave'])")] + [schritt for d in DREHUNGEN for schritt in drehschritte(*d)])
UHR = """
(() => { let jetzt = 1000, warten = [];
  performance.now = () => jetzt;
  window.requestAnimationFrame = f => { warten.push(f); return warten.length; };
  window.cancelAnimationFrame = () => {};
  window.__weiter = ms => { jetzt += ms; const jetztDran = warten; warten = []; jetztDran.forEach(f => f(jetzt)); };
})();
"""


def schnabel(datei):
    """Pegel je Filmbild, gerechnet wie LumiVoicePlayer.level"""
    if not datei:
        return []
    ton = np.frombuffer(subprocess.check_output(["ffmpeg", "-v", "error", "-i", datei, "-ac", "1", "-ar", "24000", "-f", "f32le", "-"]), np.float32)
    n = 24000 // BILDER_JE_SEKUNDE
    pegel = [float(np.sqrt((ton[i:i + n] ** 2).mean() + 1e-12)) for i in range(0, len(ton), n)]
    return [min(max((20 * np.log10(p) + 42) / 30, 0), 1) for p in pegel]


def main():
    p = argparse.ArgumentParser()
    p.add_argument("zeit", choices=["nacht", "tag"])
    p.add_argument("ziel")
    p.add_argument("stellen", nargs="*", type=float)
    p.add_argument("--ton")
    p.add_argument("--vorstellung", action="store_true")
    p.add_argument("--muetze", default="", help="Festmütze, siehe Lumi.hat (weihnacht, silvester, fasching, fruehling)")
    a = p.parse_args()
    zeit, ziel, stellen, laenger, mund = a.zeit, a.ziel, a.stellen, LAENGER if a.vorstellung else 0.0, schnabel(a.ton)
    schrift = base64.b64encode((WURZEL / "LUMI/Resources/Fonts/Fraunces-Variable.ttf").read_bytes()).decode()
    with sync_playwright() as p:
        browser = p.chromium.launch(args=["--use-gl=angle", "--use-angle=swiftshader", "--enable-unsafe-swiftshader", "--ignore-gpu-blocklist"])
        seite = browser.new_page(viewport={"width": 1000, "height": 1100})
        seite.on("console", lambda m: print("Seite:", m.text) if m.type == "error" else None)
        seite.on("pageerror", lambda e: print("Fehler:", e))
        seite.add_init_script(UHR + f"window.__tag = {'true' if zeit == 'tag' else 'false'}; window.__laenger = {laenger};")
        seite.goto((WURZEL / "LUMI/Resources/Lumi3D/Lumi.html").as_uri())
        seite.wait_for_function("window.Lumi", polling=200)
        seite.evaluate("""async daten => { const f = new FontFace('FrauncesIntro', `url(data:font/ttf;base64,${daten})`, { weight: '100 900' });
            await f.load(); document.fonts.add(f); }""", schrift)
        seite.evaluate("nacht => { Lumi.night(nacht); Lumi.lamp(nacht ? 1 : .0); Lumi.shadow(false); Lumi.interactive(false); Lumi.run(['fly','up']); }", zeit != "tag")
        seite.evaluate("m => { Lumi.hat(m) }", a.muetze)
        seite.add_script_tag(path=str(pathlib.Path(__file__).with_name("szene.js")))
        schritt = 1000 / BILDER_JE_SEKUNDE
        for _ in range(int(VORLAUF * BILDER_JE_SEKUNDE)):
            seite.evaluate("ms => __weiter(ms)", schritt)
        # Mitte der schwebenden Lumi im eigenen Bild, damit szene.js sie genau setzen kann
        anker = seite.evaluate("""() => { __weiter(1); const o = document.getElementById('owl'), k = document.createElement('canvas'); k.width = 250; k.height = 275; const x = k.getContext('2d'); x.drawImage(o, 0, 0, 250, 275);
            const d = x.getImageData(0, 0, 250, 275).data; let a = 250, b = 0, c = 275, e = 0; for (let j = 0; j < 275; j++) for (let i = 0; i < 250; i++) if (d[(j * 250 + i) * 4 + 3] > 40) { a = Math.min(a, i); b = Math.max(b, i); c = Math.min(c, j); e = Math.max(e, j); }
            return [a, b, c, e]; }""")
        a, b, c, e = [v * 4 for v in anker]
        faktor = 820 / max(1, e - c)
        masse = [(a + b) / 2 * faktor, (c + e) / 2 * faktor, 1000 * faktor, 1100 * faktor]
        print("Lumi im Bild:", (a, b, c, e), "Faktor", round(faktor, 2))
        ordner = pathlib.Path(ziel)
        ausgabe = None
        if stellen:
            ordner.mkdir(parents=True, exist_ok=True)
        else:
            ausgabe = subprocess.Popen(["ffmpeg", "-v", "error", "-y", "-f", "image2pipe", "-framerate", str(BILDER_JE_SEKUNDE), "-c:v", "mjpeg", "-i", "-",
                                        "-c:v", "libx264", "-preset", "slow", "-crf", "21", "-tune", "fastdecode", "-bf", "0", "-g", "30", "-pix_fmt", "yuv420p", "-profile:v", "high", "-color_primaries", "bt709", "-color_trc", "bt709",
                                        "-colorspace", "bt709", "-vf", "scale=out_color_matrix=bt709:out_range=tv", "-movflags", "+faststart", "-an", ziel], stdin=subprocess.PIPE)
        ablauf = [(t + (laenger if t > HALT else 0), befehl) for t, befehl in ABLAUF]
        for bild in range(round((DAUER + laenger) * BILDER_JE_SEKUNDE)):
            t = bild / BILDER_JE_SEKUNDE
            while ablauf and t >= ablauf[0][0]:
                seite.evaluate("() => { " + ablauf.pop(0)[1] + " }")
            stelle = bild - round(STIMME_AB * BILDER_JE_SEKUNDE)
            if mund and 0 <= stelle <= len(mund):
                seite.evaluate("l => { Lumi.setVoice(l) }", mund[stelle] if stelle < len(mund) else 0)
            gefragt = not stellen or any(abs(t - s) < .5 / BILDER_JE_SEKUNDE for s in stellen)
            daten = seite.evaluate("([ms, t, a, m]) => { __weiter(ms); return m ? bild(t, a) : ''; }", [schritt, t, masse, gefragt])
            if not gefragt:
                continue
            roh = base64.b64decode(daten.split(",", 1)[1])
            if ausgabe:
                ausgabe.stdin.write(roh)
            else:
                (ordner / f"{zeit}_{t:05.2f}.jpg").write_bytes(roh)
        if ausgabe:
            ausgabe.stdin.close()
            ausgabe.wait()
        browser.close()


main()
