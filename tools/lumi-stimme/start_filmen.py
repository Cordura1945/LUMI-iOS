#!/usr/bin/env python3
"""Filmt den App-Start im Simulator (helles Systemdesign), einmal ruhig und einmal mit sofortigem Wecken."""
import signal
import subprocess
import sys
import time

udid, app, ordner = sys.argv[1:4]


def sim(*befehl):
    return subprocess.run(["xcrun", "simctl", *befehl], check=False, timeout=120)


sim("ui", udid, "appearance", "light")
for name, extra in (("start_ruhig", []), ("start_wecken", ["-LUMIAutoWake"])):
    sim("terminate", udid, app)
    time.sleep(3)
    film = subprocess.Popen(["xcrun", "simctl", "io", udid, "recordVideo", "--codec=h264", "--force", f"{ordner}/{name}.mp4"])
    time.sleep(5)
    sim("launch", udid, app, "-LUMIInMemoryStore", "-LUMISeedDemoProfiles", *extra)
    time.sleep(30)
    film.send_signal(signal.SIGINT)
    try:
        film.wait(30)
    except subprocess.TimeoutExpired:
        film.kill()
