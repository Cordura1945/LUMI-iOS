"""Alle festen Sätze der Offline-Lumi aus lumi_stimme.json (gleiche Reihenfolge und Dateinamen wie LumiScript.swift)."""
import hashlib
import json
from pathlib import Path

WURZEL = Path(__file__).resolve().parents[2]
ORDNER = WURZEL / "LUMI" / "Resources" / "Stimme"
DREHBUCH = ORDNER / "lumi_stimme.json"
NAMEN = ORDNER / "lumi_namen.json"


def alle_saetze() -> list[str]:
    d = json.loads(DREHBUCH.read_text(encoding="utf-8"))
    saetze = [s for v in d["zeilen"].values() for s in v]
    saetze += [s for t in d["themen"] for s in t["antworten"]]
    for buch in d["raetsel"].values():
        for r in buch:
            saetze += [r["frage"], r["tipp"], r["richtig"], r["loesung"]]
    m = d["maerchen"]
    saetze += [m["anfang"], m["ende"], m["fehlt"]]
    saetze += [teil.replace("{}", ding) for teil in m["teile"] for ding in m["dinge"]]
    saetze += [d["fernrohr"]["satz"].replace("{}", tier) for tier in d["fernrohr"]["tiere"]]
    return list(dict.fromkeys(saetze))


def namenssaetze() -> list[str]:
    """„Huhu, Mia!“ usw. für einen Vorrat häufiger Vornamen (kein Bezug zu einzelnen Kindern)"""
    d = json.loads(NAMEN.read_text(encoding="utf-8"))
    return [d["ohne_namen"]] + [satz.replace("{}", name) for satz in d["saetze"].values() for name in d["namen"]]


def dateiname(satz: str) -> str:
    return "lumi_" + hashlib.sha256(satz.encode("utf-8")).hexdigest()[:16] + ".m4a"


if __name__ == "__main__":
    s = alle_saetze() + namenssaetze()
    print(len(s), "Sätze,", sum(map(len, s)), "Zeichen, längster", max(map(len, s)))
