import SwiftUI
import SwiftData

/// Tab „Mehr“: Statistik, Einstellungen, Demodaten und Info über die App.
struct MoreView: View {
    @Environment(\.modelContext) private var context
    @AppStorage("fhOnboarded") private var onboarded = true
    @Query private var purchases: [PurchaseRecord]
    @Query private var inventory: [InventoryEntry]
    @Query private var shopping: [ShoppingEntry]
    @State private var showDemoError = false

    /// Gleiche Regel wie `SeedData.hasDemoData`: irgendein Demo-Kauf, -Vorrat oder -Listeneintrag.
    private var hasDemoData: Bool {
        purchases.contains { $0.isDemoData == true }
            || inventory.contains { $0.isDemoData == true }
            || shopping.contains { $0.isDemoData == true }
    }

    var body: some View {
        NavigationStack {
            List {
                Section("Überblick") {
                    NavigationLink {
                        StatsView()
                    } label: {
                        Label("Kauf-Statistik", systemImage: "chart.bar.fill")
                    }
                    .accessibilityIdentifier("more.stats")
                }

                Section("Organisation") {
                    NavigationLink {
                        SettingsView()
                    } label: {
                        Label("Einstellungen", systemImage: "gearshape.fill")
                    }
                    .accessibilityIdentifier("more.settings")
                }

                Section("Ausprobieren") {
                    Button {
                        if hasDemoData {
                            SeedData.removeDemoData(context: context)
                        } else if !SeedData.addDemoData(context: context) {
                            // Nie still nichts tun: entweder existieren schon Demodaten
                            // (dann zeigt der Button gleich „entfernen“) oder es gab einen Fehler.
                            // Ein Speicherfehler meldet sich bereits über FHErrorCenter (RootView).
                            if !SeedData.hasDemoData(context: context),
                               FHErrorCenter.shared.message == nil {
                                showDemoError = true
                            }
                        }
                    } label: {
                        Label(hasDemoData ? "Demodaten entfernen" : "Demodaten laden",
                              systemImage: hasDemoData ? "trash" : "sparkles")
                            .foregroundStyle(.primary)
                    }
                    .accessibilityIdentifier("more.demoData")
                    Button {
                        onboarded = false
                    } label: {
                        Label("Begrüßung nochmal zeigen", systemImage: "hand.wave.fill")
                            .foregroundStyle(.primary)
                    }
                    .accessibilityIdentifier("more.onboarding")
                }

                Section("Über Füllhorn") {
                    LabeledContent("Version") {
                        Text(Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0")
                    }
                    Text("Füllhorn erinnert dich daran, was du bald wieder brauchst. Alles bleibt auf deinem iPhone.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
            }
            .fhInsetStyle()
            .navigationTitle("Mehr")
            .alert("Demodaten konnten nicht geladen werden", isPresented: $showDemoError) {
                Button("OK", role: .cancel) {}
            } message: {
                Text("Bitte versuche es noch einmal.")
            }
        }
    }
}
