import Testing
@testable import ScriptoriKit

@Suite struct AnswerInsertionTests {
    @Test func anEmptyAnswerGetsTheSnippetOnItsFirstLine() {
        let result = AnswerInsertion.insert("“Be still” (v. 10)", into: "", at: nil)
        #expect(result.text == "“Be still” (v. 10) ")
        #expect(result.cursor == result.text.count)
    }

    @Test func withoutACursorItGoesOnANewLineAtTheEnd() {
        let result = AnswerInsertion.insert("A note", into: "First thought.", at: nil)
        #expect(result.text == "First thought.\nA note ")
    }

    @Test func itLandsOnItsOwnLineAtTheCursor() {
        // Cursor after "One." in "One. Two."
        let result = AnswerInsertion.insert("QUOTE", into: "One. Two.", at: 4)
        #expect(result.text == "One.\nQUOTE \nTwo.")
        // The cursor sits right after the quote, before the line that moved down.
        #expect(result.cursor == "One.\nQUOTE ".count)
    }

    @Test func itDoesNotAddABlankLineWhenTheCursorIsAlreadyOnAFreshLine() {
        let result = AnswerInsertion.insert("QUOTE", into: "One.\n", at: 5)
        #expect(result.text == "One.\nQUOTE ")
    }

    @Test func textAlreadyOnTheNextLineStaysThere() {
        let result = AnswerInsertion.insert("QUOTE", into: "One.\nTwo.", at: 4)
        #expect(result.text == "One.\nQUOTE \nTwo.")
    }

    @Test func aCursorPastTheEndIsClamped() {
        let result = AnswerInsertion.insert("A", into: "Hi", at: 99)
        #expect(result.text == "Hi\nA ")
    }
}
