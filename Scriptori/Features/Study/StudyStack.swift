import ScriptoriKit
import SwiftUI

/// Bookmarks, Journal and Notes popping up out of the My Study tab in a straight column, each
/// small tile with its name beside it.
struct StudyStack: View {
    @Binding var isOpen: Bool
    let onPick: (AppModel.StudySection) -> Void

    @Environment(AppModel.self) private var model
    @Environment(\.appTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private let sections = AppModel.StudySection.allCases

    var body: some View {
        ZStack(alignment: .bottom) {
            if isOpen {
                Rectangle()
                    .fill(.black.opacity(0.32))
                    .background(.ultraThinMaterial.opacity(0.4))
                    .ignoresSafeArea()
                    .onTapGesture { close() }
                    .transition(.opacity)
                    .accessibilityLabel("Close My Study")
                    .accessibilityAddTraits(.isButton)
            }
            VStack(spacing: 10) {
                ForEach(Array(sections.enumerated()), id: \.element) { index, section in
                    let fromBottom = sections.count - 1 - index
                    item(section)
                        // Rises straight up from the tab, bottom item first, like a Mac dock stack.
                        .offset(y: isOpen || reduceMotion ? 0 : CGFloat(fromBottom + 1) * 14)
                        .opacity(isOpen ? 1 : 0)
                        .animation(
                            .easeOut(duration: 0.2).delay(isOpen && !reduceMotion ? Double(fromBottom) * 0.03 : 0),
                            value: isOpen
                        )
                }
            }
            .padding(.bottom, 112)
        }
        .allowsHitTesting(isOpen)
        .sensoryFeedback(.impact(weight: .light), trigger: isOpen)
    }

    private func item(_ section: AppModel.StudySection) -> some View {
        let colors = theme.coverColors(seed: section.rawValue)
        return Button {
            close()
            onPick(section)
        } label: {
            ZStack {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(LinearGradient(colors: colors.colors, startPoint: .topLeading, endPoint: .bottomTrailing))
                    .shadow(color: .black.opacity(0.25), radius: 5, y: 3)
                Image(systemName: section.symbol)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(colors.foreground)
            }
            .frame(width: 29, height: 29)
            // The name sits to the left of the tile, so the tiles line up over the tab.
            .overlay(alignment: .leading) {
                HStack(spacing: 6) {
                    Text(section.title).font(.subheadline.weight(.semibold))
                    Text("\(count(section))")
                        .font(.caption.weight(.bold).monospacedDigit())
                        .opacity(0.6)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .background(.regularMaterial, in: .capsule)
                .foregroundStyle(.primary)
                .fixedSize()
                .alignmentGuide(.leading) { $0[.trailing] + 12 }
            }
        }
        .buttonStyle(StackItemStyle())
        .accessibilityLabel("\(section.title), \(count(section))")
    }

    private func count(_ section: AppModel.StudySection) -> Int {
        switch section {
        case .bookmarks: model.bookmarks.verseCount
        case .journal: model.reflections.count
        case .notes: model.verseNotes.noteCount
        }
    }

    private func close() {
        withAnimation(.easeOut(duration: 0.18)) { isOpen = false }
    }
}

private struct StackItemStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 1.12 : 1)
            .animation(.spring(duration: 0.2), value: configuration.isPressed)
    }
}
