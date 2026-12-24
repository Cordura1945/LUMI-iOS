#!/usr/bin/env python3
"""Startet die App im Simulator, macht Bildschirmfotos und filmt den Start (helles Systemdesign).

Jeder Schritt hat ein Zeitlimit; Ergebnisse landen sofort in der Vorabversion, falls eine angegeben ist.
Aufruf: start_filmen.py <Simulator> <Bundle-ID> <Ordner> [<Release-Tag>]
"""
import pathlib
import signal
import subprocess
import sys
import time

udid, app, ordner = sys.argv[1:4]
tag = sys.argv[4] if len(sys.argv) > 4 else None
pathlib.Path(ordner).mkdir(exist_ok=True)
BASIS = ["-LUMIInMemoryStore", "-LUMISeedDemoProfiles"]


def sim(*befehl, grenze=90):
    start = time.time()
    try:
        ergebnis = subprocess.run(["xcrun", "simctl", *befehl], timeout=grenze, capture_output=True, text=True)
        print(f"[{time.time() - start:5.1f}s] {' '.join(befehl[:1])}: {ergebnis.returncode} {ergebnis.stdout.strip()[:80]} {ergebnis.stderr.strip()[:160]}", flush=True)
    except subprocess.TimeoutExpired:
        print(f"[{grenze}s] {befehl[0]}: ZEITLIMIT", flush=True)


def ablegen(datei):
    if tag and pathlib.Path(datei).exists():
        subprocess.run(["gh", "release", "upload", tag, datei, "--clobber"], timeout=120, check=False)


def foto(name, warten, *extra):
    sim("terminate", udid, app)
    sim("launch", udid, app, *BASIS, *extra)
    time.sleep(warten)
    sim("io", udid, "screenshot", f"{ordner}/{name}.png")
    ablegen(f"{ordner}/{name}.png")


def film(name, *extra):
    sim("terminate", udid, app)
    time.sleep(3)
    datei = f"{ordner}/{name}.mp4"
    kamera = subprocess.Popen(["xcrun", "simctl", "io", udid, "recordVideo", "--codec=h264", "--force", datei])
    time.sleep(6)
    sim("launch", udid, app, *BASIS, *extra)
    time.sleep(60)
    kamera.send_signal(signal.SIGINT)
    try:
        kamera.wait(40)
    except subprocess.TimeoutExpired:
        kamera.kill()
    ablegen(datei)


sim("ui", udid, "appearance", "light")
WACH = "-LUMISkipSleepScreen"
foto("01_weihnacht_tag", 60, WACH, "-LUMIDaytime", "1", "-LUMIDate", "2026-12-24")
for nummer, (name, ort) in enumerate([("wolken", "wolkenland"), ("wald", "fluesterwald"), ("dorf", "maerchendorf"), ("versteck", "geheimes_baumhaus")], 2):
    foto(f"{nummer:02}_{name}", 18, WACH, "-LUMIPlace", ort, "-LUMIDate", "2026-12-24")
for nummer, spiel in enumerate(["regenbogen", "klangwolken", "lauschen", "gluehwuermchen", "spuren", "maerchen", "paare", "sternbilder", "fernrohr"], 6):
    foto(f"{nummer:02}_{spiel}", 18, WACH, "-LUMIGame", spiel, "-LUMIDate", "2027-05-10")
for nummer, (name, tag_, hell) in enumerate([("silvester", "2026-12-31", "0"), ("fasching", "2027-02-08", "1"), ("ostern", "2027-03-28", "1"),
                                             ("herbst", "2027-10-10", "1"), ("laternentag", "2027-11-11", "0"), ("halloween", "2027-10-31", "0")], 15):
    foto(f"{nummer:02}_{name}", 16, WACH, "-LUMIDaytime", hell, "-LUMIDate", tag_)
foto("21_eltern", 16, "-LUMIStartScreen", "parents")
foto("22_warmlauf", 30, "-LUMISkipOpening")
film("23_startfilm", "-LUMIDaytime", "0", "-LUMIIntroduction", "0", "-LUMIDate", "2026-12-24")
