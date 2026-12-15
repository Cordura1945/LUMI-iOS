#!/usr/bin/env python3
"""Erzeugt die Audiodateien der Nest-Geschichten einmalig mit Lumis Stimme (OpenAI Text-to-Speech).

Läuft nur im GitHub-Workflow „Geschichten-Audio erzeugen“. Verschickt werden ausschließlich die
fest geschriebenen Geschichtentexte aus LUMI/Resources/Stories/stories.json, niemals Kinderdaten.
Der API-Schlüssel kommt aus dem Repo-Secret OPENAI_API_KEY und landet nie in der App.

Eine Geschichte wird nur neu erzeugt, wenn sich Text, Stimme, Modell oder Sprechanweisung geändert
haben (Prüfsumme in tools/story-audio/manifest.json) oder wenn --force übergeben wird.
"""

import argparse
import hashlib
import json
import os
import subprocess
import sys
import tempfile
import time
import urllib.error
import urllib.request
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parents[2]
STORIES_FILE = REPO_ROOT / "LUMI" / "Resources" / "Stories" / "stories.json"
AUDIO_DIR = REPO_ROOT / "LUMI" / "Resources" / "Stories"
MANIFEST_FILE = Path(__file__).resolve().parent / "manifest.json"

API_URL = "https://api.openai.com/v1/audio/speech"
MODEL = os.environ.get("LUMI_TTS_MODEL", "gpt-4o-mini-tts")
# Gleiche Stimme wie Lumis Standardstimme im Live-Gespräch („Hell & kindlich“ → coral).
VOICE = os.environ.get("LUMI_TTS_VOICE", "coral")
INSTRUCTIONS = (
    "Du bist Lumi, eine kleine, niedliche, warmherzige Eule mit heller Stimme, und erzählst einem Kind zwischen zwei und sieben Jahren "
    "eine Gute-Nacht-Geschichte auf Deutsch. Sprich ruhig, langsam, leise und liebevoll, mit hörbaren, "
    "sanften Pausen nach jedem Satz. Lautmalereien wie „Summ, summ“ oder „Tapp, tapp“ klingen leise und "
    "verspielt. Stimmen von Tieren nur ganz zart andeuten, nie laut oder aufgeregt. Zum Ende der Geschichte "
    "wirst du immer langsamer, leiser und schläfriger."
)

SAMPLE_RATE = 24_000          # PCM-Ausgabe der API: 24 kHz, 16 Bit, mono, little-endian
# Lumis Stimme klingt hoch und niedlich: +7 Halbtöne bei gleichem Tempo (von Hans gewählt).
# Muss zu `RealtimeAudioPipeline.voicePitchCents` (700 Cent) in der App passen.
PITCH_SEMITONES = 7
PITCH_RATIO = 2 ** (PITCH_SEMITONES / 12)
BYTES_PER_SECOND = SAMPLE_RATE * 2
LEAD_IN_SECONDS = 0.8
PARAGRAPH_PAUSE_SECONDS = 1.1
TAIL_SECONDS = 2.0


def silence(seconds: float) -> bytes:
    return bytes(int(BYTES_PER_SECOND * seconds) // 2 * 2)


def fingerprint(story: dict) -> str:
    payload = json.dumps(
        {
            "model": MODEL,
            "voice": VOICE,
            "instructions": INSTRUCTIONS,
            "title": story["title"],
            "paragraphs": story["paragraphs"],
            "pause": PARAGRAPH_PAUSE_SECONDS,
            "pitch": PITCH_SEMITONES,
        },
        ensure_ascii=False,
        sort_keys=True,
    )
    return hashlib.sha256(payload.encode("utf-8")).hexdigest()


def speak(text: str, api_key: str) -> bytes:
    body = json.dumps(
        {
            "model": MODEL,
            "voice": VOICE,
            "input": text,
            "instructions": INSTRUCTIONS,
            "response_format": "pcm",
        }
    ).encode("utf-8")
    request = urllib.request.Request(
        API_URL,
        data=body,
        headers={"Authorization": f"Bearer {api_key}", "Content-Type": "application/json"},
        method="POST",
    )
    for attempt in range(1, 5):
        try:
            with urllib.request.urlopen(request, timeout=180) as response:
                audio = response.read()
            if len(audio) < BYTES_PER_SECOND // 2:
                raise RuntimeError(f"Antwort zu kurz ({len(audio)} Bytes)")
            return audio[: len(audio) // 2 * 2]
        except urllib.error.HTTPError as error:
            detail = error.read().decode("utf-8", "replace")[:300]
            if error.code in (429, 500, 502, 503, 504) and attempt < 4:
                print(f"  HTTP {error.code}, neuer Versuch in {attempt * 5} s …", flush=True)
                time.sleep(attempt * 5)
                continue
            raise RuntimeError(f"OpenAI antwortet mit HTTP {error.code}: {detail}") from None
        except (urllib.error.URLError, TimeoutError, RuntimeError) as error:
            if attempt < 4:
                print(f"  Fehler ({error}), neuer Versuch in {attempt * 5} s …", flush=True)
                time.sleep(attempt * 5)
                continue
            raise
    raise RuntimeError("Sprachausgabe fehlgeschlagen")


def pitch_filter() -> str:
    if PITCH_SEMITONES == 0:
        return "anull"
    return f"asetrate={SAMPLE_RATE * PITCH_RATIO:.3f},aresample={SAMPLE_RATE},atempo={1 / PITCH_RATIO:.6f}"


def encode(pcm: bytes, target: Path) -> None:
    with tempfile.NamedTemporaryFile(suffix=".pcm", delete=False) as raw:
        raw.write(pcm)
        raw_path = raw.name
    try:
        subprocess.run(
            [
                "ffmpeg", "-hide_banner", "-loglevel", "error", "-y",
                "-f", "s16le", "-ar", str(SAMPLE_RATE), "-ac", "1", "-i", raw_path,
                # Tonhöhe anheben (Tempo bleibt gleich), dann ruhige Gute-Nacht-Lautstärke,
                # gleichmäßig über alle drei Geschichten
                "-af", pitch_filter() + ",loudnorm=I=-21:TP=-3:LRA=9",
                "-ar", str(SAMPLE_RATE), "-ac", "1",
                "-c:a", "aac", "-b:a", "64k", "-movflags", "+faststart",
                str(target),
            ],
            check=True,
        )
    finally:
        os.unlink(raw_path)


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--force", action="store_true", help="alle Geschichten neu erzeugen")
    arguments = parser.parse_args()

    api_key = os.environ.get("OPENAI_API_KEY", "").strip()
    if not api_key:
        print("::error::Repo-Secret OPENAI_API_KEY fehlt.", file=sys.stderr)
        return 1

    stories = json.loads(STORIES_FILE.read_text(encoding="utf-8"))["stories"]
    manifest = json.loads(MANIFEST_FILE.read_text(encoding="utf-8")) if MANIFEST_FILE.exists() else {}
    changed = False

    for story in stories:
        story_id = story["id"]
        target = AUDIO_DIR / f"story_{story_id}.m4a"
        digest = fingerprint(story)
        if not arguments.force and target.exists() and manifest.get(story_id, {}).get("sha256") == digest:
            print(f"{story_id}: unverändert, wird übersprungen")
            continue

        print(f"{story_id}: {len(story['paragraphs'])} Absätze werden gesprochen …", flush=True)
        pcm = bytearray(silence(LEAD_IN_SECONDS))
        for index, paragraph in enumerate(story["paragraphs"]):
            print(f"  Absatz {index + 1}/{len(story['paragraphs'])}", flush=True)
            if index > 0:
                pcm += silence(PARAGRAPH_PAUSE_SECONDS)
            pcm += speak(paragraph, api_key)
        pcm += silence(TAIL_SECONDS)

        encode(bytes(pcm), target)
        seconds = round(len(pcm) / BYTES_PER_SECOND, 1)
        manifest[story_id] = {"sha256": digest, "seconds": seconds, "model": MODEL, "voice": VOICE}
        changed = True
        print(f"{story_id}: {seconds} s → {target.relative_to(REPO_ROOT)} ({target.stat().st_size // 1024} KB)")

    known = {story["id"] for story in stories}
    for story_id in list(manifest):
        if story_id not in known:
            del manifest[story_id]
            stale = AUDIO_DIR / f"story_{story_id}.m4a"
            if stale.exists():
                stale.unlink()
            changed = True

    if changed:
        MANIFEST_FILE.write_text(json.dumps(manifest, ensure_ascii=False, indent=2, sort_keys=True) + "\n", encoding="utf-8")
    return 0


if __name__ == "__main__":
    sys.exit(main())
