#!/usr/bin/env bash
# Compile-Check unter Linux gegen das Darwin-SDK von xtool (kein Mac nötig).
#
#   scripts/xtool-check.sh            # Kit + App + Unit-Tests bauen, UI-Tests typchecken
#   scripts/xtool-check.sh uitests    # nur die UI-Tests typchecken (schnell)
#
# 1. `swift build --swift-sdk arm64-apple-ios --build-tests` baut FuellhornKit,
#    die App und die Unit-Tests für iOS (arm64, Gerät).
# 2. Die XCUITest-Quellen (Tests/FuellhornUITests) gehören nicht ins SwiftPM-Paket –
#    `swift test` würde sie sonst auf macOS ausführen wollen. Sie werden deshalb direkt
#    per `swiftc -typecheck` gegen iPhoneOS-SDK + XCTest/XCUIAutomation-Frameworks geprüft.
#
# AUSFÜHREN lassen sich weder Unit- noch UI-Tests unter Linux – das macht die CI auf macOS.
#
# Voraussetzungen (Pfade per Umgebungsvariable überschreibbar):
#   SWIFT_TOOLCHAIN  Swift-Toolchain für Linux (bin-Verzeichnis), passend zum Darwin-SDK
#   DARWIN_SDK       von `xtool setup` installiertes darwin.artifactbundle
#   MACRO_PLUGINS    Leerzeichen-getrennte `-load-plugin-executable`-Werte für die
#                    SwiftData-/Foundation-Makros (Apple liefert SwiftDataMacros nur
#                    closed-source mit Xcode; ohne eigene Plugins scheitert @Model/#Predicate)
#   FAKEBIN          Verzeichnis mit Stub-`codesign` (xtool-Setup), wird vorn in PATH gehängt
#   CPUS             CPU-Liste für taskset (Standard 0-7)
set -euo pipefail

mode="${1:-all}"
repo="$(cd "$(dirname "$0")/.." && pwd)"

SWIFT_TOOLCHAIN="${SWIFT_TOOLCHAIN:-/root/swift-tc/swift-6.4.3-RELEASE-ubuntu24.04/usr/bin}"
DARWIN_SDK="${DARWIN_SDK:-$HOME/.swiftpm/swift-sdks/darwin.artifactbundle}"
FAKEBIN="${FAKEBIN:-/root/xtool/fakebin}"
MACRO_PLUGINS="${MACRO_PLUGINS:-/root/xtool/sdmacros/.build/release/SwiftDataMacros#SwiftDataMacros /root/xtool/sdmacros/.build/release/FoundationMacros#FoundationMacros}"
CPUS="${CPUS:-0-7}"

export PATH="$FAKEBIN:$SWIFT_TOOLCHAIN:$PATH"
unset SDKROOT

run() {
    if command -v taskset >/dev/null; then taskset -c "$CPUS" "$@"; else "$@"; fi
}

typecheck_uitests() {
    local platform="$DARWIN_SDK/Developer/Platforms/iPhoneOS.platform"
    local sdk
    sdk="$(find "$platform/Developer/SDKs" -maxdepth 1 -name 'iPhoneOS[0-9]*.sdk' | sort -V | tail -1)"
    test -n "$sdk" || { echo "iPhoneOS-SDK nicht gefunden unter $platform" >&2; exit 1; }
    echo "▶ UI-Tests typchecken ($(basename "$sdk"))"
    run swiftc -typecheck -swift-version 5 \
        -sdk "$sdk" \
        -resource-dir "$DARWIN_SDK/Developer/Toolchains/XcodeDefault.xctoolchain/usr/lib/swift" \
        -target arm64-apple-ios17.0 \
        -F "$platform/Developer/Library/Frameworks" \
        -I "$platform/Developer/usr/lib" \
        -Xfrontend -enable-cross-import-overlays \
        "$repo"/Tests/FuellhornUITests/*.swift
    echo "✔ UI-Tests kompilieren"
}

build_package() {
    echo "▶ Kit, App und Unit-Tests für iOS bauen"
    local plugin_flags=()
    for plugin in $MACRO_PLUGINS; do
        plugin_flags+=(-Xswiftc -load-plugin-executable -Xswiftc "$plugin")
    done
    (cd "$repo" && run swift build --build-system native --swift-sdk arm64-apple-ios -j 8 --build-tests \
        "${plugin_flags[@]}")
    echo "✔ Paket kompiliert"
}

case "$mode" in
    all) build_package; typecheck_uitests ;;
    uitests) typecheck_uitests ;;
    *) echo "Nutzung: $0 [all|uitests]" >&2; exit 2 ;;
esac
