import SwiftUI
import SwiftData

/// Tab „Mehr“: Statistik, Einstellungen, Demodaten und Info über die App.
struct MoreView: View {
    @Environment(\.modelContext) private var context
    @AppStorage("fhOnboarded") private var onboarded = true
    @Query private var purchases: [PurchaseRecord]

    private var hasDemoData: Bool { purchases.contains { $0.isDemoData == true } }

    var body: some View {
        NavigationStack {
            List {
                Section("Überblick") {
                    NavigationLink {
                        StatsView()
                    } label: {
                        Label("Kauf-Statistik", systemImage: "chart.bar.fill")
                    }
                }

                Section("Organisation") {
                    NavigationLink {
                        SettingsView()
                    } label: {
                        Label("Einstellungen", systemImage: "gearshape.fill")
                    }
                }

                Section("Ausprobieren") {
                    Button {
                        if hasDemoData {
                            SeedData.removeDemoData(context: context)
                        } else {
                            SeedData.addDemoData(context: context)
                        }
                    } label: {
                        Label(hasDemoData ? "Demodaten entfernen" : "Demodaten laden",
                              systemImage: hasDemoData ? "trash" : "sparkles")
                            .foregroundStyle(.primary)
                    }
                    Button {
                        onboarded = false
                    } label: {
                        Label("Begrüßung nochmal zeigen", systemImage: "hand.wave.fill")
                            .foregroundStyle(.primary)
                    }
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
        }
    }
}
