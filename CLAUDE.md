@AGENTS.md

# Zusätzlich für Claude

- Rolle: Rive CLI, Rendern, technische Prüfung, `.riv`-Export, iOS-Einbau, CI, .ipa (siehe AGENTS.md §2).
- Rive-Export braucht `rive login` mit Hans' Konto (Gerätecode, läuft nach Minuten ab). Code erst
  schicken, wenn Hans bereit ist; Login und `--publish` in einem Skript hintereinander ausführen.
- Animationsquellen (`tools/rive/erzeuger/`, `bilder/`, `scene.rml`) gehören in v2 ChatGPT. Nur nach
  Absprache in HANDOVER.md ändern; Prüfbefunde dort als offene Aufgabe für ChatGPT eintragen.
- GitHub-Workflows auf Branches nur per Dispatch (`ios-build.yml`, `ipa-build.yml`); `rive-check.yml` läuft bei Push.
- Release-Assets (Screenshots, .ipa, Rive-Vorschau) lassen sich per `gh api` laden, Actions-Artifacts nicht.
