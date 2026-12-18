// ABOUTME: Tests Dravr's support contact: the address, the help centre, and the new email the app opens.
// ABOUTME: The email carries only the subject the app chose, encoded so every mail app reads it whole.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import DravrFoundation
import Foundation
import Testing

@Suite("SupportContact")
struct SupportContactTests {
    @Test("support answers at support@dravr.ai, and the help centre is the web's docs hub over HTTPS")
    func addresses() throws {
        #expect(SupportContact.address == "support@dravr.ai")
        let help = try #require(SupportContact.helpCenter)
        #expect(help.absoluteString == "https://dravr.ai/docs")
        #expect(SupportContact.helpCenterAddress == "dravr.ai/docs")
    }

    @Test(
        "a new email goes to support with the subject alone, every reserved character encoded",
        arguments: [
            ("My Dravr account is suspended", "My%20Dravr%20account%20is%20suspended"),
            ("Besoin d'aide ? Écris", "Besoin%20d'aide%20?%20%C3%89cris"),
            ("a & b = c + d # e", "a%20%26%20b%20%3D%20c%20%2B%20d%20%23%20e"),
        ])
    func mail(subject: String, encoded: String) throws {
        let url = try #require(SupportContact.mail(subject: subject))
        #expect(url.absoluteString == "mailto:support@dravr.ai?subject=\(encoded)")
        let components = try #require(URLComponents(url: url, resolvingAgainstBaseURL: false))
        #expect(components.scheme == "mailto")
        #expect(components.path == SupportContact.address)
        #expect(components.queryItems == [URLQueryItem(name: "subject", value: subject)])
    }
}
