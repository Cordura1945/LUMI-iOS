#!/usr/bin/env bash
# Baut llama.cpp für den iOS-Simulator (nur für Tests). Das offizielle Framework enthält nur echte iPhones.
# Gleicher Quellstand wie in Packages/LlamaRuntime/Package.swift. Die Test-IPA benutzt immer das offizielle Framework.
set -euo pipefail
WURZEL=$(cd "$(dirname "$0")/../.." && pwd)
ZIEL="$WURZEL/Packages/LlamaRuntime/llama.xcframework"
[ -d "$ZIEL" ] && { echo "Simulator-Framework ist schon da"; exit 0; }
STAND=$(sed -n 's#.*/releases/download/\(b[0-9]*\)/.*#\1#p' "$WURZEL/Packages/LlamaRuntime/Package.swift")
ARBEIT=$(mktemp -d)
git clone --quiet --depth 1 --branch "$STAND" https://github.com/ggml-org/llama.cpp "$ARBEIT/llama.cpp"
cd "$ARBEIT/llama.cpp"
./build-xcframework.sh ios-sim > "$ARBEIT/build.log" 2>&1 || { tail -60 "$ARBEIT/build.log"; exit 1; }
cp -R build-apple/llama.xcframework "$ZIEL"
ls "$ZIEL"
