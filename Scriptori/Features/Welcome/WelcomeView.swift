import SwiftUI

/// Once per install: shown the first time the app opens after it's installed (or deleted and
/// downloaded again), before sign-in. An update to an app already in use doesn't show it.
enum WelcomeGate {
    private static let seenKey = "scriptori.welcomeSeen"

    /// Whether to show the welcome. Saved in `UserDefaults`, which goes with the app when it's
    /// deleted, so a fresh download shows it again.
    static var isDue: Bool {
        let defaults = UserDefaults.standard
        if defaults.bool(forKey: seenKey) { return false }
        // Installed before the welcome existed: the app already has its own data here, so
        // this is an update, not a fresh install.
        if hasEarlierInstallData {
            defaults.set(true, forKey: seenKey)
            return false
        }
        return true
    }

    static func markSeen() {
        UserDefaults.standard.set(true, forKey: seenKey)
    }

    private static var hasEarlierInstallData: Bool {
        let defaults = UserDefaults.standard
        if defaults.string(forKey: AppTheme.storageKey) != nil || defaults.string(forKey: Appearance.storageKey) != nil {
            return true
        }
        let store = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Scriptori", isDirectory: true)
        return FileManager.default.fileExists(atPath: store.path)
    }
}

/// A short slideshow on why the app is worth a few minutes a day. Swipe or tap through;
/// Skip or the last slide's button closes it.
struct WelcomeView: View {
    let onFinish: () -> Void

    @State private var index = 0
    @State private var appeared = false

    private struct Slide: Identifiable {
        let id: Int
        let eyebrow: String
        let title: String
        let body: String
        let symbol: String
        let palette: Palette
        let points: [(symbol: String, text: String)]
    }

    private let slides: [Slide] = [
        Slide(
            id: 0,
            eyebrow: "WELCOME TO SCRIPTORI",
            title: "From doomscroll\nto bloomscroll",
            body: "Keep the swipe you already love. Trade the endless feed for one chapter of the Bible a day, made for your phone.",
            symbol: "leaf.fill",
            palette: .dawn,
            points: []
        ),
        Slide(
            id: 1,
            eyebrow: "READ",
            title: "Scripture, one swipe at a time",
            body: "Every chapter becomes a short, beautiful feed you can finish in minutes.",
            symbol: "rectangle.stack.fill",
            palette: .ocean,
            points: [
                ("sparkles", "Themes and main ideas before you read"),
                ("text.alignleft", "1, 2 or 3 verses on each card"),
                ("speaker.wave.2.fill", "Listen aloud, with rain, waves or wind"),
            ]
        ),
        Slide(
            id: 2,
            eyebrow: "MAKE IT YOURS",
            title: "Notes that grow with you",
            body: "Save the verses that speak to you and jot notes right under them, like comments on a post.",
            symbol: "text.bubble.fill",
            palette: .dusk,
            points: [
                ("bookmark.fill", "Save verses with a tap"),
                ("clock.arrow.circlepath", "Read a chapter again and see what you wrote last time"),
                ("map.fill", "Every note, reflection and saved verse, kept in your Journey"),
            ]
        ),
        Slide(
            id: 3,
            eyebrow: "REFLECT",
            title: "Two minutes to make it stick",
            body: "Close each chapter with a short check-in: how it made you feel and what you'll take with you.",
            symbol: "book.closed.fill",
            palette: .meadow,
            points: [
                ("heart.fill", "Name how the chapter left you"),
                ("lightbulb.fill", "Questions written for every chapter"),
                ("square.and.arrow.up", "Share a verse as a beautiful card"),
            ]
        ),
        Slide(
            id: 4,
            eyebrow: "GROW",
            title: "A habit that lasts",
            body: "Small, daily and gentle. Watch your streak grow and look back on how far you've come.",
            symbol: "drop.fill",
            palette: .ember,
            points: [
                ("bell.fill", "A reminder at the time that suits you"),
                ("bandage.fill", "Missed a day? Repair your streak"),
                ("calendar", "Weekly recaps and a wrap every quarter"),
            ]
        ),
    ]

    private var isLast: Bool { index == slides.count - 1 }
    private var palette: Palette { slides[index].palette }

    var body: some View {
        ZStack {
            PaletteBackground(palette: palette)
            VStack(spacing: 0) {
                HStack {
                    Spacer()
                    Button("Skip", action: finish)
                        .font(.subheadline.weight(.semibold))
                        .padding(.horizontal, 14)
                        .padding(.vertical, 8)
                        .background(.ultraThinMaterial, in: .capsule)
                        .opacity(isLast ? 0 : 1)
                        .disabled(isLast)
                        .accessibilityHidden(isLast)
                }
                .padding(.horizontal, 20)
                .padding(.top, 8)

                TabView(selection: $index.animation(.snappy)) {
                    ForEach(slides) { slide in
                        page(slide)
                            .tag(slide.id)
                    }
                }
                .tabViewStyle(.page(indexDisplayMode: .never))

                dots
                    .padding(.bottom, 20)
                Button(isLast ? "Begin my journey" : "Next") {
                    if isLast { finish() } else { withAnimation(.snappy) { index += 1 } }
                }
                .buttonStyle(PrimaryButtonStyle(tint: palette.foreground, foreground: palette.onForeground))
                .padding(.horizontal, 24)
                .padding(.bottom, 24)
                .contentTransition(.opacity)
            }
        }
        .foregroundStyle(palette.foreground)
        .animation(.easeInOut(duration: 0.5), value: index)
        .sensoryFeedback(.selection, trigger: index)
        .onAppear { appeared = true }
    }

    private var dots: some View {
        HStack(spacing: 8) {
            ForEach(slides) { slide in
                Capsule()
                    .fill(palette.foreground.opacity(slide.id == index ? 0.95 : 0.3))
                    .frame(width: slide.id == index ? 22 : 7, height: 7)
            }
        }
        .animation(.spring(duration: 0.35), value: index)
        .accessibilityElement()
        .accessibilityLabel("Page \(index + 1) of \(slides.count)")
    }

    private func page(_ slide: Slide) -> some View {
        let isCurrent = slide.id == index
        return ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                Spacer(minLength: slide.points.isEmpty ? 80 : 24)
                ZStack {
                    Circle()
                        .fill(slide.palette.foreground.opacity(0.12))
                        .frame(width: 104, height: 104)
                    Circle()
                        .strokeBorder(slide.palette.foreground.opacity(0.25), lineWidth: 1)
                        .frame(width: 132, height: 132)
                        .scaleEffect(isCurrent && appeared ? 1 : 0.8)
                        .opacity(isCurrent && appeared ? 1 : 0)
                    Image(systemName: slide.symbol)
                        .font(.system(size: 46))
                        .symbolEffect(.bounce, value: isCurrent)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .animation(.spring(duration: 0.6).delay(0.1), value: isCurrent)

                Text(slide.eyebrow)
                    .font(.caption.weight(.semibold))
                    .tracking(2)
                    .opacity(0.7)
                Text(slide.title)
                    .font(Typography.display(38))
                    .fixedSize(horizontal: false, vertical: true)
                Text(slide.body)
                    .font(.title3)
                    .opacity(0.85)
                    .fixedSize(horizontal: false, vertical: true)

                if !slide.points.isEmpty {
                    VStack(alignment: .leading, spacing: 14) {
                        ForEach(Array(slide.points.enumerated()), id: \.offset) { offset, point in
                            HStack(spacing: 14) {
                                Image(systemName: point.symbol)
                                    .font(.body.weight(.semibold))
                                    .foregroundStyle(slide.palette.accent)
                                    .frame(width: 28)
                                Text(point.text)
                                    .font(.subheadline.weight(.medium))
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                            .opacity(isCurrent ? 1 : 0)
                            .offset(y: isCurrent ? 0 : 12)
                            .animation(.spring(duration: 0.5).delay(0.15 + Double(offset) * 0.08), value: isCurrent)
                        }
                    }
                    .padding(18)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(slide.palette.foreground.opacity(0.1), in: .rect(cornerRadius: 22))
                }
            }
            .padding(.horizontal, 28)
            .padding(.bottom, 12)
        }
        .scrollBounceBehavior(.basedOnSize)
        .scrollIndicators(.hidden)
        .accessibilityElement(children: .combine)
    }

    private func finish() {
        WelcomeGate.markSeen()
        onFinish()
    }
}
