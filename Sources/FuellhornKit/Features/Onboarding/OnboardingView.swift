import SwiftUI

/// Onboarding – PLATZHALTER, wird von Subagent D vollständig implementiert.
/// Muss am Ende "fhOnboarded" auf true setzen.
struct OnboardingView: View {
    @AppStorage("fhOnboarded") private var onboarded = false

    var body: some View {
        VStack(spacing: 20) {
            Text("Füllhorn")
                .font(.largeTitle.bold())
            Text("Einkaufsliste & Vorratsverwaltung (in Arbeit)")
                .foregroundStyle(.secondary)
            Button("Los geht's") { onboarded = true }
                .buttonStyle(.borderedProminent)
        }
        .padding()
    }
}
