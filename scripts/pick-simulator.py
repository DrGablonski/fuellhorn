#!/usr/bin/env python3
"""Wählt einen iPhone-Simulator mit der neuesten installierten iOS-Runtime.

Gibt die UDID auf stdout aus (Diagnose auf stderr). Nichts ist hart codiert:
Runtime und Gerät werden aus `xcrun simctl list -j` ermittelt; gibt es für die
neueste Runtime noch kein iPhone, wird eines angelegt.

Nutzung: scripts/pick-simulator.py   (nur auf macOS mit Xcode)
"""
import json
import re
import subprocess
import sys


def simctl(*args):
    return subprocess.run(["xcrun", "simctl", *args], check=True, capture_output=True, text=True).stdout


def version_key(version):
    return tuple(int(part) for part in re.findall(r"\d+", version))


def main():
    data = json.loads(simctl("list", "-j", "runtimes", "devices", "devicetypes"))

    runtimes = [
        r for r in data["runtimes"]
        if r.get("isAvailable") and (r.get("platform") == "iOS" or r["identifier"].split(".")[-1].startswith("iOS"))
    ]
    if not runtimes:
        sys.exit("Keine iOS-Simulator-Runtime installiert.")
    runtime = max(runtimes, key=lambda r: version_key(r["version"]))
    print(f"Runtime: {runtime['name']} ({runtime['identifier']})", file=sys.stderr)

    iphones = [
        d for d in data["devices"].get(runtime["identifier"], [])
        if d.get("isAvailable") and d["name"].startswith("iPhone")
    ]

    def preference(device):
        name = device["name"]
        # Bevorzugt ein normales aktuelles iPhone (keine Sondergrößen), dann höchste Nummer.
        plain = re.fullmatch(r"iPhone \d+", name) is not None
        special = re.search(r"\b(SE|mini|Air|Plus|Max|\d+e)\b", name) is not None
        return (plain, not special, version_key(name))

    if iphones:
        device = max(iphones, key=preference)
        udid = device["udid"]
        print(f"Gerät: {device['name']} ({udid})", file=sys.stderr)
    else:
        types = [t for t in data["devicetypes"] if t["name"].startswith("iPhone")]
        if not types:
            sys.exit("Kein iPhone-Gerätetyp verfügbar.")
        device_type = max(types, key=lambda t: (re.fullmatch(r"iPhone \d+", t["name"]) is not None,
                                                  version_key(t["name"])))
        udid = simctl("create", "Fuellhorn-E2E", device_type["identifier"], runtime["identifier"]).strip()
        print(f"Gerät angelegt: {device_type['name']} ({udid})", file=sys.stderr)

    print(udid)


if __name__ == "__main__":
    main()
