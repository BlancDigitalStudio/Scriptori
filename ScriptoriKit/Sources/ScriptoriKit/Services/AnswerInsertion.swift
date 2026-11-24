import Foundation

/// Where a quoted verse or a note lands in a reflection answer: on its own line at the cursor.
public enum AnswerInsertion {
    /// - Parameters:
    ///   - offset: the cursor, counted in characters from the start. `nil` (no cursor known)
    ///     means the end of the answer.
    /// - Returns: the new text, and the cursor just after the inserted snippet so the reader
    ///   can keep typing there.
    public static func insert(_ snippet: String, into text: String, at offset: Int?) -> (text: String, cursor: Int) {
        let characters = Array(text)
        let at = min(max(offset ?? characters.count, 0), characters.count)
        var before = String(characters[..<at])
        var after = String(characters[at...])
        // Spaces left at the cursor would only show as a ragged end on the line above, or an
        // indent on the line that moves down.
        while before.last == " " { before.removeLast() }
        while after.first == " " { after.removeFirst() }

        let lead = before.isEmpty || before.hasSuffix("\n") ? "" : "\n"
        let inserted = lead + snippet + " "
        // Whatever followed the cursor moves down to its own line instead of running on.
        let trail = after.isEmpty || after.hasPrefix("\n") ? "" : "\n"
        return (before + inserted + trail + after, before.count + inserted.count)
    }
}
