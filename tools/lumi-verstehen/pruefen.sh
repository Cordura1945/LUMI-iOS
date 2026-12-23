#!/usr/bin/env bash
# Prüft Lumis Offline-Verstehen ohne Mac: baut nur die Dialogregeln unter Linux und führt ihre Unit-Tests aus.
set -euo pipefail
WURZEL=$(cd "$(dirname "$0")/../.." && pwd)
PAKET=$(mktemp -d)
mkdir -p "$PAKET/Sources/LUMI" "$PAKET/Tests/LUMITests"
cp "$WURZEL"/LUMI/Core/Realtime/{Heard,LocalLumiDialogue,LumiToolCall,LumiNames}.swift "$WURZEL"/LUMI/Core/LocalAI/LumiReplyGuard.swift \
   "$WURZEL"/LUMI/Core/Puppet/LumiFigureCommands.swift "$PAKET/Sources/LUMI/"
# Unter Linux gibt es weder CryptoKit noch das App-Bundle: Aufnahmen gelten als vorhanden, das Drehbuch kommt aus dem Repo.
python3 -I - "$WURZEL" "$PAKET" <<'PY'
import pathlib, re, sys
wurzel, paket = map(pathlib.Path, sys.argv[1:])
text = (wurzel / "LUMI/Core/Realtime/LumiScript.swift").read_text()
text = text.replace("import CryptoKit\n", "")
text = re.sub(r"let digest = .*", 'let digest = sentence', text)
text = re.sub(r"Bundle\.main\.url\(forResource: fileName, withExtension: \"json\"\)",
              f'Optional(URL(fileURLWithPath: "{wurzel}/LUMI/Resources/Stimme/lumi_stimme.json"))', text)
text = re.sub(r"bundle\.url\(forResource: recordingName\(for: sentence\), withExtension: \"m4a\"\)", 'URL(string: "file:///aufnahme")', text)
(paket / "Sources/LUMI/LumiScript.swift").write_text(text)
datei = paket / "Sources/LUMI/LumiNames.swift"
datei.write_text(datei.read_text().replace('Bundle.main.url(forResource: fileName, withExtension: "json")',
                                           f'Optional(URL(fileURLWithPath: "{wurzel}/LUMI/Resources/Stimme/lumi_namen.json"))'))
# Zwei Aufzählungen aus Dateien, die sonst Apple-Frameworks brauchen
puppen = "import Foundation\n"
for datei in (wurzel / "LUMI/Core/Puppet").glob("*.swift"):
    for name in ("LumiPuppetMood", "LumiPuppetTrigger"):
        if fund := re.search(rf"^enum {name}\b.*?^}}", datei.read_text(), re.S | re.M):
            puppen += "\n" + fund.group(0) + "\n"
(paket / "Sources/LUMI/LumiPuppetTypes.swift").write_text(puppen)
places = (wurzel / "LUMI/Features/Intro/LumiPlaces.swift").read_text()
cases = re.search(r"enum LumiPlace:.*?var id", places, re.S).group(0).rsplit("var id", 1)[0]
(paket / "Sources/LUMI/LumiPlace.swift").write_text("import Foundation\n\n" + cases.replace(", Identifiable", "") + "\n    init?(spoken: String) { self.init(rawValue: spoken) }\n}\n")
PY
cp "$WURZEL"/LUMITests/{ChildWishTests,LocalLumiDialogueTests,LumiNamesTests}.swift "$PAKET/Tests/LUMITests/"
cat > "$PAKET/Package.swift" <<'SWIFT'
// swift-tools-version: 5.9
import PackageDescription
let package = Package(name: "LUMI", targets: [.target(name: "LUMI"), .testTarget(name: "LUMITests", dependencies: ["LUMI"])])
SWIFT
swift test --package-path "$PAKET" 2>&1 | sed "s/\x1b\[[0-9;]*m//g" | grep -E "error:|Executed|failed" | sort -u | tail -80
exit "${PIPESTATUS[0]}"
