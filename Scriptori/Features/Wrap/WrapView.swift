import ScriptoriKit
import SwiftUI

extension Quarter {
    /// "Oct – Dec".
    var label: String {
        let symbols = Calendar.current.shortMonthSymbols
        return "\(symbols[firstMonth - 1]) – \(symbols[firstMonth + 1])"
    }

    /// "Oct – Dec 2026".
    var longLabel: String { "\(label) \(year)" }
}

// MARK: - Banner on Progress

/// Sits at the top of Progress, but only in a season's last month (March, June, September and
/// December): that season's wrap, ready to play. The rest of the time it isn't shown.
struct WrapBanner: View {
    let onOpen: (QuarterlyWrap) -> Void

    @Environment(AppModel.self) private var model
    @Environment(\.appTheme) private var theme

    /// The wrap appears once the season's last month begins.
    static func isWrapMonth(_ day: DayKey) -> Bool { day.month % 3 == 0 }

    var body: some View {
        let today = DayKey(AppClock.now)
        if Self.isWrapMonth(today) {
            banner(for: model.wrap(for: Quarter(containing: today)))
        }
    }

    private func banner(for wrap: QuarterlyWrap) -> some View {
        let palette = theme.palette
        let days = wrap.daysRead.count
        return Button { if wrap.hasActivity { onOpen(wrap) } } label: {
            ZStack(alignment: .bottomLeading) {
                WrapBackdrop(palette: palette, seed: 3)
                VStack(alignment: .leading, spacing: 8) {
                    Text("\(wrap.quarter.label.uppercased()) · WRAPPED")
                        .font(.caption.weight(.bold))
                        .tracking(2)
                        .foregroundStyle(palette.accent)
                    Text(wrap.hasActivity ? "Your season in the Word" : "Your wrap is waiting")
                        .font(Typography.display(26))
                        .fixedSize(horizontal: false, vertical: true)
                    if wrap.hasActivity {
                        Text("\(days) day\(days == 1 ? "" : "s") in the Word this season")
                            .font(.footnote)
                            .foregroundStyle(palette.secondaryForeground)
                        Label("Play your wrap", systemImage: "play.fill")
                            .font(.subheadline.weight(.bold))
                            .padding(.horizontal, 14)
                            .padding(.vertical, 8)
                            .background(palette.foreground, in: .capsule)
                            .foregroundStyle(palette.onForeground)
                            .padding(.top, 4)
                    } else {
                        Text("Read a chapter this month to fill it in.")
                            .font(.footnote)
                            .foregroundStyle(palette.secondaryForeground)
                    }
                }
                .foregroundStyle(palette.foreground)
                .padding(20)
            }
            .frame(maxWidth: .infinity, minHeight: 190)
            .clipShape(.rect(cornerRadius: 26, style: .continuous))
            .shadow(color: .black.opacity(0.12), radius: 14, y: 8)
        }
        .buttonStyle(.plain)
        // The wrap is always drawn in the palette's dark shades, so the white doodles show.
        .environment(\.colorScheme, .dark)
        .accessibilityLabel("Your \(wrap.quarter.label) wrap")
    }
}

// MARK: - Backdrop

/// The palette's dark gradient with white hand-drawn doodles scattered over it (stars, hearts,
/// squiggles, a spiral, a little sun), each bobbing gently.
struct WrapBackdrop: View {
    let palette: Palette
    var seed = 0

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// Where each doodle sits, as fractions of the backdrop, its size as a fraction of the
    /// width, and its tilt.
    private struct Placement {
        let doodle: Doodle.Kind
        let x: CGFloat, y: CGFloat, size: CGFloat, angle: Double
    }

    /// For the wide banner: scattered round the edges of the card.
    private static let bannerPlacements: [Placement] = [
        Placement(doodle: .star, x: 0.82, y: 0.12, size: 0.16, angle: 12),
        Placement(doodle: .squiggle, x: 0.18, y: 0.08, size: 0.3, angle: -8),
        Placement(doodle: .heart, x: 0.12, y: 0.62, size: 0.12, angle: -14),
        Placement(doodle: .spiral, x: 0.86, y: 0.52, size: 0.17, angle: 0),
        Placement(doodle: .sparkle, x: 0.56, y: 0.22, size: 0.09, angle: 0),
        Placement(doodle: .sun, x: 0.78, y: 0.86, size: 0.2, angle: 10),
        Placement(doodle: .loops, x: 0.3, y: 0.92, size: 0.34, angle: 4),
        Placement(doodle: .sparkle, x: 0.08, y: 0.34, size: 0.07, angle: 20),
        Placement(doodle: .star, x: 0.5, y: 0.05, size: 0.08, angle: -20),
    ]

    /// For a full-screen wrap page: a band under the header, the right edge, and the bottom,
    /// clear of the text that runs down the left and middle.
    private static let pagePlacements: [Placement] = [
        Placement(doodle: .squiggle, x: 0.3, y: 0.19, size: 0.3, angle: -6),
        Placement(doodle: .star, x: 0.82, y: 0.2, size: 0.15, angle: 12),
        Placement(doodle: .sparkle, x: 0.6, y: 0.22, size: 0.07, angle: 0),
        Placement(doodle: .spiral, x: 0.9, y: 0.62, size: 0.12, angle: 0),
        Placement(doodle: .sun, x: 0.84, y: 0.88, size: 0.2, angle: 10),
        Placement(doodle: .loops, x: 0.3, y: 0.95, size: 0.34, angle: 4),
        Placement(doodle: .heart, x: 0.12, y: 0.84, size: 0.12, angle: -14),
        Placement(doodle: .sparkle, x: 0.9, y: 0.42, size: 0.06, angle: 20),
        Placement(doodle: .star, x: 0.6, y: 0.91, size: 0.07, angle: -20),
    ]

    var body: some View {
        let colors = rotated(palette.colors, by: seed)
        TimelineView(.animation(minimumInterval: 1 / 20, paused: reduceMotion)) { context in
            let t = reduceMotion ? 0 : context.date.timeIntervalSinceReferenceDate
            GeometryReader { proxy in
                let w = proxy.size.width, h = proxy.size.height
                ZStack(alignment: .topLeading) {
                    LinearGradient(colors: colors, startPoint: seed.isMultiple(of: 2) ? .topLeading : .top, endPoint: seed.isMultiple(of: 2) ? .bottomTrailing : .bottom)
                    // A different handful of doodles on each page.
                    ForEach(Array(doodles(tall: h > w).enumerated()), id: \.offset) { index, place in
                        let size = w * place.size
                        Doodle(kind: place.doodle)
                            .stroke(.white.opacity(0.7), style: StrokeStyle(lineWidth: 2.2, lineCap: .round, lineJoin: .round))
                            .frame(width: size, height: size)
                            .rotationEffect(.degrees(place.angle + sin(t * 0.7 + Double(index)) * 4))
                            .offset(y: CGFloat(sin(t * 0.9 + Double(index) * 1.3)) * 4)
                            .position(x: w * place.x, y: h * place.y)
                    }
                }
                .frame(width: w, height: h)
            }
        }
        .clipped()
        .accessibilityHidden(true)
    }

    /// A different handful on each page. The banner also mirrors every other seed; a page
    /// doesn't, since its text column is on the left.
    private func doodles(tall: Bool) -> [Placement] {
        let all = tall ? Self.pagePlacements : Self.bannerPlacements
        let shift = (seed * 2) % all.count
        let picked = Array(all[shift...] + all[..<shift]).prefix(6)
        guard !tall, !seed.isMultiple(of: 2) else { return Array(picked) }
        return picked.map { Placement(doodle: $0.doodle, x: 1 - $0.x, y: $0.y, size: $0.size, angle: -$0.angle) }
    }

    private func rotated(_ colors: [Color], by seed: Int) -> [Color] {
        guard !colors.isEmpty else { return colors }
        let shift = seed % colors.count
        let order = Array(colors[shift...] + colors[..<shift])
        return seed.isMultiple(of: 2) ? order : order.reversed()
    }
}

/// A simple line drawing, stroked in white like a pen doodle.
struct Doodle: Shape {
    enum Kind { case star, heart, squiggle, spiral, sparkle, sun, loops }
    let kind: Kind

    func path(in rect: CGRect) -> Path {
        let w = rect.width, h = rect.height
        let c = CGPoint(x: rect.midX, y: rect.midY)
        var p = Path()
        switch kind {
        case .star:
            for i in 0...10 {
                let r = i.isMultiple(of: 2) ? w / 2 : w / 4.6
                let a = Double(i) * .pi / 5 - .pi / 2
                let pt = CGPoint(x: c.x + r * cos(a), y: c.y + r * sin(a))
                i == 0 ? p.move(to: pt) : p.addLine(to: pt)
            }
        case .heart:
            p.move(to: CGPoint(x: c.x, y: rect.maxY - h * 0.08))
            p.addCurve(to: CGPoint(x: c.x, y: rect.minY + h * 0.28),
                       control1: CGPoint(x: rect.minX - w * 0.25, y: c.y + h * 0.05),
                       control2: CGPoint(x: rect.minX + w * 0.15, y: rect.minY - h * 0.2))
            p.addCurve(to: CGPoint(x: c.x, y: rect.maxY - h * 0.08),
                       control1: CGPoint(x: rect.maxX - w * 0.15, y: rect.minY - h * 0.2),
                       control2: CGPoint(x: rect.maxX + w * 0.25, y: c.y + h * 0.05))
        case .squiggle:
            for i in 0...40 {
                let f = Double(i) / 40
                let pt = CGPoint(x: rect.minX + w * f, y: c.y + sin(f * .pi * 4) * h * 0.16)
                i == 0 ? p.move(to: pt) : p.addLine(to: pt)
            }
        case .spiral:
            for i in 0...80 {
                let a = Double(i) / 80 * .pi * 5
                let r = w / 2 * Double(i) / 80
                let pt = CGPoint(x: c.x + r * cos(a), y: c.y + r * sin(a))
                i == 0 ? p.move(to: pt) : p.addLine(to: pt)
            }
        case .sparkle:
            p.move(to: CGPoint(x: c.x, y: rect.minY)); p.addLine(to: CGPoint(x: c.x, y: rect.maxY))
            p.move(to: CGPoint(x: rect.minX, y: c.y)); p.addLine(to: CGPoint(x: rect.maxX, y: c.y))
            let d = w * 0.22
            p.move(to: CGPoint(x: c.x - d, y: c.y - d)); p.addLine(to: CGPoint(x: c.x + d, y: c.y + d))
            p.move(to: CGPoint(x: c.x - d, y: c.y + d)); p.addLine(to: CGPoint(x: c.x + d, y: c.y - d))
        case .sun:
            p.addEllipse(in: CGRect(x: c.x - w * 0.2, y: c.y - w * 0.2, width: w * 0.4, height: w * 0.4))
            for i in 0..<8 {
                let a = Double(i) * .pi / 4
                p.move(to: CGPoint(x: c.x + w * 0.3 * cos(a), y: c.y + w * 0.3 * sin(a)))
                p.addLine(to: CGPoint(x: c.x + w * 0.48 * cos(a), y: c.y + w * 0.48 * sin(a)))
            }
        case .loops:
            for i in 0...90 {
                let f = Double(i) / 90
                let a = f * .pi * 8
                let pt = CGPoint(x: rect.minX + w * f + cos(a) * w * 0.06, y: c.y + sin(a) * h * 0.14)
                i == 0 ? p.move(to: pt) : p.addLine(to: pt)
            }
        }
        return p
    }
}

// MARK: - The wrap

/// Story pages, tapped through or played automatically: days, chapters, the longest run,
/// feelings, the themes that stood out, when the reader reads, what they wrote and saved, a verse
/// they kept, and a card to share.
struct WrapView: View {
    let wrap: QuarterlyWrap

    @Environment(AppModel.self) private var model
    @Environment(\.appTheme) private var theme
    @Environment(\.dismiss) private var dismiss

    @State private var index = 0
    @State private var progress = 0.0
    @State private var isPaused = false
    @State private var pressStarted: Date?
    @State private var featured: (verse: BibleVerse, reference: String)?
    @State private var screenWidth: CGFloat = 400

    private let pageDuration = 6.5

    enum Page: Hashable {
        case intro, days, chapters, streak, feelings, takeaways, rhythm, words, verse, summary
    }

    private var pages: [Page] {
        var pages: [Page] = [.intro, .days, .chapters, .streak]
        if !wrap.feelings.isEmpty { pages.append(.feelings) }
        if !wrap.topTakeaways.isEmpty { pages.append(.takeaways) }
        if wrap.readingTime != nil { pages.append(.rhythm) }
        pages.append(.words)
        if featured != nil { pages.append(.verse) }
        pages.append(.summary)
        return pages
    }

    var body: some View {
        let palette = theme.palette
        let pages = pages
        let page = pages[min(index, pages.count - 1)]
        ZStack {
            WrapBackdrop(palette: palette, seed: index)
                .ignoresSafeArea()
                .animation(.easeInOut(duration: 0.6), value: index)
            WrapPageView(page: page, wrap: wrap, featured: featured, palette: palette, onDone: { dismiss() })
                .id(page)
                .transition(.asymmetric(insertion: .opacity.combined(with: .scale(scale: 1.04)), removal: .opacity))
                .padding(.horizontal, 28)
                .padding(.top, 70)
                .padding(.bottom, 40)
        }
        .foregroundStyle(palette.foreground)
        .contentShape(.rect)
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { screenWidth = $0 }
        .gesture(pressGesture(pages: pages))
        .overlay(alignment: .top) { topBar(pages: pages, palette: palette) }
        .statusBarHidden()
        // Always the palette's dark shades, so the white doodles show in light mode too.
        .environment(\.colorScheme, .dark)
        .task(id: index) { await play(pages: pages) }
        .task { featured = await loadFeatured() }
        .sensoryFeedback(.selection, trigger: index)
    }

    private func topBar(pages: [Page], palette: Palette) -> some View {
        VStack(spacing: 12) {
            HStack(spacing: 4) {
                ForEach(pages.indices, id: \.self) { i in
                    GeometryReader { proxy in
                        ZStack(alignment: .leading) {
                            Capsule().fill(palette.foreground.opacity(0.25))
                            Capsule().fill(palette.foreground)
                                .frame(width: proxy.size.width * (i < index ? 1 : i == index ? progress : 0))
                        }
                    }
                    .frame(height: 3)
                }
            }
            HStack {
                Text("Scriptori Wrapped").font(.caption.weight(.bold)).tracking(1)
                Spacer()
                Button { dismiss() } label: {
                    Image(systemName: "xmark")
                        .font(.subheadline.weight(.bold))
                        .frame(width: 32, height: 32)
                        .background(.ultraThinMaterial, in: .circle)
                }
                .accessibilityLabel("Close")
            }
        }
        .foregroundStyle(palette.foreground)
        .padding(.horizontal, 16)
        .padding(.top, 8)
    }

    /// A tap on the left third goes back, anywhere else forward; holding pauses.
    private func pressGesture(pages: [Page]) -> some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { _ in
                if pressStarted == nil { pressStarted = .now }
                isPaused = true
            }
            .onEnded { value in
                let held = pressStarted.map { Date.now.timeIntervalSince($0) } ?? 0
                pressStarted = nil
                isPaused = false
                guard held < 0.3, abs(value.translation.width) < 20, abs(value.translation.height) < 20 else {
                    if value.translation.height > 120 { dismiss() }
                    return
                }
                go(value.location.x < screenWidth / 3 ? -1 : 1, pages: pages)
            }
    }

    private func go(_ step: Int, pages: [Page]) {
        let target = index + step
        guard pages.indices.contains(target) else {
            if step < 0 { progress = 0 }
            return
        }
        withAnimation(.easeInOut(duration: 0.35)) { index = target }
    }

    /// Fills the current page's bar, then moves on. The last page waits.
    private func play(pages: [Page]) async {
        progress = 0
        let tick = 0.05
        while progress < 1 {
            try? await Task.sleep(for: .seconds(tick))
            if Task.isCancelled { return }
            if !isPaused { progress = min(1, progress + tick / pageDuration) }
        }
        if index < pages.count - 1 { go(1, pages: pages) }
    }

    private func loadFeatured() async -> (verse: BibleVerse, reference: String)? {
        guard let saved = wrap.savedVerses.first,
              let chapter = await model.chapter(id: saved.chapterID),
              let verse = chapter.verses.first(where: { $0.number == saved.verse }) else { return nil }
        return (verse, chapter.reference(for: [verse]))
    }
}

// MARK: - Pages

private struct WrapPageView: View {
    let page: WrapView.Page
    let wrap: QuarterlyWrap
    let featured: (verse: BibleVerse, reference: String)?
    let palette: Palette
    let onDone: () -> Void

    @Environment(AppModel.self) private var model
    @State private var appeared = false
    @State private var shareImage: Image?

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            content
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .onAppear { withAnimation(.spring(response: 0.7, dampingFraction: 0.8)) { appeared = true } }
    }

    @ViewBuilder
    private var content: some View {
        switch page {
        case .intro: intro
        case .days: days
        case .chapters: chapters
        case .streak: streak
        case .feelings: feelings
        case .takeaways: takeaways
        case .rhythm: rhythm
        case .words: words
        case .verse: verse
        case .summary: summary
        }
    }

    // MARK: Building blocks

    private func kicker(_ text: String) -> some View {
        Text(text.uppercased())
            .font(.caption.weight(.heavy))
            .tracking(2.5)
            .foregroundStyle(palette.accent)
            .opacity(appeared ? 1 : 0)
    }

    private func headline(_ text: String, size: CGFloat = 40) -> some View {
        Text(text)
            .font(.system(size: size, weight: .heavy, design: .rounded))
            .fixedSize(horizontal: false, vertical: true)
            .offset(y: appeared ? 0 : 24)
            .opacity(appeared ? 1 : 0)
    }

    private func bigNumber(_ value: Int) -> some View {
        CountingNumber(value: appeared ? Double(value) : 0)
            .font(.system(size: 132, weight: .black, design: .rounded))
            .minimumScaleFactor(0.4)
            .lineLimit(1)
            .animation(.easeOut(duration: 1.6), value: appeared)
    }

    private func caption(_ text: String) -> some View {
        Text(text)
            .font(.title3.weight(.medium))
            .foregroundStyle(palette.secondaryForeground)
            .fixedSize(horizontal: false, vertical: true)
            .opacity(appeared ? 1 : 0)
            .animation(.easeIn(duration: 0.6).delay(0.5), value: appeared)
    }

    private func bookName(_ id: String) -> String { model.book(id: id)?.name ?? id }

    // MARK: Pages

    private var intro: some View {
        Group {
            Spacer()
            kicker(wrap.quarter.longLabel)
            headline("Your Spiritual Footprint,\nWrapped.", size: 46)
            caption("A look back at your season in the Word. Tap to keep going.")
            Spacer()
            HStack {
                Spacer()
                RippleDrop(size: 70, tint: palette.accent)
                    .scaleEffect(appeared ? 1 : 0.2)
                Spacer()
            }
            Spacer()
        }
    }

    private var days: some View {
        Group {
            Spacer()
            kicker("You showed up")
            bigNumber(wrap.daysRead.count)
            headline(wrap.daysRead.count == 1 ? "day in the Word" : "days in the Word", size: 32)
            QuarterDots(quarter: wrap.quarter, daysRead: Set(wrap.daysRead), palette: palette, appeared: appeared)
                .padding(.top, 8)
            caption(daysLine)
            Spacer()
        }
    }

    private var daysLine: String {
        let today = DayKey(AppClock.now)
        let end = min(today, wrap.quarter.end())
        let elapsed = max(wrap.quarter.start.days(until: end) + 1, 1)
        let percent = Int((Double(wrap.daysRead.count) / Double(elapsed) * 100).rounded())
        return "That's \(percent)% of the season\(wrap.isFinal(today: today) ? "" : " so far")."
    }

    private var chapters: some View {
        let top = wrap.books.prefix(4)
        let most = top.first?.chapters ?? 1
        return Group {
            Spacer()
            kicker("You read")
            bigNumber(wrap.chaptersRead)
            headline(wrap.chaptersRead == 1 ? "chapter" : "chapters", size: 32)
            VStack(alignment: .leading, spacing: 12) {
                ForEach(Array(top.enumerated()), id: \.offset) { offset, book in
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text(bookName(book.bookID)).font(.headline)
                            Spacer()
                            Text("\(book.chapters)").font(.headline.monospacedDigit())
                        }
                        GeometryReader { proxy in
                            Capsule()
                                .fill(offset == 0 ? palette.accent : palette.foreground.opacity(0.45))
                                .frame(width: appeared ? proxy.size.width * Double(book.chapters) / Double(most) : 0)
                                .animation(.spring(response: 0.9, dampingFraction: 0.8).delay(0.3 + Double(offset) * 0.15), value: appeared)
                        }
                        .frame(height: 10)
                    }
                }
            }
            .padding(.top, 6)
            if let first = top.first, wrap.books.count > 1 {
                caption("Most of them in \(bookName(first.bookID)).")
            }
            Spacer()
        }
    }

    private var streak: some View {
        Group {
            Spacer()
            HStack {
                Spacer()
                RippleDrop(size: 110)
                    .scaleEffect(appeared ? 1 : 0.3)
                Spacer()
            }
            .padding(.bottom, 20)
            kicker("Your longest run")
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                bigNumber(wrap.longestRun)
                Text(wrap.longestRun == 1 ? "day" : "days in a row")
                    .font(.system(size: 26, weight: .heavy, design: .rounded))
            }
            caption("Every drop adds up. Your current streak is \(model.displayedStreak) day\(model.displayedStreak == 1 ? "" : "s").")
            Spacer()
        }
    }

    private var feelings: some View {
        let top = wrap.feelings.prefix(4)
        let total = max(wrap.feelings.reduce(0) { $0 + $1.count }, 1)
        let label = wrap.topFeeling ?? ""
        return Group {
            Spacer()
            kicker("Mostly, you felt")
            Image(systemName: Mood(label: label)?.symbol ?? "heart.text.square.fill")
                .font(.system(size: 76))
                .foregroundStyle(palette.accent)
                .symbolEffect(.bounce, value: appeared)
                .scaleEffect(appeared ? 1 : 0.4)
            headline(label, size: 54)
            VStack(alignment: .leading, spacing: 10) {
                ForEach(Array(top.enumerated()), id: \.offset) { offset, feeling in
                    let share = Double(feeling.count) / Double(total)
                    HStack(spacing: 10) {
                        Text(feeling.label).font(.subheadline.weight(.semibold)).frame(width: 96, alignment: .leading)
                        GeometryReader { proxy in
                            Capsule()
                                .fill(offset == 0 ? palette.accent : palette.foreground.opacity(0.4))
                                .frame(width: appeared ? max(proxy.size.width * share, 8) : 0)
                                .animation(.spring(response: 0.9).delay(0.4 + Double(offset) * 0.12), value: appeared)
                        }
                        .frame(height: 12)
                        Text("\(Int((share * 100).rounded()))%").font(.caption.weight(.bold).monospacedDigit()).frame(width: 40, alignment: .trailing)
                    }
                }
            }
            Spacer()
        }
    }

    private var takeaways: some View {
        Group {
            Spacer()
            kicker("Your top themes")
            headline("What stood out to you", size: 34)
            VStack(alignment: .leading, spacing: 14) {
                ForEach(Array(wrap.topTakeaways.enumerated()), id: \.offset) { offset, takeaway in
                    HStack(alignment: .center, spacing: 16) {
                        Text("\(offset + 1)")
                            .font(.system(size: offset == 0 ? 48 : 34, weight: .black, design: .serif))
                            .foregroundStyle(offset == 0 ? palette.accent : palette.foreground)
                            .frame(width: 44)
                        Text(takeaway)
                            .font(offset == 0 ? .title2.weight(.bold) : .title3.weight(.semibold))
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .offset(x: appeared ? 0 : 320)
                    .opacity(appeared ? 1 : 0)
                    .animation(.spring(response: 0.6, dampingFraction: 0.8).delay(0.25 + Double(offset) * 0.18), value: appeared)
                }
            }
            .padding(.top, 8)
            Spacer()
        }
    }

    private var rhythm: some View {
        let time = wrap.readingTime ?? .morning
        let (symbol, title): (String, String) = switch time {
        case .morning: ("sunrise.fill", "an early riser")
        case .afternoon: ("sun.max.fill", "a midday reader")
        case .evening: ("sunset.fill", "an evening reader")
        case .night: ("moon.stars.fill", "a night owl")
        }
        return Group {
            Spacer()
            Image(systemName: symbol)
                .font(.system(size: 96))
                .symbolRenderingMode(.multicolor)
                .foregroundStyle(palette.accent)
                .scaleEffect(appeared ? 1 : 0.3)
                .rotationEffect(.degrees(appeared ? 0 : -30))
            kicker("Your reading personality")
            headline("You're \(title).", size: 42)
            if let weekday = wrap.favoriteWeekday {
                caption("\(Calendar.current.weekdaySymbols[weekday - 1])s were your day in the Word.")
            }
            Spacer()
        }
    }

    private var words: some View {
        Group {
            Spacer()
            kicker("Your words, your verses")
            headline("You made it personal", size: 36)
            VStack(alignment: .leading, spacing: 20) {
                wordRow(wrap.wordsWritten, "words written in reflections", "pencil.line", delay: 0.2)
                wordRow(wrap.notesWritten, wrap.notesWritten == 1 ? "note under a verse" : "notes under verses", "note.text", delay: 0.4)
                wordRow(wrap.savedVerses.count, wrap.savedVerses.count == 1 ? "verse saved" : "verses saved", "bookmark.fill", delay: 0.6)
            }
            .padding(.top, 8)
            Spacer()
        }
    }

    private func wordRow(_ value: Int, _ label: String, _ symbol: String, delay: Double) -> some View {
        HStack(spacing: 16) {
            Image(systemName: symbol)
                .font(.title2)
                .foregroundStyle(palette.accent)
                .frame(width: 52, height: 52)
                .background(palette.foreground.opacity(0.12), in: .circle)
            VStack(alignment: .leading, spacing: 0) {
                CountingNumber(value: appeared ? Double(value) : 0)
                    .font(.system(size: 40, weight: .black, design: .rounded))
                    .animation(.easeOut(duration: 1.4).delay(delay), value: appeared)
                Text(label).font(.subheadline.weight(.medium)).foregroundStyle(palette.secondaryForeground)
            }
        }
        .opacity(appeared ? 1 : 0)
        .animation(.easeIn(duration: 0.4).delay(delay), value: appeared)
    }

    private var verse: some View {
        Group {
            Spacer()
            kicker("The verse you held onto")
            if let featured {
                Text("“\(featured.verse.text)”")
                    .font(Typography.verse(28, .serif))
                    .fixedSize(horizontal: false, vertical: true)
                    .opacity(appeared ? 1 : 0)
                    .blur(radius: appeared ? 0 : 8)
                    .animation(.easeOut(duration: 1.2), value: appeared)
                Text(featured.reference.uppercased())
                    .font(.footnote.weight(.bold))
                    .tracking(2)
                    .foregroundStyle(palette.secondaryForeground)
            }
            Spacer()
        }
    }

    private var summary: some View {
        let card = WrapSummaryCard(
            wrap: wrap,
            topBook: wrap.books.first.map { bookName($0.bookID) },
            palette: palette
        )
        return Group {
            Spacer(minLength: 0)
            card
                .scaleEffect(appeared ? 1 : 0.85)
                .opacity(appeared ? 1 : 0)
            HStack(spacing: 12) {
                if let shareImage {
                    ShareLink(item: shareImage, preview: SharePreview("My \(wrap.quarter.label) in the Word", image: shareImage)) {
                        Label("Share", systemImage: "square.and.arrow.up").frame(maxWidth: .infinity)
                    }
                    .buttonStyle(PrimaryButtonStyle(tint: palette.foreground, foreground: palette.onForeground))
                }
                Button("Done", action: onDone)
                    .buttonStyle(PrimaryButtonStyle(tint: palette.foreground.opacity(0.18), foreground: palette.foreground))
            }
            Spacer(minLength: 0)
        }
        // Rendered once, not on every redraw.
        .task { shareImage = card.rendered() }
    }
}

/// Every day of the quarter as a dot, lit when the reader showed up. Lights up in order.
private struct QuarterDots: View {
    let quarter: Quarter
    let daysRead: Set<DayKey>
    let palette: Palette
    let appeared: Bool

    var body: some View {
        let start = quarter.start
        let count = quarter.dayCount()
        let leading = Calendar.current.component(.weekday, from: start.startDate()) - 1
        let weeks = (leading + count + 6) / 7
        HStack(alignment: .top, spacing: 4) {
            ForEach(0..<weeks, id: \.self) { week in
                VStack(spacing: 4) {
                    ForEach(0..<7, id: \.self) { weekday in
                        let offset = week * 7 + weekday - leading
                        let day = start.adding(days: offset)
                        let inQuarter = offset >= 0 && offset < count
                        let lit = inQuarter && daysRead.contains(day)
                        Circle()
                            .fill(lit ? palette.accent : palette.foreground.opacity(inQuarter ? 0.16 : 0))
                            .frame(width: 13, height: 13)
                            .scaleEffect(appeared || !lit ? 1 : 0.1)
                            .animation(.spring(response: 0.4, dampingFraction: 0.6).delay(0.2 + Double(max(offset, 0)) * 0.012), value: appeared)
                    }
                }
            }
        }
        .accessibilityHidden(true)
    }
}

/// The last page's card, also rendered as an image to share.
private struct WrapSummaryCard: View {
    let wrap: QuarterlyWrap
    let topBook: String?
    let palette: Palette

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            VStack(alignment: .leading, spacing: 4) {
                Text("MY \(wrap.quarter.longLabel.uppercased())")
                    .font(.caption.weight(.heavy))
                    .tracking(2)
                    .foregroundStyle(palette.accent)
                Text("Spiritual Footprint")
                    .font(.system(size: 30, weight: .heavy, design: .rounded))
            }
            Grid(alignment: .leading, horizontalSpacing: 18, verticalSpacing: 16) {
                GridRow {
                    cell("\(wrap.daysRead.count)", "days in the Word")
                    cell("\(wrap.chaptersRead)", "chapters read")
                }
                GridRow {
                    cell("\(wrap.longestRun)", "longest run")
                    cell(wrap.topFeeling ?? "—", "felt mostly")
                }
            }
            if let topBook {
                Divider().overlay(palette.foreground.opacity(0.3))
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Top book").font(.caption).foregroundStyle(palette.secondaryForeground)
                        Text(topBook).font(.headline)
                    }
                    Spacer()
                    if let theme = wrap.topTakeaways.first {
                        VStack(alignment: .trailing, spacing: 2) {
                            Text("Top theme").font(.caption).foregroundStyle(palette.secondaryForeground)
                            Text(theme).font(.headline).lineLimit(1)
                        }
                    }
                }
            }
            HStack(spacing: 6) {
                Image(systemName: "leaf.fill")
                Text("Scriptori")
            }
            .font(.caption.weight(.bold))
            .foregroundStyle(palette.secondaryForeground)
        }
        .foregroundStyle(palette.foreground)
        .padding(24)
        .frame(width: 330, alignment: .leading)
        .background(
            LinearGradient(colors: palette.colors.reversed(), startPoint: .topLeading, endPoint: .bottomTrailing),
            in: .rect(cornerRadius: 28, style: .continuous)
        )
        .overlay(RoundedRectangle(cornerRadius: 28, style: .continuous).strokeBorder(palette.foreground.opacity(0.2)))
    }

    private func cell(_ value: String, _ label: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value)
                .font(.system(size: 30, weight: .black, design: .rounded))
                .lineLimit(1)
                .minimumScaleFactor(0.5)
            Text(label).font(.caption).foregroundStyle(palette.secondaryForeground)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @MainActor
    func rendered() -> Image {
        let renderer = ImageRenderer(content: padding(16).background(palette.colors[0]))
        renderer.scale = 3
        return renderer.uiImage.map { Image(uiImage: $0) } ?? Image(systemName: "leaf.fill")
    }
}
