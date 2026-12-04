"""Tests für scripts/lint.py:  python3 -m unittest discover -s scripts -p 'test_*.py'"""
import json
import shutil
import sys
import tempfile
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import lint  # noqa: E402

REPO = Path(__file__).resolve().parent.parent
MODELS = "Sources/FuellhornKit/Models/Models.swift"


class LintTests(unittest.TestCase):
    def setUp(self):
        self.tmp = Path(tempfile.mkdtemp())
        for sub in ("Sources", "Tests", "scripts/schema-snapshot.json", "Package.swift", "project.yml"):
            src = REPO / sub
            if src.is_dir():
                shutil.copytree(src, self.tmp / sub)
            else:
                (self.tmp / sub).parent.mkdir(parents=True, exist_ok=True)
                shutil.copy(src, self.tmp / sub)

    def tearDown(self):
        shutil.rmtree(self.tmp)

    def write(self, path, text):
        p = self.tmp / path
        p.parent.mkdir(parents=True, exist_ok=True)
        p.write_text(text)

    def edit(self, path, old, new):
        p = self.tmp / path
        text = p.read_text()
        self.assertIn(old, text)
        p.write_text(text.replace(old, new, 1))

    def rules(self):
        return [f.rule for f in lint.run(self.tmp)]

    def test_repo_is_clean(self):
        self.assertEqual(lint.run(REPO), [])

    def test_direct_save(self):
        self.write("Sources/FuellhornKit/Features/X.swift", "func f() { try? context.save() }\n")
        self.assertEqual(self.rules(), ["direct-save"])

    def test_direct_save_allow_marker_and_comment(self):
        self.write("Sources/FuellhornKit/Features/X.swift",
                   "// früher: try? context.save()\nfunc f() { try context.save() } // lint:allow direct-save\n")
        self.assertEqual(self.rules(), [])

    def test_model_write_outside_store(self):
        self.write("Sources/FuellhornKit/Features/X.swift", "func f() { context.insert(Item(name: \"a\")) }\n")
        self.assertEqual(self.rules(), ["model-write"])

    def test_engine_in_body_and_view_property(self):
        self.write("Sources/FuellhornKit/Features/X.swift", """struct V: View {
    var body: some View {
        Text("\\(DefaultSuggestionEngine().suggestions(context: context).count)")
    }
    private var header: some View {
        let s = ItemStatsEngine.build(context: context)
        return Text("\\(s.count)")
    }
    private func recompute() { n = DefaultSuggestionEngine().suggestions(context: context).count }
}
""")
        self.assertEqual(self.rules(), ["engine-in-view", "engine-in-view"])

    def test_qa_hook_outside_debug(self):
        self.write("Sources/FuellhornKit/Features/X.swift", """#if DEBUG
let a = UserDefaults.standard.bool(forKey: "fhRunDemo")
#else
let b = UserDefaults.standard.bool(forKey: "fhStartTab")
#endif
let c = UserDefaults.standard.bool(forKey: "fhUITest")
""")
        self.assertEqual(self.rules(), ["qa-hook", "qa-hook"])

    def test_a11y_id_format(self):
        self.write("Sources/FuellhornKit/Features/X.swift", """Button("a") {}.accessibilityIdentifier("Add-Button")
Button("b") {}.accessibilityIdentifier("shoppingList.clearBought")
Button("c") {}.accessibilityIdentifier("shoppingList.row.\\(item.name)")
""")
        self.assertEqual(self.rules(), ["a11y-id"])

    def test_ui_test_uses_unknown_id(self):
        self.write("Tests/FuellhornUITests/XUITests.swift", 'app.buttons["inventory.nope"].tap()\n')
        self.assertEqual(self.rules(), ["a11y-id"])

    def test_test_container_without_keep(self):
        self.write("Tests/FuellhornKitTests/XTests.swift", "let c = try ModelContainer(for: schema)\n")
        self.assertEqual(self.rules(), ["test-container"])

    def test_dependencies(self):
        self.edit("Package.swift", "targets: [", 'dependencies: [.package(url: "x", from: "1.0.0")],\n    targets: [')
        self.assertEqual(self.rules(), ["no-deps"])

    def test_design_tokens(self):
        self.write("Sources/FuellhornKit/Features/X.swift",
                   "Text(\"a\").italic()\nlet c = Color(red: 1, green: 0, blue: 0)\n")
        self.assertEqual(self.rules(), ["design", "design"])

    def test_ignored_save_in_value_returning_func(self):
        self.write("Sources/FuellhornKit/Features/X.swift", """enum Ops {
    static func moveAll(context: ModelContext) -> Int {
        let n = 3
        context.fhSave()
        return n
    }
    static func ok(context: ModelContext) -> Int {
        guard context.fhSave() else { return 0 }
        return 1
    }
    static func plain(context: ModelContext) {
        context.fhSave()
    }
}
""")
        self.assertEqual(self.rules(), ["ignored-save"])

    # -- Schema

    def test_new_required_property_without_version(self):
        self.edit(MODELS, "    var isBought: Bool\n", "    var isBought: Bool\n    var note: String\n")
        found = self.rules()
        self.assertEqual(found, ["schema", "schema"])  # nicht optional + keine neue Version

    def test_new_optional_property_still_needs_version(self):
        self.edit(MODELS, "    var isBought: Bool\n", "    var isBought: Bool\n    var note: String?\n")
        self.assertEqual(self.rules(), ["schema"])

    def test_type_change(self):
        self.edit(MODELS, "    var isBought: Bool\n", "    var isBought: Bool?\n")
        self.assertEqual(self.rules(), ["schema"])

    def test_zone_raw_value_change(self):
        self.edit(MODELS, "    case pantry\n", "    case pantry = \"vorrat\"\n")
        self.assertIn("schema", self.rules())

    def test_zone_append_needs_version_only(self):
        self.edit(MODELS, "    case household\n", "    case household\n    case cellar\n")
        self.assertEqual(self.rules(), ["schema"])

    def test_nested_model(self):
        self.write("Sources/FuellhornKit/Models/Extra.swift", "enum Wrapper {\n    @Model\n    final class Inner {\n        var a: Int = 0\n    }\n}\n")
        self.assertIn("schema", self.rules())

    def test_version_bump_with_stage_passes_after_snapshot_update(self):
        self.edit(MODELS, "    var isBought: Bool\n", "    var isBought: Bool\n    var note: String?\n")
        self.edit(MODELS, "/// Migrationsplan", """enum FuellhornSchemaV2: VersionedSchema {
    static var versionIdentifier: Schema.Version { Schema.Version(2, 0, 0) }
    static var models: [any PersistentModel.Type] { [] }
}

/// Migrationsplan""")
        self.assertEqual(self.rules(), ["schema"])  # Plan fehlt
        self.edit(MODELS, "[FuellhornSchemaV1.self] }\n    static var stages: [MigrationStage] { [] }",
                  "[FuellhornSchemaV1.self, FuellhornSchemaV2.self] }\n    static var stages: [MigrationStage] {\n"
                  "        [.lightweight(fromVersion: FuellhornSchemaV1.self, toVersion: FuellhornSchemaV2.self)]\n    }")
        self.assertEqual(self.rules(), ["schema"])  # Schnappschuss veraltet
        lint.run(self.tmp, update_snapshot=True)
        self.assertEqual(self.rules(), [])
        snap = json.loads((self.tmp / lint.SNAPSHOT).read_text())
        self.assertEqual(snap["version"], 2)
        self.assertEqual(snap["models"]["ShoppingEntry"]["note"], "String?")


if __name__ == "__main__":
    unittest.main()
