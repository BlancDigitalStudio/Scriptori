import ScriptoriKit
import SwiftUI

/// The pill on the Today header: shows the Bible the reader is in and lets them switch it.
/// Switching keeps them on the same card. Lists only the versions this reader may have (no KJV in the UK).
struct TranslationMenu: View {
    @Environment(AppModel.self) private var model
    let selection: BibleTranslation
    let foreground: Color
    let onSelect: (BibleTranslation) -> Void

    var body: some View {
        Menu {
            Picker("Bible version", selection: Binding(get: { selection }, set: onSelect)) {
                ForEach(model.availableTranslations) { translation in
                    Text("\(translation.code) · \(translation.name)").tag(translation)
                }
            }
        } label: {
            HStack(spacing: 4) {
                Text(selection.code)
                Image(systemName: "chevron.down")
                    .font(.system(size: 9, weight: .bold))
                    .opacity(0.7)
            }
            .font(.caption.weight(.bold))
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(foreground.opacity(0.16), in: .capsule)
            .foregroundStyle(foreground)
        }
        .accessibilityLabel("Bible version: \(selection.name)")
        .accessibilityHint("Change version")
    }
}

/// One large choice per bundled Bible, for onboarding.
struct TranslationOptionList: View {
    @Environment(AppModel.self) private var model
    let selection: BibleTranslation
    let foreground: Color
    let onSelect: (BibleTranslation) -> Void

    var body: some View {
        VStack(spacing: 10) {
            ForEach(model.availableTranslations) { translation in
                let isSelected = translation == selection
                Button { onSelect(translation) } label: {
                    HStack(spacing: 14) {
                        Text(translation.code)
                            .font(.headline.monospaced())
                            .frame(width: 52)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(translation.name).font(.headline)
                            Text(translation.blurb)
                                .font(.footnote)
                                .opacity(0.75)
                                .multilineTextAlignment(.leading)
                        }
                        Spacer()
                        if isSelected { Image(systemName: "checkmark.circle.fill") }
                    }
                    .padding(.horizontal, 18)
                    .padding(.vertical, 14)
                    .background(foreground.opacity(isSelected ? 0.28 : 0.1), in: .rect(cornerRadius: 18))
                    .overlay(RoundedRectangle(cornerRadius: 18).strokeBorder(foreground.opacity(isSelected ? 0.6 : 0.15)))
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .foregroundStyle(foreground)
                .sensoryFeedback(.selection, trigger: isSelected)
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
        }
    }
}
