#!/usr/bin/env python3
"""Projekt-Lints für Füllhorn – prüft die Regeln, die früher nur in der Doku standen.

    python3 scripts/lint.py                          # alle Regeln (CI: .github/workflows/lint.yml)
    python3 scripts/lint.py --update-schema-snapshot # nach neuer Schemaversion den Schnappschuss fortschreiben

Läuft ohne Abhängigkeiten auf Linux und macOS. Einzelne Zeilen lassen sich mit
`// lint:allow <regel> – <Begründung>` freigeben (nur wo es wirklich nicht anders geht).
"""
from __future__ import annotations

import json
import re
import sys
from dataclasses import dataclass
from pathlib import Path

KIT = "Sources/FuellhornKit"
SNAPSHOT = "scripts/schema-snapshot.json"

# Einzige Orte, an denen direkt auf den ModelContext geschrieben werden darf.
WRITE_OWNERS = {f"{KIT}/Core/Store.swift", f"{KIT}/Logic/SeedData.swift"}
ENGINES = ("DefaultSuggestionEngine", "ItemStatsEngine")
QA_KEYS = ("fhRunDemo", "fhStartTab", "fhOnboardPage", "fhUITest", "FHUITest")
COLOR_OWNER = f"{KIT}/Core/DesignTokens.swift"
A11Y_ID = re.compile(r"^[a-z][A-Za-z0-9]*\.[a-z][A-Za-z0-9]*(\.(\\\(.+\)|[A-Za-z0-9ÄÖÜäöüß]+))?$")


@dataclass
class Finding:
    rule: str
    path: str
    line: int
    message: str

    def __str__(self) -> str:
        return f"{self.path}:{self.line}: [{self.rule}] {self.message}"


def allowed(line: str, rule: str) -> bool:
    return f"lint:allow {rule}" in line


def code_part(line: str) -> str:
    """Zeile ohne `//`-Kommentar (grob, reicht für unsere Muster)."""
    stripped = line.lstrip()
    if stripped.startswith("//") or stripped.startswith("*") or stripped.startswith("/*"):
        return ""
    idx = line.find("//")
    return line if idx < 0 else line[:idx]


def swift_files(root: Path, sub: str) -> list[Path]:
    base = root / sub
    return sorted(base.rglob("*.swift")) if base.exists() else []


def rel(root: Path, p: Path) -> str:
    return p.relative_to(root).as_posix()


# ---------------------------------------------------------------- Regeln

def check_direct_save(root: Path) -> list[Finding]:
    """Speichern nur über `context.fhSave()` (Core/Store.swift) – nie `save()`/`try? save()`."""
    out = []
    for f in swift_files(root, "Sources"):
        r = rel(root, f)
        if r == f"{KIT}/Core/Store.swift":
            continue
        for n, line in enumerate(f.read_text().splitlines(), 1):
            if re.search(r"\.save\(\)", code_part(line)) and not allowed(line, "direct-save"):
                out.append(Finding("direct-save", r, n,
                    "Direktes save(): `context.fhSave()` benutzen (rollt bei Fehler zurück und zeigt einen Alert)."))
    return out


def check_model_writes(root: Path) -> list[Finding]:
    """insert/delete auf dem ModelContext nur in Store.swift/SeedData.swift – Features nutzen Catalog/Stock/ListOps."""
    out = []
    pat = re.compile(r"\b(context|modelContext|ctx)\.(insert|delete)\(")
    for f in swift_files(root, "Sources"):
        r = rel(root, f)
        if r in WRITE_OWNERS:
            continue
        for n, line in enumerate(f.read_text().splitlines(), 1):
            if pat.search(code_part(line)) and not allowed(line, "model-write"):
                out.append(Finding("model-write", r, n,
                    "Direkter insert/delete: über Catalog/Stock/ListOps in Core/Store.swift schreiben "
                    "(dort ggf. eine neue Operation ergänzen)."))
    return out


def view_property_ranges(lines: list[str]) -> list[tuple[int, int]]:
    """Zeilenbereiche (0-basiert, inkl.) aller `var x: some View { … }`-Blöcke."""
    ranges = []
    pat = re.compile(r"\bvar\s+\w+\s*:\s*some\s+View\s*\{")
    for i, line in enumerate(lines):
        if not pat.search(code_part(line)):
            continue
        depth = 0
        for j in range(i, len(lines)):
            depth += code_part(lines[j]).count("{") - code_part(lines[j]).count("}")
            if depth <= 0 and j >= i:
                ranges.append((i, j))
                break
    return ranges


def check_engine_in_view(root: Path) -> list[Finding]:
    """Engines nie in `body`/View-Properties: Ergebnis in @State cachen, in einer func neu berechnen."""
    out = []
    for f in swift_files(root, "Sources"):
        lines = f.read_text().splitlines()
        for start, end in view_property_ranges(lines):
            for n in range(start, end + 1):
                line = lines[n]
                if any(e in code_part(line) for e in ENGINES) and not allowed(line, "engine-in-view"):
                    out.append(Finding("engine-in-view", rel(root, f), n + 1,
                        "Engine-Aufruf in einer View-Property läuft bei jedem Render: Ergebnis in @State "
                        "cachen und in `.task` + bei `ModelContext.didSave` neu berechnen (Muster: SuggestionsView.recompute)."))
    return out


def check_ignored_save(root: Path) -> list[Finding]:
    """Funktionen mit Rückgabewert dürfen das Ergebnis von `fhSave()` nicht verwerfen.

    Häufigster Fehler der Ablation (Dez. 2026): Zählung zurückgegeben, obwohl Speichern scheiterte
    und `fhSave()` per `rollback()` alles verworfen hat."""
    out = []
    func_re = re.compile(r"\bfunc\s+\w+[^{]*->\s*(?!Void\b|\(\s*\))[^{]+\{")
    for f in swift_files(root, "Sources"):
        lines = f.read_text().splitlines()
        n = 0
        while n < len(lines):
            if not func_re.search(code_part(lines[n])):
                n += 1
                continue
            depth, m = 0, n
            while m < len(lines):
                code = code_part(lines[m])
                depth += code.count("{") - code.count("}")
                if m > n and re.fullmatch(r"\s*\w+\.fhSave\(\)\s*", code) and not allowed(lines[m], "ignored-save"):
                    out.append(Finding("ignored-save", rel(root, f), m + 1,
                        "Ergebnis von fhSave() verworfen, obwohl die Funktion etwas zurückgibt: bei false wurde "
                        "alles zurückgerollt – `guard context.fhSave() else { return 0 }` o. ä."))
                if depth <= 0:
                    break
                m += 1
            n += 1
    return out


def debug_mask(lines: list[str]) -> list[bool]:
    """Für jede Zeile: liegt sie (auch verschachtelt) in einem `#if DEBUG`-Zweig?"""
    stack: list[bool] = []  # je #if: aktuell im DEBUG-Zweig?
    mask = []
    for line in lines:
        s = line.strip()
        if s.startswith("#if"):
            stack.append(bool(re.match(r"#if\s+DEBUG\b", s)))
            mask.append(any(stack))
            continue
        if s.startswith("#elseif") or s.startswith("#else"):
            if stack:
                stack[-1] = bool(re.match(r"#elseif\s+DEBUG\b", s))
            mask.append(any(stack))
            continue
        if s.startswith("#endif"):
            mask.append(any(stack))
            if stack:
                stack.pop()
            continue
        mask.append(any(stack))
    return mask


def check_qa_hooks(root: Path) -> list[Finding]:
    """QA-Launch-Argumente existieren nur in Debug-Builds."""
    out = []
    for f in swift_files(root, "Sources"):
        lines = f.read_text().splitlines()
        mask = debug_mask(lines)
        for n, line in enumerate(lines):
            code = code_part(line)
            if any(k in code for k in QA_KEYS) and not mask[n] and not allowed(line, "qa-hook"):
                out.append(Finding("qa-hook", rel(root, f), n + 1,
                    "QA-Hook außerhalb von `#if DEBUG` – das Release-Binary darf ihn nicht kennen."))
    return out


def check_a11y_ids(root: Path) -> list[Finding]:
    """`accessibilityIdentifier` = `bereich.element[.Name]`; UI-Tests nutzen nur existierende IDs."""
    out = []
    known: list[str] = []
    for f in swift_files(root, "Sources"):
        for n, line in enumerate(f.read_text().splitlines(), 1):
            for m in re.finditer(r'\.accessibilityIdentifier\("((?:[^"\\]|\\.|\\\([^)]*\))*)"\)', line):
                ident = m.group(1)
                known.append(ident)
                if not A11Y_ID.match(ident) and not allowed(line, "a11y-id"):
                    out.append(Finding("a11y-id", rel(root, f), n,
                        f'ID "{ident}" folgt nicht dem Schema bereich.element[.Name] (z. B. inventory.add, '
                        'shoppingList.toggle.\\(name)).'))
    prefixes = [k.split("\\(")[0] for k in known]
    for f in swift_files(root, "Tests/FuellhornUITests"):
        for n, line in enumerate(f.read_text().splitlines(), 1):
            for m in re.finditer(r'app\.\w+\["([^"]+)"\]', line):
                used = m.group(1).split("\\(")[0]
                if "." not in used:
                    continue
                if not any(used == k or (k.endswith(".") and used.startswith(k)) or k.startswith(used)
                           for k in prefixes):
                    out.append(Finding("a11y-id", rel(root, f), n,
                        f'UI-Test nutzt ID "{m.group(1)}", die in Sources nirgends gesetzt wird.'))
    return out


def check_test_containers(root: Path) -> list[Finding]:
    """ModelContainer in Unit-Tests nur über `keep(…)` (StoreTestCase) – sonst EXC_BREAKPOINT."""
    out = []
    for f in swift_files(root, "Tests/FuellhornKitTests"):
        r = rel(root, f)
        for n, line in enumerate(f.read_text().splitlines(), 1):
            code = code_part(line)
            if re.search(r"\bModelContainer\(", code) and "keep(" not in code and not allowed(line, "test-container"):
                out.append(Finding("test-container", r, n,
                    "ModelContainer in Tests mit `keep(ModelContainer(…))` festhalten (Testklasse erbt von StoreTestCase)."))
    return out


def check_no_dependencies(root: Path) -> list[Finding]:
    out = []
    pkg = root / "Package.swift"
    if pkg.exists():
        for n, line in enumerate(pkg.read_text().splitlines(), 1):
            if ".package(" in code_part(line):
                out.append(Finding("no-deps", "Package.swift", n, "Keine externen Abhängigkeiten."))
    yml = root / "project.yml"
    if yml.exists():
        for n, line in enumerate(yml.read_text().splitlines(), 1):
            if re.match(r"^packages\s*:", line):
                out.append(Finding("no-deps", "project.yml", n, "Keine externen Abhängigkeiten."))
    return out


def check_design_system(root: Path) -> list[Finding]:
    """Nur Systemschrift, keine Kursiven, Farben nur über `FH`-Tokens (DesignTokens.swift)."""
    out = []
    font = re.compile(r"\.italic\(\)|Font\.custom\(|\.font\(\.custom\(")
    color = re.compile(r"\b(Color|UIColor)\((red|hex|white|hue|\.sRGB|displayP3)\b|#colorLiteral")
    for f in swift_files(root, "Sources"):
        r = rel(root, f)
        for n, line in enumerate(f.read_text().splitlines(), 1):
            code = code_part(line)
            if font.search(code) and not allowed(line, "design"):
                out.append(Finding("design", r, n, "Nur Systemschrift, keine Kursivsetzung."))
            if r != COLOR_OWNER and color.search(code) and not allowed(line, "design"):
                out.append(Finding("design", r, n, "Farbwerte nur als `FH`-Token in Core/DesignTokens.swift (hell/dunkel via fhDynamic)."))
    return out


# ---------------------------------------------------------------- Schema

def parse_schema(root: Path) -> dict:
    """Stored Properties aller @Model-Klassen, Zone-Rohwerte, neueste Schemaversion."""
    models: dict[str, dict[str, str]] = {}
    toplevel_errors: list[Finding] = []
    zone: list[str] = []
    latest = 0
    for f in swift_files(root, KIT):
        text = f.read_text()
        lines = text.splitlines()
        for v in re.findall(r"enum\s+FuellhornSchemaV(\d+)\s*:\s*VersionedSchema", text):
            latest = max(latest, int(v))
        for i, line in enumerate(lines):
            if re.match(r"^\s+@Model\b", line):
                toplevel_errors.append(Finding("schema", rel(root, f), i + 1,
                    "@Model-Klassen bleiben auf Top-Level – sonst ändern sich Typ- und Entitätsnamen."))
            if not re.match(r"^\s*@Model\b", line):
                continue
            m = None
            for j in range(i + 1, min(i + 4, len(lines))):
                m = re.match(r"^\s*(?:public\s+|final\s+)*class\s+(\w+)", lines[j])
                if m:
                    start = j
                    break
            if not m:
                continue
            name, props, depth = m.group(1), {}, 0
            for j in range(start, len(lines)):
                code = code_part(lines[j])
                if depth == 1:
                    pm = re.match(r"^\s*(?:@Attribute\([^)]*\)\s*|@Relationship\([^)]*\)\s*)*"
                                  r"(?:(?:public|private|internal|fileprivate)\s+)?var\s+(\w+)\s*:\s*([^={]+?)\s*(=\s*(.+))?$",
                                  code.rstrip())
                    if pm and "{" not in code:
                        attrs = " ".join(re.findall(r"@\w+\([^)]*\)", code))
                        decl = pm.group(2).strip() + (f" = {pm.group(4).strip()}" if pm.group(4) else "")
                        props[pm.group(1)] = (attrs + " " + decl).strip()
                depth += code.count("{") - code.count("}")
                if depth <= 0 and j > start:
                    break
            models[name] = props
        zm = re.search(r"enum\s+Zone\s*:\s*String[^{]*\{(.*?)\n\s*var ", text, re.S)
        if zm:
            for cm in re.finditer(r"case\s+(\w+)(?:\s*=\s*\"([^\"]*)\")?", zm.group(1)):
                zone.append(cm.group(2) or cm.group(1))
    plan = ""
    for f in swift_files(root, KIT):
        t = f.read_text()
        pm = re.search(r"enum\s+FuellhornMigrationPlan\b.*?\n\}", t, re.S)
        if pm:
            plan = pm.group(0)
    return {"version": latest, "models": models, "zone": zone, "plan": plan, "toplevel": toplevel_errors}


def check_schema(root: Path, update: bool = False) -> list[Finding]:
    cur = parse_schema(root)
    out = list(cur["toplevel"])
    path = root / SNAPSHOT
    models_file = f"{KIT}/Models/Models.swift"
    if not path.exists():
        if update:
            write_snapshot(path, cur)
            return out
        return out + [Finding("schema", SNAPSHOT, 1, "Schnappschuss fehlt: `python3 scripts/lint.py --update-schema-snapshot`.")]
    snap = json.loads(path.read_text())

    if cur["zone"][: len(snap["zone"])] != snap["zone"]:
        out.append(Finding("schema", models_file, 1,
            f"Zone-Rohwerte geändert/entfernt ({snap['zone']} → {cur['zone']}). Sie stehen so in der Datenbank: "
            "nur neue Fälle hinten anhängen."))

    changed = []
    for cls, props in cur["models"].items():
        old = snap["models"].get(cls)
        if old is None:
            changed.append(f"neue Klasse {cls}")
            continue
        for p, decl in props.items():
            if p not in old:
                changed.append(f"{cls}.{p} neu")
                d = decl.split("@")[0] if not decl.startswith("@") else re.sub(r"@\w+\([^)]*\)\s*", "", decl)
                if "?" not in d.split("=")[0] and "=" not in d:
                    out.append(Finding("schema", models_file, 1,
                        f"Neue Property {cls}.{p}: `{decl}` muss optional sein oder einen Default direkt an der "
                        "Deklaration haben (`var x: Bool = false`), sonst scheitert die Migration bestehender Daten."))
            elif old[p] != decl:
                changed.append(f"{cls}.{p}: `{old[p]}` → `{decl}`")
        for p in old:
            if p not in props:
                changed.append(f"{cls}.{p} entfernt/umbenannt")
    for cls in snap["models"]:
        if cls not in cur["models"]:
            changed.append(f"Klasse {cls} entfernt/umbenannt")
    if cur["zone"] != snap["zone"]:
        changed.append("Zone-Fälle ergänzt")

    if changed:
        if cur["version"] <= snap["version"]:
            out.append(Finding("schema", models_file, 1,
                "Schema geändert (" + "; ".join(changed) + f") ohne neue Version. Bestehende Stores laden sonst nicht "
                f"mehr (Daten weg bis zum nächsten Update): `FuellhornSchemaV{snap['version'] + 1}` anlegen, "
                "alte Modelle in V" + str(snap["version"]) + " einfrieren, im `FuellhornMigrationPlan` Schema + "
                "`MigrationStage` ergänzen (Anleitung im Kommentar in Models.swift), dann "
                "`python3 scripts/lint.py --update-schema-snapshot`."))
        else:
            v = cur["version"]
            if f"FuellhornSchemaV{v}.self" not in cur["plan"] or "MigrationStage" not in cur["plan"] \
                    and ".lightweight(" not in cur["plan"] and ".custom(" not in cur["plan"]:
                out.append(Finding("schema", models_file, 1,
                    f"FuellhornSchemaV{v} existiert, aber `FuellhornMigrationPlan` enthält nicht "
                    f"`FuellhornSchemaV{v}.self` in `schemas` und eine Stage nach V{v}."))
            elif update:
                write_snapshot(path, cur)
            else:
                out.append(Finding("schema", SNAPSHOT, 1,
                    f"Schemaversion V{v} ist angelegt – Schnappschuss fortschreiben: "
                    "`python3 scripts/lint.py --update-schema-snapshot`."))
    return out


def write_snapshot(path: Path, cur: dict) -> None:
    data = {"version": cur["version"], "zone": cur["zone"], "models": cur["models"]}
    path.write_text(json.dumps(data, indent=2, ensure_ascii=False, sort_keys=True) + "\n")


# ---------------------------------------------------------------- Main

CHECKS = [check_direct_save, check_model_writes, check_engine_in_view, check_qa_hooks,
          check_a11y_ids, check_test_containers, check_no_dependencies, check_design_system,
          check_ignored_save]


def run(root: Path, update_snapshot: bool = False) -> list[Finding]:
    findings: list[Finding] = []
    for check in CHECKS:
        findings += check(root)
    findings += check_schema(root, update_snapshot)
    return findings


def main(argv: list[str]) -> int:
    root = Path(__file__).resolve().parent.parent
    findings = run(root, update_snapshot="--update-schema-snapshot" in argv)
    for f in findings:
        print(f)
    if findings:
        print(f"\n✘ {len(findings)} Lint-Fehler", file=sys.stderr)
        return 1
    print("✔ lint: alles sauber")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
