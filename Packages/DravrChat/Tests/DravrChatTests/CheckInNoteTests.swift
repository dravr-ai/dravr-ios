// ABOUTME: Tests that the note's limit is counted as the server counts it: in Unicode scalars, not grapheme clusters.
// ABOUTME: A note of 500 letters written as e plus a combining accent is 500 graphemes and 1000 scalars, which the server refuses.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import DravrChat
import Testing

@Suite("The check-in note's limit")
struct CheckInNoteTests {
    /// "é" as `e` and U+0301: one grapheme, two scalars.
    private static let decomposed = "e\u{301}"

    private func detail(note: String) throws(CheckInAnswerError) -> CheckInDetail {
        try CheckInDetail(legs: .normal, energy: .normal, pain: .none, note: note)
    }

    @Test("a note of 500 scalars is taken, one more is refused")
    func limit() throws {
        #expect(try detail(note: String(repeating: "a", count: CheckInDetail.noteLimit)).note != nil)
        #expect(throws: CheckInAnswerError.noteTooLong) {
            try detail(note: String(repeating: "a", count: CheckInDetail.noteLimit + 1))
        }
    }

    @Test("500 graphemes of two scalars each are over the limit the server counts")
    func decomposedLetters() {
        let note = String(repeating: Self.decomposed, count: CheckInDetail.noteLimit)
        #expect(note.count == CheckInDetail.noteLimit)
        #expect(throws: CheckInAnswerError.noteTooLong) { try detail(note: note) }
    }

    @MainActor
    @Test("the form holds a note to the scalars the server takes")
    func formTruncates() throws {
        let form = CheckInForm()
        form.note = String(repeating: Self.decomposed, count: CheckInDetail.noteLimit)
        #expect(form.note.unicodeScalars.count == CheckInDetail.noteLimit)
        form.pain = CheckInPainLevel.none
        #expect(form.answer?.detail?.note?.unicodeScalars.count == CheckInDetail.noteLimit)
    }
}
