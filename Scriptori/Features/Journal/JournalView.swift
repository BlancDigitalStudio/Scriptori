import ScriptoriKit
import SwiftUI

/// The Journal part of a chapter in My Journey. One reflection opens straight away; more than
/// one (the chapter was read again) are listed, the most recently finished first, each by its
/// date with the feeling under it.
struct JournalChapterSection: View {
    @Environment(AppModel.self) private var model
    @Environment(\.appTheme) private var theme
    let chapterID: String

    var body: some View {
        let entries = model.journalEntries(in: chapterID)
        if entries.count == 1, let only = entries.first {
            JournalEntryContent(entry: only.entry, isFinished: only.isFinished)
        } else if entries.isEmpty {
            StudyEmptyState(section: .journal)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(theme.background.ignoresSafeArea())
        } else {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    JourneyHeading(
                        title: "\(JourneyNumber.padded(ChapterID.parse(chapterID)?.number ?? 0)).",
                        subtitle: "\(chapterName) · \(countLabel(entries.count, "reflection"))"
                    )
                    LazyVStack(alignment: .leading, spacing: 0) {
                        ForEach(entries, id: \.entry.id) { item in
                            NavigationLink(value: JourneyRoute.entry(item.entry.id)) {
                                row(item)
                            }
                            .buttonStyle(.plain)
                            JourneyDivider()
                        }
                    }
                }
                .padding(.horizontal, 24)
                .padding(.bottom, 24)
            }
            .themedBackground(theme)
        }
    }

    private var chapterName: String {
        guard let parsed = ChapterID.parse(chapterID) else { return chapterID }
        return "\(model.book(id: parsed.bookID)?.name ?? parsed.bookID) \(parsed.number)"
    }

    private func row(_ item: JournalItem) -> some View {
        HStack(alignment: .center) {
            VStack(alignment: .leading, spacing: 6) {
                Text(JourneyDate.text(item.date))
                    .font(.system(size: 22, design: .serif))
                    .foregroundStyle(.primary)
                HStack(spacing: 6) {
                    if let feeling = item.entry.feelingLabel {
                        FeelingChip(label: feeling, symbol: item.entry.feelingSymbol)
                    }
                    if !item.isFinished {
                        Text("In progress")
                            .font(.caption.weight(.medium))
                            .foregroundStyle(.secondary)
                    }
                }
            }
            Spacer()
            Image(systemName: "arrow.up.right")
                .font(.subheadline.weight(.medium))
                .foregroundStyle(.secondary)
        }
        .padding(.vertical, 14)
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
    }
}

/// A journal entry, finished or still being written, with whether it can be edited here.
struct JournalItem {
    let entry: ReflectionEntry
    let isFinished: Bool
    /// When it was finished, or last worked on while unfinished.
    var date: Date { isFinished ? entry.createdAt : entry.lastModified }
}

/// The feeling picked for a reflection, as a small chip.
struct FeelingChip: View {
    let label: String
    var symbol: String?

    var body: some View {
        HStack(spacing: 4) {
            if let symbol { Image(systemName: symbol).font(.caption2) }
            Text(label)
        }
        .font(.caption.weight(.semibold))
        .padding(.horizontal, 10)
        .padding(.vertical, 4)
        .background(.tint.opacity(0.14), in: .capsule)
        .foregroundStyle(.tint)
    }
}

/// A takeaway on its own line, with a small mark before it.
private struct TakeawayLabelStyle: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            configuration.icon.font(.caption2).foregroundStyle(.tint)
            configuration.title
        }
    }
}

/// One journal entry pushed from a chapter's list of reflections.
struct JournalDetailView: View {
    @Environment(AppModel.self) private var model
    let entryID: UUID

    var body: some View {
        if let entry = model.reflections.first(where: { $0.id == entryID }) {
            JournalEntryContent(entry: entry, isFinished: true)
                .navigationTitle(entry.chapterReference)
        } else if let draft = model.startedReflections.first(where: { $0.id == entryID }) {
            JournalEntryContent(entry: draft, isFinished: false)
                .navigationTitle(draft.chapterReference)
        } else {
            ContentUnavailableView("Entry not found", systemImage: "book.closed")
        }
    }
}

/// What a reflection says: the feeling, the takeaways and each answered question. A finished
/// one can be edited; one still being written is finished from Today.
struct JournalEntryContent: View {
    @Environment(AppModel.self) private var model
    @Environment(\.appTheme) private var theme
    let entry: ReflectionEntry
    let isFinished: Bool

    @State private var chapter: BibleChapter?
    @State private var isEditing = false

    var body: some View {
        List {
            Section {
                if let feeling = entry.feelingLabel {
                    // A plain row: a `Label` inside `LabeledContent` left a large empty gap here.
                    HStack(spacing: 8) {
                        Text("Feeling").font(Typography.heading(19)).foregroundStyle(.tint)
                        Spacer()
                        Image(systemName: entry.feelingSymbol ?? "heart.text.square").foregroundStyle(.tint)
                        Text(feeling).foregroundStyle(.secondary)
                    }
                }
                if !entry.takeaways.isEmpty {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Key takeaways").font(Typography.heading(19)).foregroundStyle(.tint)
                        // One per line, so each reads on its own.
                        ForEach(entry.takeaways, id: \.self) { takeaway in
                            Label(takeaway, systemImage: "sparkle")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                                .labelStyle(TakeawayLabelStyle())
                        }
                    }
                    .padding(.vertical, 2)
                }
                if isFinished {
                    LabeledContent("Written", value: entry.createdAt.formatted(date: .abbreviated, time: .omitted))
                    if let updatedAt = entry.updatedAt {
                        LabeledContent("Edited", value: updatedAt.formatted(date: .abbreviated, time: .shortened))
                    }
                } else {
                    Label("Still in progress. Finish it on Today.", systemImage: "hourglass")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
            }
            ForEach(entry.answers.filter(\.isAnswered), id: \.questionID) { answer in
                Section {
                    if let choice = answer.choice {
                        // The picked option, drawn like the selected chip in the reflection.
                        Text(choice)
                            .font(.subheadline.weight(.medium))
                            .padding(.horizontal, 14)
                            .padding(.vertical, 9)
                            .background(.tint, in: .capsule)
                            .foregroundStyle(.white)
                    }
                    if !answer.text.isEmpty {
                        Text(answer.text)
                    }
                } header: {
                    // The question, in the palette's colour like the labels above.
                    Text(answer.prompt)
                        .font(Typography.heading(20))
                        .foregroundStyle(.tint)
                        .textCase(nil)
                }
            }
        }
        .themedBackground(theme)
        .toolbar {
            if isFinished {
                Button("Edit") { isEditing = true }
                    .disabled(chapter == nil)
            }
        }
        .sheet(isPresented: $isEditing) {
            if let chapter {
                ReflectionView(editing: entry, chapter: chapter, palette: theme.palette)
            }
        }
        .task(id: entry.chapterID) { chapter = await model.chapter(id: entry.chapterID) }
    }
}
