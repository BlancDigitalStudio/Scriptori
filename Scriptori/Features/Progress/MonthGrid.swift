import ScriptoriKit
import SwiftUI

/// One month as a grid of squares, Sunday to Saturday: a day the reader spent in the Word is
/// coloured with one of the palette's shades. The shade is only decoration, not a measure.
/// Tapping a day says what was read.
struct MonthGrid: View {
    @Environment(AppModel.self) private var model
    @Environment(\.appTheme) private var theme
    @Environment(\.colorScheme) private var colorScheme

    /// The first day of the month shown.
    @State private var month = MonthGrid.firstOfMonth(DayKey(AppClock.now))
    @State private var selected: DayKey?

    private static let weekdays = ["S", "M", "T", "W", "T", "F", "S"]
    private let columns = Array(repeating: GridItem(.flexible(), spacing: 6), count: 7)

    private var isLight: Bool { colorScheme == .light }

    var body: some View {
        let log = model.activity
        let today = DayKey(AppClock.now)
        VStack(alignment: .leading, spacing: 14) {
            header(today: today)
            VStack(spacing: 8) {
                LazyVGrid(columns: columns, spacing: 6) {
                    ForEach(0..<7, id: \.self) { index in
                        Text(Self.weekdays[index])
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(.secondary)
                            .frame(maxWidth: .infinity)
                    }
                }
                LazyVGrid(columns: columns, spacing: 6) {
                    ForEach(Array(cells.enumerated()), id: \.offset) { _, day in
                        if let day {
                            cell(day, level: log.level(on: day), today: today)
                        } else {
                            Color.clear.aspectRatio(1, contentMode: .fit)
                        }
                    }
                }
            }
            .frame(maxWidth: .infinity)
            .gesture(DragGesture(minimumDistance: 30).onEnded { value in
                if value.translation.width < -40 { step(1, today: today) }
                if value.translation.width > 40 { step(-1, today: today) }
            })
            footer(log: log)
        }
        .animation(.easeInOut(duration: 0.2), value: selected)
        .sensoryFeedback(.selection, trigger: selected)
    }

    private func header(today: DayKey) -> some View {
        HStack {
            Text(month.startDate(), format: .dateTime.month(.wide).year())
                .font(Typography.heading())
                .contentTransition(.opacity)
            Spacer()
            Button { step(-1, today: today) } label: { Image(systemName: "chevron.left") }
                .disabled(!canStep(-1, today: today))
                .accessibilityLabel("Previous month")
            Button { step(1, today: today) } label: { Image(systemName: "chevron.right") }
                .disabled(!canStep(1, today: today))
                .padding(.leading, 14)
                .accessibilityLabel("Next month")
        }
        .font(.subheadline.weight(.semibold))
        .buttonStyle(.borderless)
    }

    private func cell(_ day: DayKey, level: Int, today: DayKey) -> some View {
        let isFuture = day > today
        // Light mode sits on a near-white card, so empty days need more ink to read as squares.
        let emptyOpacity = isLight ? (isFuture ? 0.07 : 0.16) : (isFuture ? 0.04 : 0.09)
        let fill: Color = level == 0 ? theme.tint.opacity(emptyOpacity) : shade(for: day)
        return RoundedRectangle(cornerRadius: 6, style: .continuous)
            .fill(fill)
            .aspectRatio(1, contentMode: .fit)
            .overlay {
                if level == 0, isLight, !isFuture {
                    RoundedRectangle(cornerRadius: 6, style: .continuous).strokeBorder(theme.tint.opacity(0.18), lineWidth: 0.5)
                }
                if day == today {
                    RoundedRectangle(cornerRadius: 6, style: .continuous).strokeBorder(theme.tint, lineWidth: 1.5)
                }
                if day == selected {
                    RoundedRectangle(cornerRadius: 6, style: .continuous).strokeBorder(.primary, lineWidth: 2)
                }
            }
            .scaleEffect(day == selected ? 1.08 : 1)
            .animation(.spring(duration: 0.25), value: selected)
            .onTapGesture {
                guard !isFuture else { return }
                selected = selected == day ? nil : day
            }
            .accessibilityElement()
            .accessibilityLabel(day.startDate().formatted(.dateTime.month().day()))
            .accessibilityValue(level == 0 ? "Nothing read" : "Read")
            .accessibilityAddTraits(.isButton)
    }

    /// What was read on the tapped day. Nothing shows until a day is tapped: the streak
    /// already says how many days were read.
    @ViewBuilder
    private func footer(log: ActivityLog) -> some View {
        if let selected {
            Text(summary(of: selected, log: log))
                .font(.footnote)
                .foregroundStyle(.secondary)
                .lineLimit(2)
                .frame(maxWidth: .infinity, alignment: .leading)
                .transition(.opacity)
        }
    }

    /// A day's shade, picked from the palette by its date so it never changes: a mix of
    /// colours with no meaning attached.
    private func shade(for day: DayKey) -> Color {
        // The faintest shade barely shows against the light card, so light mode starts one deeper.
        let ramp = isLight ? Array(theme.ramp.dropFirst()) : theme.ramp
        var seed = UInt64(day.year * 400 + day.month * 32 + day.day) &* 0x9E37_79B9_7F4A_7C15
        seed ^= seed >> 29
        return ramp[Int(seed % UInt64(ramp.count))]
    }

    private func summary(of day: DayKey, log: ActivityLog) -> String {
        let date = day.startDate().formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day())
        guard let activity = log.days[day], activity.level > 0 else { return "\(date) · Nothing read" }
        guard !activity.chapterIDs.isEmpty else { return "\(date) · Counted toward your streak" }
        let chapters = activity.chapterIDs.compactMap { id -> String? in
            guard let parsed = ChapterID.parse(id) else { return nil }
            return "\(model.book(id: parsed.bookID)?.name ?? parsed.bookID) \(parsed.number)"
        }
        var parts = [date, chapters.joined(separator: ", ")]
        if activity.savedVerses > 0 { parts.append("\(activity.savedVerses) saved") }
        if activity.notes > 0 { parts.append("\(activity.notes) note\(activity.notes == 1 ? "" : "s")") }
        return parts.joined(separator: " · ")
    }

    // MARK: Month layout

    /// Blank cells before the 1st, so it lands under its weekday, then every day of the month.
    private var cells: [DayKey?] {
        let calendar = Calendar.current
        let start = month.startDate()
        let leading = calendar.component(.weekday, from: start) - 1
        let count = calendar.range(of: .day, in: .month, for: start)?.count ?? 30
        return Array(repeating: nil, count: leading) + (0..<count).map { month.adding(days: $0) }
    }

    private static func firstOfMonth(_ day: DayKey) -> DayKey {
        DayKey(year: day.year, month: day.month, day: 1)
    }

    private func shifted(_ months: Int) -> DayKey {
        let date = Calendar.current.date(byAdding: .month, value: months, to: month.startDate()) ?? month.startDate()
        return Self.firstOfMonth(DayKey(date))
    }

    /// Back a year at most, and never past this month.
    private func canStep(_ months: Int, today: DayKey) -> Bool {
        let target = shifted(months)
        let current = Self.firstOfMonth(today)
        return target <= current && target.days(until: current) <= 366
    }

    private func step(_ months: Int, today: DayKey) {
        guard canStep(months, today: today) else { return }
        selected = nil
        withAnimation(.easeInOut(duration: 0.25)) { month = shifted(months) }
    }
}
