import SwiftUI
import SwiftData

/// Tab „Mehr“: Statistik, Einstellungen, Demodaten und Info über die App.
struct MoreView: View {
    @Environment(\.modelContext) private var context
    @AppStorage("fhOnboarded") private var onboarded = true

    var body: some View {
        NavigationStack {
            List {
                Section("Überblick") {
                    NavigationLink {
                        StatStatsView()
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
                        SeedData.addDemoData(context: context)
                    } label: {
                        Label("Demodaten laden", systemImage: "sparkles")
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
