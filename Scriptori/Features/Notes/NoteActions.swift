import Foundation
import ScriptoriKit

/// Writing, changing and deleting the notes under verse cards, from Today or from Journey.
///
/// A note belongs to one reading of a chapter. The reading on Today keeps its notes in its
/// progress until it's checked in on; after that its check-in holds them too, and both are kept
/// in step, so a note written while reading the chapter again the same day isn't lost when
/// Today moves on. A chapter that isn't on Today keeps its notes in its latest check-in.
extension AppModel {
    /// The name shown on the reader's own notes.
    var noteAuthorName: String {
        let name = profile?.displayName?.trimmingCharacters(in: .whitespacesAndNewlines)
        return (name?.isEmpty == false ? name : nil) ?? "You"
    }

    /// Whether a new note can be written on `chapterID` from Journey: it is on Today, or it
    /// has been checked in on.
    func canPostNote(in chapterID: String) -> Bool {
        today?.chapter.id == chapterID || reflections.contains { $0.chapterID == chapterID }
    }

    /// Posts a new note on `verse` of `chapterID`. Blank text posts nothing.
    func postNote(_ text: String, verse: Int, in chapterID: String) async {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        if let today, today.chapter.id == chapterID {
            guard let note = today.session.postNote(trimmed, verse: verse, at: .now) else { return }
            if today.session.progress.isCompleted, var entry = checkIn(on: today.session.progress) {
                entry.postedNotes.append(note)
                await updateReflection(entry)
            }
            return
        }
        guard var entry = latestCheckIn(in: chapterID) else { return }
        entry.postedNotes.append(PostedNote(verse: verse, text: trimmed, writtenAt: .now))
        await updateReflection(entry)
    }

    /// Changes a note's text. Blank text deletes it.
    func editNote(_ note: VerseNotes.Note, text: String) async {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let now = Date.now
        if note.isLive, let session = today?.session, session.chapter.id == note.chapterID {
            if let id = note.postedID {
                session.editPostedNote(id: id, text: trimmed, at: now)
            } else {
                session.setVerseNote(trimmed, verse: note.verse)
            }
        }
        guard let entryID = note.entryID, var entry = reflections.first(where: { $0.id == entryID }) else { return }
        let before = entry
        if let id = note.postedID {
            if let index = entry.postedNotes.firstIndex(where: { $0.id == id }) {
                if trimmed.isEmpty {
                    entry.postedNotes.remove(at: index)
                } else if entry.postedNotes[index].text != trimmed {
                    entry.postedNotes[index].text = trimmed
                    entry.postedNotes[index].editedAt = now
                }
            } else if !trimmed.isEmpty, note.isLive, let live = today?.session.progress.postedNotes.first(where: { $0.id == id }) {
                // Posted before the check-in but missing from it: put it there as it now reads.
                entry.postedNotes.append(live)
            }
        } else {
            entry.verseNotes[note.verse] = trimmed.isEmpty ? nil : trimmed
        }
        guard entry != before else { return }
        await updateReflection(entry)
    }

    func deleteNote(_ note: VerseNotes.Note) async {
        await editNote(note, text: "")
    }

    /// The check-in made on the reading `progress` is in, once it's been made.
    private func checkIn(on progress: ChapterProgress) -> ReflectionEntry? {
        reflections.first { $0.chapterID == progress.chapterID && $0.day == progress.day }
    }

    private func latestCheckIn(in chapterID: String) -> ReflectionEntry? {
        reflections.filter { $0.chapterID == chapterID }.max { $0.createdAt < $1.createdAt }
    }
}

/// "now", "5m", "3h", "2d", then "Dec 6" (with the year when it isn't this one): how long ago
/// a note was written, as a feed would say it.
enum NoteTime {
    static func short(_ date: Date, now: Date = .now) -> String {
        let seconds = max(0, now.timeIntervalSince(date))
        switch seconds {
        case ..<60: return "now"
        case ..<3600: return "\(Int(seconds / 60))m"
        case ..<86_400: return "\(Int(seconds / 3600))h"
        case ..<(7 * 86_400): return "\(Int(seconds / 86_400))d"
        default:
            let sameYear = Calendar.current.isDate(date, equalTo: now, toGranularity: .year)
            return sameYear
                ? date.formatted(.dateTime.month(.abbreviated).day())
                : date.formatted(.dateTime.month(.abbreviated).day().year())
        }
    }
}
