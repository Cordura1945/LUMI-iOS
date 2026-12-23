#!/usr/bin/env python3
"""Nimmt alle festen Sätze der Offline-Lumi einmalig mit ihrer Originalstimme (Mini) auf.

Läuft nur im Workflow „Lumis Offline-Stimme aufnehmen“. Verschickt werden ausschließlich die Texte aus
LUMI/Resources/Stimme/lumi_stimme.json und eine Liste häufiger Vornamen (lumi_namen.json), nie Kinderdaten. Vorhandene Aufnahmen werden nicht neu erzeugt.
Kostenbremse: Braucht ein Lauf mehr als 30 % des Restguthabens, bricht er vorher ab. Lässt sich das Guthaben
nicht lesen (dem Schlüssel fehlt das Recht user_read), bricht er ebenfalls ab. Dann muss Hans die Zeichenzahl
ausdrücklich freigeben: Workflow von Hand starten und „freigegebene_zeichen“ ausfüllen.
"""
import array
import json
import math
import os
import re
import subprocess
import sys
import tempfile
import time
import urllib.error
import urllib.request
from concurrent.futures import ThreadPoolExecutor

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from zeilen import ORDNER, WURZEL, alle_saetze, dateiname, namenssaetze  # noqa: E402

AGENT = json.loads((WURZEL / "tools/elevenlabs/agent.json").read_text())
STIMME = AGENT["voice_id"]
AGENTENMODELL = AGENT.get("tts_model", "eleven_multilingual_v2")
ERSATZMODELL = "eleven_multilingual_v2"
# Wie im Live-Gespräch (tools/elevenlabs/setup_agent.py)
EINSTELLUNGEN = {"stability": 0.5, "similarity_boost": 0.8, "speed": 0.95}
RATE = 24_000
HOECHSTANTEIL = 0.30
ZIEL_RMS = 10 ** (-19 / 20) * 32767
SPITZE = 10 ** (-1.5 / 20) * 32767


def anfrage(pfad, koerper=None):
    req = urllib.request.Request(
        "https://api.elevenlabs.io" + pfad,
        data=json.dumps(koerper).encode() if koerper else None,
        headers={"xi-api-key": os.environ["ELEVENLABS_API_KEY"].strip(), "Content-Type": "application/json"},
    )
    for versuch in range(1, 6):
        try:
            with urllib.request.urlopen(req, timeout=120) as antwort:
                return antwort.read()
        except urllib.error.HTTPError as fehler:
            text = fehler.read().decode("utf-8", "replace")[:300]
            if fehler.code in (429, 500, 502, 503, 504) and versuch < 5:
                time.sleep(versuch * 4)
                continue
            raise RuntimeError(f"HTTP {fehler.code}: {text}") from None


def sprechen(satz, modell):
    return anfrage(
        f"/v1/text-to-speech/{STIMME}?output_format=pcm_{RATE}",
        {"text": satz, "model_id": modell, "language_code": "de", "voice_settings": EINSTELLUNGEN},
    )


def aufbereiten(pcm):
    """Stille am Rand weg (Lumi soll sofort antworten), gleiche Lautstärke für alle Sätze."""
    ton = array.array("h")
    ton.frombytes(pcm[: len(pcm) // 2 * 2])
    fenster = RATE // 100
    pegel = [math.sqrt(sum(x * x for x in ton[i:i + fenster]) / fenster) for i in range(0, len(ton) - fenster, fenster)]
    laut = [i for i, p in enumerate(pegel) if p > 260]
    if not laut:
        raise RuntimeError("Aufnahme ist stumm")
    ton = ton[max(0, laut[0] - 4) * fenster:(laut[-1] + 14) * fenster]
    stimme = [p for p in pegel if p > 500] or pegel
    rms = math.sqrt(sum(p * p for p in stimme) / len(stimme))
    faktor = min(ZIEL_RMS / rms, SPITZE / max(1, max(abs(x) for x in ton)))
    n, rand = len(ton), RATE // 100
    for i in range(n):
        blende = min(1, i / rand, (n - 1 - i) / (rand * 6))
        ton[i] = int(max(-32767, min(32767, ton[i] * faktor * blende)))
    return ton.tobytes()


def speichern(pcm, ziel):
    with tempfile.NamedTemporaryFile(suffix=".pcm") as roh:
        roh.write(pcm)
        roh.flush()
        subprocess.run(["ffmpeg", "-loglevel", "error", "-y", "-f", "s16le", "-ar", str(RATE), "-ac", "1", "-i", roh.name,
                        "-c:a", "aac", "-b:a", "64k", "-movflags", "+faststart", str(ziel)], check=True)


def main():
    saetze = alle_saetze() + namenssaetze()
    fehlend = [s for s in saetze if not (ORDNER / dateiname(s)).exists()]
    zeichen = sum(map(len, fehlend))
    print(f"{len(saetze)} Sätze, davon {len(fehlend)} neu ({zeichen} Zeichen)")
    if fehlend:
        freigabe = int(os.environ.get("FREIGEGEBENE_ZEICHEN") or 0)
        try:
            abo = json.loads(anfrage("/v1/user/subscription"))
            rest = abo["character_limit"] - abo["character_count"]
            anteil = zeichen / max(rest, 1)
            print(f"Bedarf höchstens {anteil:.0%} des Restguthabens")
            if anteil > HOECHSTANTEIL:
                print(f"::error::Kostenbremse: Bedarf über {HOECHSTANTEIL:.0%} des Restguthabens. Nichts erzeugt.")
                return 1
        except RuntimeError as fehler:
            if freigabe < zeichen:
                print(f"::error::Guthaben nicht lesbar und keine ausreichende Freigabe ({freigabe} von {zeichen} Zeichen). Nichts erzeugt. {fehler}")
                return 1
            print(f"Guthaben nicht lesbar, aber {freigabe} Zeichen sind freigegeben")
        modell = AGENTENMODELL
        try:
            sprechen("Huhu!", modell)
        except RuntimeError as fehler:
            print(f"::warning::{modell} geht hier nicht ({fehler}), nehme {ERSATZMODELL}")
            modell = ERSATZMODELL
        print("Modell:", modell)
        # Zwei Aufnahmen gleichzeitig, das erlaubt jeder Tarif. Jede ist sofort gespeichert und wird nie doppelt bezahlt.
        with ThreadPoolExecutor(2) as helfer:
            laeufe = helfer.map(lambda satz: speichern(aufbereiten(sprechen(satz, modell)), ORDNER / dateiname(satz)), fehlend)
            for nummer, _ in enumerate(laeufe, 1):
                if nummer % 50 == 0:
                    print(f"  {nummer}/{len(fehlend)}", flush=True)
    gueltig = {dateiname(s) for s in saetze}
    for alt in ORDNER.glob("lumi_*.m4a"):
        if alt.name not in gueltig:
            alt.unlink()
    return 0


if __name__ == "__main__":
    sys.exit(main())
