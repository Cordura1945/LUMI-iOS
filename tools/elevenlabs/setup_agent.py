#!/usr/bin/env python3
"""Richtet Lumis ElevenLabs-Agenten ein oder aktualisiert ihn (idempotent).

- Legt die Client-Tools an bzw. aktualisiert sie (Name ist der Schlüssel).
- Legt den Agenten „Lumi“ an bzw. aktualisiert ihn: deutscher System-Prompt aus lumi_prompt.md,
  Stimme, Datenschutz (keine Audioaufnahmen, Transkripte schnell gelöscht), Token-Pflicht.
- Schreibt die IDs nach tools/elevenlabs/agent.json (keine Geheimnisse).

Aufruf:  ELEVENLABS_API_KEY=… python3 -I tools/elevenlabs/setup_agent.py [--voice-id ID]
Der Schlüssel kommt nur aus der Umgebung und wird nirgends gespeichert.
"""

import argparse
import json
import os
import sys
import urllib.error
import urllib.request
from pathlib import Path

HERE = Path(__file__).resolve().parent
PROMPT_FILE = HERE / "lumi_prompt.md"
STATE_FILE = HERE / "agent.json"
API = "https://api.elevenlabs.io"

AGENT_NAME = "Lumi – Kinder-Eule"
LLM = "claude-haiku-5-5"
TTS_MODEL = "eleven_v4_turbo"
FIRST_MESSAGE = (
    "Huhu! Ich bin Lumi, die kleine Eule mit der Laterne. Schön, dass du da bist! "
    "Möchtest du eine Geschichte hören, ein Rätsel raten oder einfach mit mir plaudern?"
)

# Gleiche Werkzeuge wie in LumiToolParser (App). Nur Bildschirm-Signale, keine Daten verlassen die App.
TOOLS = [
    {
        "name": "set_mood",
        "description": "Wechselt Lumis Animation passend zur Stimmung.",
        "expects_response": False,
        "properties": {
            "mood": {
                "type": "string",
                "description": "Lumis Stimmung",
                "enum": ["hello", "listening", "speaking", "thinking", "happy", "comfort", "sleepy"],
            }
        },
        "required": ["mood"],
    },
    {
        "name": "lumi_bewegung",
        "description": (
            "Lässt Lumi sich sichtbar bewegen (3D-Figur). Eine einzelne Bewegung mit bewegung. "
            "Für mehrere Schritte hintereinander bewegung=folge und befehl als kurzer deutscher Satz, "
            "z. B. \"hüpf zweimal nach links, dreh dich und flieg nach oben\". "
            "Aufrufen, wenn das Kind darum bittet, und ab und zu von selbst, wenn es passt."
        ),
        "expects_response": False,
        "properties": {
            "bewegung": {
                "type": "string",
                "description": "Welche Bewegung (folge = mehrere Schritte aus befehl)",
                "enum": [
                    "folge", "drehen", "fliegen", "rundflug", "huepfen", "links_huepfen", "rechts_huepfen",
                    "zur_mitte_huepfen", "fluegel_schlagen", "winken", "nicken", "kopf_schuetteln", "blinzeln",
                    "zuhoeren", "kuscheln", "troesten", "abheben", "landen", "nach_oben", "nach_unten",
                    "nach_links", "nach_rechts", "zur_mitte", "nickerchen", "licht_an", "licht_aus",
                ],
            },
            "befehl": {
                "type": "string",
                "description": "Nur bei bewegung=folge: Schritte als kurzer deutscher Satz, höchstens 160 Zeichen",
            },
        },
        "required": ["bewegung"],
    },
    {
        "name": "lumi_gefuehl",
        "description": (
            "Zeigt Lumis Gefühl mit Gesicht und Körper und hält es, während sie spricht. "
            "ruhig beendet das Gefühl. Stärke 0.2 (leicht) bis 1 (deutlich)."
        ),
        "expects_response": False,
        "properties": {
            "gefuehl": {
                "type": "string",
                "description": "Gefühl",
                "enum": ["froh", "traurig", "staunen", "wuetend", "aengstlich", "lieb", "ruhig"],
            },
            "staerke": {
                "type": "number",
                "description": "Stärke von 0.2 bis 1, meist 0.5 bis 0.8",
            },
            "zweites_gefuehl": {
                "type": "string",
                "description": "Optional: ein zweites Gefühl, das sich fließend mit dem ersten mischt (z. B. traurig + lieb)",
                "enum": ["froh", "traurig", "staunen", "wuetend", "aengstlich", "lieb"],
            },
            "mischung": {
                "type": "number",
                "description": "Anteil des zweiten Gefühls von 0.1 bis 0.9, ohne Angabe halb und halb",
            },
        },
        "required": ["gefuehl"],
    },
    {
        "name": "lumi_verhalten",
        "description": (
            "Ein ganzer, gefühlvoller Ablauf aus Blick, Gefühl, Bewegung und Licht. Rufe es auf, BEVOR du antwortest, "
            "wenn das Kind etwas Gefühlvolles sagt: liebgehabt (\"Ich hab dich lieb\"), mitgefuehl (traurig, allein, "
            "niemand spielt mit mir), beruhigen (Angst), kichern (\"Du bist lustig\"), mitmuede (müde, Zimmer wird gedimmt), "
            "stolz (\"Kannst du fliegen?\"), staunen, nachdenken, freudensprung (große Freude), aufmerksam (zuhören)."
        ),
        "expects_response": False,
        "properties": {
            "verhalten": {
                "type": "string",
                "description": "Welcher Ablauf",
                "enum": [
                    "liebgehabt", "mitgefuehl", "beruhigen", "kichern", "mitmuede",
                    "stolz", "staunen", "nachdenken", "freudensprung", "aufmerksam",
                ],
            },
        },
        "required": ["verhalten"],
    },
    {
        "name": "lumi_welt",
        "description": (
            "Fliegt mit dem Kind wirklich in eine Spielwelt oder zurück nach Hause; die App zeigt den Flug und wechselt "
            "den Ort. Rufe es auf, sobald das Kind in eine Welt möchte oder deinem Vorschlag zustimmt: wolkenland "
            "(Bewegungsspiele, Wolken sammeln), fluesterwald (leises Hör-Rätsel), maerchendorf (Märchen aus drei Bildern), "
            "geheimes_baumhaus (Fernrohr, Wolkentiere), baumhaus (nach Hause). Sag vorher höchstens einen kurzen Satz. "
            "Beim Ankommen bekommst du einen Hinweis und erzählst dann, wo ihr seid und was man dort machen kann."
        ),
        "expects_response": True,
        "properties": {
            "welt": {
                "type": "string",
                "description": "Wohin ihr fliegt",
                "enum": ["wolkenland", "fluesterwald", "maerchendorf", "geheimes_baumhaus", "baumhaus"],
            },
        },
        "required": ["welt"],
    },
    {
        "name": "set_story_title",
        "description": "Merkt sich den Titel der gerade erfundenen Geschichte für die Eltern.",
        "expects_response": False,
        "properties": {"title": {"type": "string", "description": "Titel, höchstens 60 Zeichen"}},
        "required": ["title"],
    },
    {
        "name": "remember_fact",
        "description": "Merkt sich einen kleinen, harmlosen Fakt über das Kind (höchstens 4 Wörter, z. B. \"Mag Igel\"). Niemals Namen, Orte, Schule, Kindergarten, Telefonnummern, Gesundheit oder Geheimnisse.",
        "expects_response": True,
        "properties": {"fact": {"type": "string", "description": "Höchstens 4 Wörter"}},
        "required": ["fact"],
    },
    {
        "name": "alert_parents",
        "description": "PFLICHT, wenn das Kind von Schmerzen, Verletzungen, Gefahr oder großer Angst erzählt. Zeigt einen ruhigen Hinweis für die Eltern.",
        "expects_response": True,
        "properties": {
            "reason_category": {
                "type": "string",
                "description": "Art der Sorge",
                "enum": ["pain", "danger", "fear", "other"],
            },
            "short_note": {"type": "string", "description": "Sachliche Notiz für die Eltern, höchstens 160 Zeichen"},
        },
        "required": ["reason_category", "short_note"],
    },
    {
        "name": "play_nest_story",
        "description": "Startet eine fertig aufgenommene Gute-Nacht-Geschichte aus Lumis Nest. Danach endet das Gespräch und Lumi schläft ein. Nur aufrufen, wenn das Kind eine Gute-Nacht-Geschichte oder Nest-Geschichte hören möchte.",
        "expects_response": True,
        "properties": {
            "story": {
                "type": "string",
                "description": "Welche Geschichte; any, wenn das Kind keine bestimmte möchte",
                "enum": ["fips", "wilma", "ida", "any"],
            }
        },
        "required": ["story"],
    },
    {
        "name": "trigger_goodnight",
        "description": "Startet die ruhige Verabschiedung und beendet das Gespräch sanft. Aufrufen, wenn das Kind Gute Nacht oder Tschüss sagt oder die Zeit um ist.",
        "expects_response": True,
        "properties": {},
        "required": [],
    },
]


def request(method: str, path: str, key: str, body=None):
    data = json.dumps(body).encode("utf-8") if body is not None else None
    req = urllib.request.Request(
        API + path,
        data=data,
        method=method,
        headers={"xi-api-key": key, "Content-Type": "application/json", "Accept": "application/json"},
    )
    try:
        with urllib.request.urlopen(req, timeout=60) as response:
            raw = response.read()
            return json.loads(raw) if raw else {}
    except urllib.error.HTTPError as error:
        detail = error.read().decode("utf-8", "replace")[:600]
        raise SystemExit(f"{method} {path}: HTTP {error.code}: {detail}") from None


def tool_config(tool: dict) -> dict:
    return {
        "tool_config": {
            "type": "client",
            "name": tool["name"],
            "description": tool["description"],
            "expects_response": tool["expects_response"],
            "response_timeout_secs": 5 if tool["expects_response"] else 1,
            "parameters": {"type": "object", "properties": tool["properties"], "required": tool["required"]},
        }
    }


def sync_tools(key: str) -> dict:
    existing = {}
    for item in request("GET", "/v1/convai/tools", key).get("tools", []):
        config = item.get("tool_config", {})
        if config.get("type") == "client":
            existing.setdefault(config.get("name"), item["id"])
    ids = {}
    for tool in TOOLS:
        body = tool_config(tool)
        if tool["name"] in existing:
            tool_id = existing[tool["name"]]
            request("PATCH", f"/v1/convai/tools/{tool_id}", key, body)
        else:
            tool_id = request("POST", "/v1/convai/tools", key, body)["id"]
        ids[tool["name"]] = tool_id
        print(f"Tool {tool['name']}: {tool_id}")
    return ids


def agent_body(voice_id: str, tool_ids: dict) -> dict:
    return {
        "name": AGENT_NAME,
        "conversation_config": {
            "agent": {
                "first_message": FIRST_MESSAGE,
                "language": "de",
                "dynamic_variables": {
                    "dynamic_variable_placeholders": {
                        "child_age": "4",
                        "age_style": "Erzähle einfach und lebendig.",
                        "child_topics": "alles, was das Kind spannend findet",
                    }
                },
                "prompt": {
                    "prompt": PROMPT_FILE.read_text(encoding="utf-8"),
                    "llm": LLM,
                    "temperature": 0.7,
                    "tool_ids": list(tool_ids.values()),
                },
            },
            "tts": {
                "model_id": TTS_MODEL,
                "voice_id": voice_id,
                "stability": 0.5,
                "speed": 0.95,
            },
            "turn": {
                # Kinder brauchen etwas länger für ihre Antwort
                "turn_timeout": 10,
                "silence_end_call_timeout": -1,
            },
            "conversation": {"max_duration_seconds": 1800},
        },
        "platform_settings": {
            # Gespräch nur mit kurzlebigem Token vom eigenen Server
            "auth": {"enable_auth": True},
            # Die App darf nur Stimme (Mini/Milly aus dem Elternbereich), Sprechtempo und den ersten Satz wählen, nie den Prompt.
            "overrides": {"conversation_config_override": {
                "tts": {"voice_id": True, "speed": True},
                # Beim Ankommen in einer Spielwelt beginnt die App mit einem eigenen ersten Satz.
                "agent": {"first_message": True},
            }},
            "privacy": {
                "record_voice": False,
                # Mit Zero-Retention speichert ElevenLabs nichts (die API verlangt dann -1); sonst 1 Tag.
                "retention_days": -1 if ZERO_RETENTION else 1,
                "delete_audio": True,
                "delete_transcript_and_pii": True,
                "zero_retention_mode": ZERO_RETENTION,
            },
        },
    }


ZERO_RETENTION = True


def main() -> int:
    global ZERO_RETENTION
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--voice-id", help="ElevenLabs-Voice-ID für Lumi (sonst aus agent.json)")
    parser.add_argument("--no-zero-retention", action="store_true", help="falls der Tarif den Zero-Retention-Modus nicht erlaubt")
    args = parser.parse_args()

    key = os.environ.get("ELEVENLABS_API_KEY", "").strip()
    if not key:
        print("ELEVENLABS_API_KEY fehlt.", file=sys.stderr)
        return 1
    ZERO_RETENTION = not args.no_zero_retention

    state = json.loads(STATE_FILE.read_text(encoding="utf-8")) if STATE_FILE.exists() else {}
    voice_id = args.voice_id or state.get("voice_id")
    if not voice_id:
        print("Keine Stimme: --voice-id angeben.", file=sys.stderr)
        return 1

    tool_ids = sync_tools(key)
    body = agent_body(voice_id, tool_ids)
    agent_id = state.get("agent_id")
    if agent_id:
        request("PATCH", f"/v1/convai/agents/{agent_id}", key, body)
        print(f"Agent aktualisiert: {agent_id}")
    else:
        agent_id = request("POST", "/v1/convai/agents/create", key, body)["agent_id"]
        print(f"Agent angelegt: {agent_id}")

    state.update({"agent_id": agent_id, "voice_id": voice_id, "llm": LLM, "tts_model": TTS_MODEL, "tool_ids": tool_ids})
    STATE_FILE.write_text(json.dumps(state, ensure_ascii=False, indent=2, sort_keys=True) + "\n", encoding="utf-8")
    return 0


if __name__ == "__main__":
    sys.exit(main())
