#!/usr/bin/env python3
"""Vergleicht die lokalen Sprachmodelle mit genau dem Prompt der App (lumi_lokal.json).

Läuft in CI auf einem Linux-Rechner. Die Zeiten sagen nichts über ein iPhone aus,
nur das Verhältnis der Modelle zueinander und die Sprachqualität sind brauchbar.
"""
import hashlib
import json
import pathlib
import subprocess
import sys
import time
import urllib.request

ROOT = pathlib.Path(__file__).resolve().parents[2]
PROMPT = json.loads((ROOT / "LUMI/Resources/LocalAI/lumi_lokal.json").read_text())
KANDIDATEN = [
    ("qwen3-0.6b", "ggml-org/Qwen3-0.6B-GGUF", ["Q4_K_M", "Q4_0", "Q8_0"], "qwen3"),
    ("gemma3-1b", "ggml-org/gemma-3-1b-it-GGUF", ["Q4_K_M"], "gemma3"),
    ("qwen3-1.7b", "ggml-org/Qwen3-1.7B-GGUF", ["Q4_K_M"], "qwen3"),
]
# Dieselben Wissenskarten wie in LocalLumiDialogue.swift
WISSEN = {
    "Warum sieht der Mond aus wie eine Banane?": "Der Mond ist immer rund, aber die Sonne beleuchtet nur eine Seite. Sehen wir davon einen schmalen Streifen, sieht er aus wie eine Banane.",
    "Was frisst ein Frosch?": "Frösche fressen kleine Tiere wie Fliegen, Käfer und Würmer.",
    "Warum haben Igel Stacheln?": "Die Stacheln schützen den Igel. Wenn er sich zu einer Kugel rollt, mag ihn niemand anfassen.",
    "Wie viele Sterne gibt es?": "Sterne sind weit entfernte Sonnen. Es gibt so viele, dass niemand sie alle zählen kann.",
}
VARIANTEN = ["ohne", "system", "frage"]
# Reisen, Nest-Geschichte und Gute Nacht beantwortet die App selbst; das Modell sieht diese Sätze nie.
SAETZE = [
    "Ich mag den dunklen Wald nicht",
    "Warum sieht der Mond aus wie eine Banane?",
    "Warum haben Igel Stacheln?",
    "Bist du meine Freundin?",
    "Mein Turm ist umgefallen",
    "Was frisst ein Frosch?",
    "Wie viele Sterne gibt es?",
    "Ich will gar nichts machen",
]


def rendern(vorlage, satz, variante):
    system = PROMPT["system"].replace("{{alter}}", "4")
    wissen = WISSEN.get(satz)
    if wissen and variante == "system":
        system += f"\n\nDas weißt du sicher: {wissen}"
    if wissen and variante == "frage":
        satz = f"{wissen}\n\nErklär mir das kurz: {satz}"
    if vorlage == "qwen3":
        text = f"<|im_start|>system\n{system}<|im_end|>\n"
        leer = "<think>\n\n</think>\n\n"
        for b in PROMPT["examples"]:
            text += f"<|im_start|>user\n{b['kind']}<|im_end|>\n<|im_start|>assistant\n{b['lumi']}<|im_end|>\n"
        return text + f"<|im_start|>user\n{satz}<|im_end|>\n<|im_start|>assistant\n{leer}"
    text, erster = "", True
    for b in PROMPT["examples"] + [{"kind": satz}]:
        kopf = system + "\n\n" if erster else ""
        erster = False
        text += f"<start_of_turn>user\n{kopf}{b['kind']}<end_of_turn>\n<start_of_turn>model\n"
        if "lumi" in b:
            text += b["lumi"] + "<end_of_turn>\n"
    return text


def holen(url, headers=None):
    return urllib.request.urlopen(urllib.request.Request(url, headers=headers or {}), timeout=60)


def main(server, ziel):
    ziel = pathlib.Path(ziel)
    ziel.mkdir(exist_ok=True)
    for kurz, repo, quants, vorlage in KANDIDATEN:
        info = json.load(holen(f"https://huggingface.co/api/models/{repo}"))
        baum = json.load(holen(f"https://huggingface.co/api/models/{repo}/tree/main"))
        dateien = {d["path"]: d for d in baum if d["path"].endswith(".gguf")}
        print(f"\n### {kurz}: {repo} @ {info['sha']}  Lizenz: {(info.get('cardData') or {}).get('license')}")
        for pfad, d in dateien.items():
            print(f"   {pfad}  {d['size']}  sha256={d.get('lfs', {}).get('oid')}")
        name = next(p for q in quants for p in dateien if q in p and "mmproj" not in p)
        datei = ziel / name
        subprocess.run(["curl", "-sSfL", "-o", datei, f"https://huggingface.co/{repo}/resolve/{info['sha']}/{name}"], check=True)
        summe = hashlib.sha256()
        with open(datei, "rb") as f:
            while block := f.read(1 << 22):
                summe.update(block)
        assert summe.hexdigest() == dateien[name]["lfs"]["oid"], "Prüfsumme falsch"
        print(f"   gewählt: {name} (Prüfsumme stimmt)")

        prozess = subprocess.Popen(
            [server, "-m", datei, "-c", "2048", "--port", "8099", "-t", "4", "-np", "1"],
            stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        try:
            for _ in range(120):
                try:
                    holen("http://127.0.0.1:8099/health")
                    break
                except Exception:
                    time.sleep(1)
            s = PROMPT["sampling"]
            laeufe = [(satz, v) for satz in SAETZE for v in (VARIANTEN if satz in WISSEN else ["ohne"])]
            for satz, variante in laeufe:
                for saat in (1, 2, 3):
                    koerper = {"prompt": rendern(vorlage, satz, variante), "n_predict": s["maxTokens"], "seed": saat,
                               "temperature": s["temperature"], "top_k": s["topK"], "top_p": s["topP"],
                               "min_p": s["minP"], "repeat_penalty": s["repeatPenalty"], "cache_prompt": True}
                    antwort = json.load(urllib.request.urlopen(urllib.request.Request(
                        "http://127.0.0.1:8099/completion", json.dumps(koerper).encode(),
                        {"Content-Type": "application/json"}), timeout=300))
                    t = antwort["timings"]
                    if saat == 1:
                        print(f" > {satz}  [Wissen: {variante}]")
                    print(f"     [{t['predicted_per_second']:.0f} T/s] {antwort['content'].strip()!r}")
            speicher = [z for z in pathlib.Path(f"/proc/{prozess.pid}/status").read_text().splitlines() if "VmHWM" in z]
            print("   Speicher (Linux, Spitze):", speicher)
        finally:
            prozess.terminate()
            prozess.wait()
        datei.unlink()


if __name__ == "__main__":
    main(sys.argv[1], sys.argv[2])
