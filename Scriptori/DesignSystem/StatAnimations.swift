import SwiftUI

/// The streak's symbol: a water drop that bobs gently over soft ripples spreading beneath it.
/// Stands in everywhere the app used to show a flame.
struct RippleDrop: View {
    var size: CGFloat = 18
    /// Off for a streak of zero: the drop is shown still and faded.
    var isActive = true
    var tint: Color?

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    static let water = LinearGradient(colors: [Color(hex: 0xA9DDF0), Color(hex: 0x4E9FC0)], startPoint: .top, endPoint: .bottom)

    var body: some View {
        let animate = isActive && !reduceMotion
        TimelineView(.animation(minimumInterval: 1 / 30, paused: !animate)) { context in
            let t = animate ? context.date.timeIntervalSinceReferenceDate : 0
            ZStack(alignment: .bottom) {
                if isActive {
                    ForEach(0..<2, id: \.self) { ring in
                        let phase = (t / 2.2 + Double(ring) / 2).truncatingRemainder(dividingBy: 1)
                        Ellipse()
                            .stroke(fill, lineWidth: max(1, size * 0.06))
                            .frame(width: size * (0.5 + 1.3 * phase), height: size * (0.16 + 0.42 * phase))
                            .opacity(animate ? (1 - phase) * 0.7 : 0.35)
                            .offset(y: size * 0.12)
                    }
                }
                Image(systemName: "drop.fill")
                    .font(.system(size: size, weight: .semibold))
                    .foregroundStyle(fill)
                    .opacity(isActive ? 1 : 0.45)
                    .offset(y: animate ? -CGFloat(abs(sin(t * 1.4))) * size * 0.12 : 0)
            }
            .frame(width: size * 1.3, height: size * 1.3, alignment: .bottom)
        }
        .accessibilityHidden(true)
    }

    private var fill: AnyShapeStyle {
        tint.map { AnyShapeStyle($0) } ?? AnyShapeStyle(Self.water)
    }
}

/// Longest streak: a trophy with a glossy shine sweeping across it, again and again.
struct ShiningTrophy: View {
    var size: CGFloat = 24
    var tint: Color = Color(hex: 0xD9A441)

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private let cycle = 2.6
    private let sweepDuration = 0.9

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 30, paused: reduceMotion)) { context in
            let t = context.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: cycle)
            let sweep = t / sweepDuration
            trophy
                .overlay {
                    if !reduceMotion, sweep < 1 {
                        LinearGradient(colors: [.clear, .white.opacity(0.9), .clear], startPoint: .leading, endPoint: .trailing)
                            .frame(width: size * 0.4)
                            .rotationEffect(.degrees(20))
                            .offset(x: CGFloat(sweep * 2 - 1) * size)
                            .mask(trophy)
                    }
                }
                .frame(width: size * 1.3, height: size * 1.3)
        }
        .accessibilityHidden(true)
    }

    private var trophy: some View {
        Image(systemName: "trophy.fill")
            .font(.system(size: size, weight: .semibold))
            .foregroundStyle(tint)
    }
}

/// Chapters: a book whose right half stays put while its left cover swings open and shut
/// around the spine.
struct OpeningBook: View {
    var size: CGFloat = 24
    var tint: Color = .accentColor

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private let period = 1.75

    var body: some View {
        TimelineView(.periodic(from: .now, by: period)) { context in
            let isOpen = reduceMotion || Int(context.date.timeIntervalSinceReferenceDate / period) % 2 == 0
            let leaf = CGSize(width: size * 0.48, height: size * 0.7)
            let corner = size * 0.08
            ZStack {
                RoundedRectangle(cornerRadius: corner, style: .continuous)
                    .fill(tint)
                    .overlay { lines(width: leaf.width) }
                    .frame(width: leaf.width, height: leaf.height)
                    .offset(x: leaf.width / 2)
                RoundedRectangle(cornerRadius: corner, style: .continuous)
                    .fill(tint)
                    .overlay {
                        lines(width: leaf.width).opacity(isOpen ? 1 : 0)
                    }
                    .brightness(isOpen ? 0 : -0.08)
                    .frame(width: leaf.width, height: leaf.height)
                    .rotation3DEffect(.degrees(isOpen ? 0 : 180), axis: (x: 0, y: 1, z: 0), anchor: .trailing, perspective: 0.4)
                    .offset(x: -leaf.width / 2)
            }
            .animation(.easeInOut(duration: 0.31), value: isOpen)
            .frame(width: size * 1.3, height: size * 1.3)
        }
        .accessibilityHidden(true)
    }

    private func lines(width: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: size * 0.08) {
            ForEach(0..<3, id: \.self) { _ in
                Capsule().fill(Color(.systemBackground).opacity(0.7)).frame(width: width * 0.55, height: max(1, size * 0.05))
            }
        }
    }
}

/// Reflections: a chat bubble with three dots typing inside it, then lines of text filling in.
struct TypingBubble: View {
    var size: CGFloat = 24
    var tint: Color = .accentColor

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private let cycle = 3.4
    private let typing = 1.8

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 30, paused: reduceMotion)) { context in
            let t = reduceMotion ? cycle - 0.4 : context.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: cycle)
            // 0 while typing, rising to 1 as the lines write in, then fading out at the end.
            let written = min(max((t - typing) / 0.4, 0), 1) * min(max((cycle - t) / 0.2, 0), 1)
            let ink = Color(.systemBackground)
            Image(systemName: "bubble.fill")
                .font(.system(size: size, weight: .semibold))
                .foregroundStyle(tint)
                .overlay {
                    ZStack {
                        HStack(spacing: size * 0.09) {
                            ForEach(0..<3, id: \.self) { dot in
                                Circle()
                                    .fill(ink)
                                    .frame(width: size * 0.14, height: size * 0.14)
                                    .offset(y: -CGFloat(max(0, sin(t * 7 - Double(dot) * 0.9))) * size * 0.08)
                            }
                        }
                        .opacity(t < typing ? 1 : 0)
                        VStack(alignment: .leading, spacing: size * 0.09) {
                            Capsule().fill(ink).frame(width: size * 0.56, height: size * 0.09)
                            Capsule().fill(ink).frame(width: size * 0.36, height: size * 0.09)
                        }
                        .frame(width: size * 0.56, alignment: .leading)
                        .scaleEffect(x: written, anchor: .leading)
                        .opacity(written > 0 ? 1 : 0)
                    }
                    // The bubble's body sits a little above its centre; its tail is below.
                    .offset(y: -size * 0.05)
                }
                .frame(width: size * 1.3, height: size * 1.3)
        }
        .accessibilityHidden(true)
    }
}

/// A number that counts up to `value` when it changes (and from zero when it first appears).
struct CountingNumber: View, @preconcurrency Animatable {
    var value: Double

    var animatableData: Double {
        get { value }
        set { value = newValue }
    }

    var body: some View {
        Text("\(Int(value.rounded()))").monospacedDigit()
    }
}
