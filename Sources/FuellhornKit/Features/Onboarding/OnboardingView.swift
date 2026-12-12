import SwiftUI
import SwiftData

/// 3-seitige Begrüßung beim ersten Start – bewusst kurz und großer Text.
struct OnboardingView: View {
    @Environment(\.modelContext) private var context
    @AppStorage("fhOnboarded") private var onboarded = false

    #if DEBUG
    // QA-Hook: `-fhOnboardPage 1/2` zeigt späteres Onboarding-Kapitel (0 ohne Flag).
    @State private var page = UserDefaults.standard.integer(forKey: "fhOnboardPage")
    #else
    @State private var page = 0
    #endif

    var body: some View {
        VStack(spacing: 0) {
            TabView(selection: $page) {
                OnboardSlide(
                    symbol: "basket.fill",
                    color: FH.accent,
                    title: "Füllhorn – Einkaufen und Vorrat im Blick",
                    text: "In „Vorrat“ und „Liste“ kannst du unten direkt Artikel eintippen."
                )
                .tag(0)

                OnboardSlide(
                    symbol: "lightbulb.fill",
                    color: FH.warning,
                    title: "Die App denkt mit",
                    text: "Unter „Vorschläge“ siehst du, was du bald wieder brauchen könntest."
                )
                .tag(1)

                OnboardSlide(
                    symbol: "clock.badge.exclamationmark",
                    color: FH.danger,
                    title: "Ablauf im Blick",
                    text: "Tippe im Vorrat auf das Reglersymbol, um ein Haltbarkeitsdatum einzutragen."
                )
                .tag(2)
            }
            .fhPageStyle()

            pageDots

            controls
                .padding(.horizontal, FH.pad * 1.5)
                .padding(.bottom, FH.pad * 2)
        }
        .background(Color.fhGroupedBackground)
    }

    private var pageDots: some View {
        HStack(spacing: 8) {
            ForEach(0 ..< 3, id: \.self) { index in
                Circle()
                    .fill(page == index ? FH.accent : Color.secondary.opacity(0.3))
                    .frame(width: page == index ? 10 : 7, height: page == index ? 10 : 7)
                    .animation(FH.anim, value: page)
            }
        }
        .padding(.bottom, FH.pad * 1.5)
        .accessibilityLabel("Seite \(page + 1) von 3")
    }

    @ViewBuilder private var controls: some View {
        VStack(spacing: 12) {
            if page < 2 {
                Button {
                    withAnimation(FH.anim) { page += 1 }
                } label: {
                    Text("Weiter")
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 6)
                }
                .buttonStyle(.borderedProminent)
                .accessibilityIdentifier("onboarding.next")

                Button("Überspringen") { finish() }
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .accessibilityIdentifier("onboarding.skip")
            } else {
                Button {
                    finish()
                } label: {
                    Text("Los geht’s")
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 6)
                }
                .buttonStyle(.borderedProminent)
                .accessibilityIdentifier("onboarding.start")

                Button("Erst mit Beispieldaten ansehen") {
                    SeedData.addDemoData(context: context)
                    finish()
                }
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .accessibilityIdentifier("onboarding.demo")
            }
        }
    }

    private func finish() {
        onboarded = true
    }
}

private struct OnboardSlide: View {
    var symbol: String
    var color: Color
    var title: String
    var text: String

    var body: some View {
        GeometryReader { proxy in
            ScrollView {
                slide
                    .frame(maxWidth: .infinity, minHeight: proxy.size.height)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
    }

    private var slide: some View {
        VStack(spacing: FH.pad * 1.5) {
            ZStack {
                Circle()
                    .fill(color.opacity(0.12))
                    .frame(width: 180, height: 180)
                Image(systemName: symbol)
                    .font(.system(size: 72))
                    .foregroundStyle(color)
            }
            Text(title)
                .font(.largeTitle.weight(.bold))
                .multilineTextAlignment(.center)
                .padding(.horizontal, FH.pad)
            Text(text)
                .font(.title3)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, FH.pad)
        }
    }
}
