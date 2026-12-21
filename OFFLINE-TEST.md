# Lumi Offline: Vergleichsbuild

Basis: `lumi-animation-v2` @ `c9ff4483ae03de51bfc25438da94300d9b17d7bb` (0.12.2, Build 20).
Nur dieser Testzweig verwendet den separaten Bundle-Identifier `de.lumi.app.offlinetest` und den Namen **Lumi Offline**, damit das Original daneben bleiben kann. Kein automatischer Wechsel zu ElevenLabs. Keine Änderungen an der Bühne oder den Assets.

Der erste Vergleich trennt die nötigen Schritte: deutsche On-Device-Spracherkennung über Apple Speech, begrenzte geprüfte Antworten und Aktionen, lokale deutsche Systemstimme. Es ist **noch kein allgemeines lokales Sprachmodell** integriert. Die Stimme ist nicht die ElevenLabs-Stimme. Falls das Gerät lokale deutsche Erkennung nicht anbietet oder verweigert, bricht der Sprachversuch mit Hinweis ab. Die vorhandenen Nest-Geschichten bleiben verfügbar.

## Abnahme auf einem echten iPhone
1. Test-App zusätzlich zum Original installieren; lokales Testprofil ohne echten Kindernamen verwenden. Noch keine Kinderaufnahmen.
2. App vollständig schließen, Flugmodus einschalten und WLAN deaktiviert lassen; App wieder öffnen.
3. Bewusst **Reden** wählen. Prüfen, ob Begrüßung und Antwort hörbar sind. Vor **Reden** und nach dem Stoppen darf das Mikrofon nicht aktiv sein.
4. Eine erwachsene Person sagt: „Lass uns in den Flüsterwald fliegen“, „Ich habe Angst vor dem dunklen Wald“, „Warum sieht der Mond aus wie eine Banane?“, „Erzähl mir eine Geschichte“ und „Gute Nacht“. Die bestehende Figur, Laterne, Reisen und Zeitlimits bleiben der Prüfmaßstab.
5. Dasselbe im ursprünglichen Build prüfen; Antwortzeit, Verständlichkeit und Stimme vergleichen. Ist offline keine Sprache verfügbar, darf kein Online-Ausweichweg angesprungen werden.
6. Auch nach dem Sperren oder Verlassen der App prüfen, dass die Aufnahme vorschriftsgemäß beendet wird.

## Zweiter Vergleich: ein wirklich generatives Modell
Zuerst Qwen3 1.7B Q4_K_M (~1,28 GB model file; ggml-org/Qwen3-1.7B-GGUF, Grundlage Qwen3 1.7B). Speicherverbrauch und Antwortzeit auf dem ältesten Zielgerät messen. Das Sprachmodell darf nur Antworten formulieren, keine freien Werkzeugaufrufe auslösen. Keine automatische Cloud-Ersatzroute und keine Modell-/Wissenspaket-Downloads als Reaktion auf einen Kindersatz. Erst am Gerät entscheiden, ob ein kleineres Modell nötig ist.
