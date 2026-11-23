import SwiftUI
import SwiftData

/// Einstellungen: Lagerorte ein-/ausblenden und Daten zurücksetzen.
struct SettingsView: View {
    @Environment(\.modelContext) private var context
    @ObservedObject private var zoneManager = ZoneManager.shared
    @AppStorage("fhOnboarded") private var onboarded = false

    @State private var showDeleteConfirm = false
    @State private var showDeleteError = false

    var body: some View {
        Form {
            Section {
                ForEach(Zone.allCases) { zone in
                    Toggle(isOn: Binding(
                        get: { zoneManager.isVisible(zone) },
                        set: { _ in
                            // Nicht ganz ausschalten, wenn es die letzte sichtbare Zone ist.
                            if zoneManager.isVisible(zone), zoneManager.visibleZones.count == 1 { return }
                            zoneManager.toggle(zone)
                        }
                    )) {
                        Label {
                            Text(zone.displayName)
                        } icon: {
                            Image(systemName: zone.symbol)
                                .foregroundStyle(FH.zoneColor(zone))
                        }
                    }
                }
            } header: {
                Text("Sichtbare Lagerorte")
            } footer: {
                Text("Ausgeblendete Orte erscheinen überall in der App nicht mehr.")
            }

            Section("Daten") {
                Button("Alle Daten löschen", role: .destructive) {
                    showDeleteConfirm = true
                }
            }
        }
        .navigationTitle("Einstellungen")
        .fhTitleMode(.inline)
        .confirmationDialog(
            "Wirklich alles löschen?",
            isPresented: $showDeleteConfirm,
            titleVisibility: .visible
        ) {
            Button("Alle Daten löschen", role: .destructive) { deleteEverything() }
            Button("Abbrechen", role: .cancel) {}
        } message: {
            Text("Der Artikel-Katalog kommt beim nächsten Start zurück.")
        }
        .alert(
            "Das hat nicht geklappt",
            isPresented: $showDeleteError
        ) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("Die Daten konnten nicht gelöscht werden. Bitte versuche es noch einmal.")
        }
    }

    private func deleteEverything() {
        do {
            for model in FuellhornSchema.models { try context.delete(model: model) }
            try context.save()
        } catch {
            fhStoreLog.error("Alle Daten löschen fehlgeschlagen: \(error, privacy: .public)")
            showDeleteError = true
            return
        }
        onboarded = false
    }
}
