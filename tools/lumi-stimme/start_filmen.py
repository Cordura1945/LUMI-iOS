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
foto("1_warmlauf", 60, "-LUMISkipOpening")
film("2_startfilm_nacht", "-LUMIDaytime", "0", "-LUMIIntroduction", "1")
film("3_startfilm_tag", "-LUMIDaytime", "1", "-LUMIIntroduction", "0")
foto("4_wald_tippen", 25, "-LUMISkipIntro", "-LUMIPlace", "fluesterwald", "-LUMITapInput")
foto("5_eltern", 20, "-LUMIStartScreen", "parents")
foto("6_weihnacht_tag", 25, "-LUMISkipSleepScreen", "-LUMIDaytime", "1", "-LUMIDate", "2026-12-24")
foto("7_weihnacht_nacht", 20, "-LUMISkipSleepScreen", "-LUMIDaytime", "0", "-LUMIDate", "2026-12-24")
