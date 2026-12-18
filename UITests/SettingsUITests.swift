// ABOUTME: End-to-end tests of Settings: the rows the server backs, data sources and their connect sheets, the coach relationship.
// ABOUTME: Also account deletion end to end: a refused password, then the deletion and the signed-out receipt.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import XCTest

final class SettingsUITests: XCTestCase {
    /// The most a field's name may sit above the field and still name its row: a 44 pt target's height.
    private static let nameGap: CGFloat = 44

    /// Settings shows the account, the coach the server names from `/api/groups/mine`, and
    /// nothing the server does not back. The coach's screen reads who sees what,
    /// the coach's permissions as switches (those the web's Sharing writes can be flipped), and the
    /// read log.
    /// Data sources lists the connected source apart from the others; a source whose card says a
    /// consent is required opens its terms first and holds Continue until they are accepted, and
    /// Intervals.icu opens its sheet.
    @MainActor
    func testSettingsReadsTheAccountItsCoachAndItsDataSources() throws {
        let athlete = try serveAthlete()
        let app = openSettings(athlete)

        XCTAssertTrue(app.element(containing: ScriptedAthlete.displayName).exists, "The profile row is missing.")
        XCTAssertTrue(
            app.element(containing: "Signed in as \(ScriptedAthlete.email)").exists, "The signed-in email is missing.")
        for invented in ["Apple Health", "Export Data", "Push Notifications", "Email Updates"] {
            XCTAssertFalse(
                app.element(containing: invented).exists, "Settings shows \"\(invented)\", which nothing backs.")
        }

        let coach = app.buttons.matching(
            NSPredicate(format: "label BEGINSWITH %@", "\(ScriptedAthlete.coachName) · your coach")
        ).firstMatch
        XCTAssertTrue(
            coach.waitForExistence(timeout: UITestTimeout.step),
            "The coach named by the member's groups is not listed: \(app.debugDescription)")
        waitFor(
            coach, NSPredicate(format: "label CONTAINS %@", ScriptedAthlete.coachedGroupName), in: app,
            "The coach's group is not named.")
        auditScreen("Settings", in: app)

        coach.tap()
        readCoachRelationship(app, athlete)
        readDataSources(app, athlete)
    }

    /// Settings names the language the app is shown in, on a row that opens Dravr's page in the
    /// Settings app, with what follows the language said under it; Help links the help centre on
    /// dravr.ai and writes to support, whose address the row shows and the fallback gives when no
    /// mail app takes the email.
    @MainActor
    func testSettingsOffersTheLanguageTheHelpCenterAndSupport() throws {
        let app = openSettings(try serveAthlete())

        let language = app.links.matching(NSPredicate(format: "label == 'Language'")).firstMatch
        app.scroll(app.topList, to: language)
        XCTAssertTrue(language.exists, "Language is not a row: \(app.debugDescription)")
        waitFor(language, NSPredicate(format: "value == 'English'"), in: app, "The row does not name the language.")
        let footer = app.element(containing: "To use another language in Dravr only")
        app.scroll(app.topList, to: footer)
        XCTAssertTrue(footer.exists, "Nothing says where another language is chosen.")

        let help = app.links.matching(NSPredicate(format: "label == 'Help center'")).firstMatch
        app.scroll(app.topList, to: help)
        XCTAssertTrue(help.exists, "Settings has no help centre: \(app.debugDescription)")
        waitFor(help, NSPredicate(format: "value == 'dravr.ai/docs'"), in: app, "The help centre is not dravr.ai/docs.")
        let support = app.buttons.matching(NSPredicate(format: "label == 'Email support'")).firstMatch
        app.scroll(app.topList, to: support)
        waitFor(
            support, NSPredicate(format: "value == %@", Self.supportAddress), in: app,
            "The support row does not show its address.")
        auditScreen("Settings, Language and Help", in: app)
        assertSupportMailFallsBackToTheAddress(from: support, in: app)

        app.scroll(app.topList, to: language, whenAbsent: .towardsStart)
        language.tap()
        let preferences = XCUIApplication(bundleIdentifier: "com.apple.Preferences")
        XCTAssertTrue(
            preferences.wait(for: .runningForeground, timeout: UITestTimeout.launch),
            "The language row did not open the Settings app.")
        // Where the row leads is the system's to draw: kept as a screenshot, not audited.
        _ = preferences.navigationBars.firstMatch.waitForExistence(timeout: UITestTimeout.step)
        let page = XCTAttachment(screenshot: preferences.screenshot())
        page.name = "screen: The Settings app, opened from the language row"
        page.lifetime = .keepAlways
        add(page)
        app.activate()
        XCTAssertTrue(
            app.navigationBars["Settings"].waitForExistence(timeout: UITestTimeout.step),
            "Settings is not where the language row left it.")
    }

    /// Settings links the privacy policy and the terms under Legal documents, each row carrying
    /// its page on dravr.ai, and a row opens its page outside the app, in Safari.
    @MainActor
    func testSettingsLinksThePrivacyPolicyAndTheTerms() throws {
        let athlete = try serveAthlete()
        let app = openSettings(athlete)

        let heading = app.element("Legal documents")
        app.scroll(app.topList, to: heading)
        XCTAssertTrue(heading.exists, "Settings has no legal documents section: \(app.debugDescription)")
        auditScreen("Settings, Legal documents", in: app)
        let pages = ["Privacy policy": "dravr.ai/privacy", "Terms": "dravr.ai/terms"]
        for (title, address) in pages.sorted(by: { $0.key < $1.key }) {
            let row = app.links.matching(NSPredicate(format: "label == %@", title)).firstMatch
            app.scroll(app.topList, to: row)
            XCTAssertTrue(row.exists, "Settings does not link \"\(title)\": \(app.debugDescription)")
            waitFor(row, NSPredicate(format: "value == %@", address), in: app, "\"\(title)\" does not open \(address).")
        }

        let privacy = app.links.matching(NSPredicate(format: "label == 'Privacy policy'")).firstMatch
        privacy.tap()
        let safari = XCUIApplication(bundleIdentifier: "com.apple.mobilesafari")
        XCTAssertTrue(
            safari.wait(for: .runningForeground, timeout: UITestTimeout.launch),
            "The privacy policy did not open in Safari.")
        app.activate()
        XCTAssertTrue(
            app.navigationBars["Settings"].waitForExistence(timeout: UITestTimeout.step),
            "Settings is not where the privacy policy left it.")
    }

    /// Deleting the account asks for the email and the password; a password the server refuses
    /// is said under the form, and the deletion that goes through ends on the signed-out screen
    /// with the receipt the server issued.
    @MainActor
    func testAccountDeletionEndsSignedOutWithTheReceipt() throws {
        let athlete = try serveAthlete()
        let app = openSettings(athlete)

        let email = openDeletionForm(app)
        typeTheAccountEmail(into: email, in: app)
        // The form's one secure field: its name is drawn over it, its placeholder says it is required.
        let password = app.secureTextFields.firstMatch
        app.scroll(app.topList, to: password)
        XCTAssertEqual(
            password.placeholderValue, "Required",
            "The field does not say the password is required, or says its name twice.")
        password.tap()
        password.typeText("not-the-password")
        confirmDeletion(app)
        // Scrolled to with the field it is about, at every text size: not just in the tree.
        XCTAssertTrue(
            app.element(containing: "That password is incorrect.").waitUntilHittable(),
            "A refused password is not said in view: \(app.debugDescription)")
        auditScreen("Delete account form, refused password", in: app)
        assertPasswordIsNamed(password, in: app)

        password.tap()
        password.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 16) + ScriptedAthlete.password)
        confirmDeletion(app)
        XCTAssertTrue(
            app.element("Your account is deleted").waitForExistence(timeout: UITestTimeout.step),
            "The deletion did not end on the signed-out screen: \(app.debugDescription)")
        auditScreen("Account deleted screen", in: app)
        XCTAssertTrue(
            app.element(containing: "Deletion receipt fb572f1a-4e3b-4f2e-aa07-e5be1769da69").exists,
            "The server's receipt is not shown.")
        XCTAssertTrue(app.buttons["Sign in"].exists, "The deleted account's screen offers no way to sign in.")
        let attempts = athlete.bodies(of: "POST", "/api/user/account-deletion")
        XCTAssertEqual(attempts.count, 2, "The deletion was not asked for exactly twice.")
        XCTAssertTrue(
            attempts.allSatisfy { $0.contains(ScriptedAthlete.email) },
            "A deletion request did not carry the typed email.")
    }

    // MARK: - Steps

    /// Opens the deletion form and reads it down to its end, scrolling each line in, since at the
    /// largest text size the explanation alone runs pages and the list builds only what it shows.
    /// Returns the email field, scrolled into view.
    @MainActor
    private func openDeletionForm(_ app: XCUIApplication) -> XCUIElement {
        let delete = app.buttons.matching(NSPredicate(format: "label == 'Delete account'")).firstMatch
        app.scroll(app.topList, to: delete)
        delete.tap()
        XCTAssertTrue(
            app.navigationBars["Delete account"].waitForExistence(timeout: UITestTimeout.step),
            "The deletion form never opened.")
        let email = app.textFields.matching(NSPredicate(format: "label == 'Type your email to confirm'")).firstMatch
        app.scroll(app.topList, to: email)
        XCTAssertTrue(email.waitUntilHittable(), "The email to confirm cannot be reached.")
        let hint = app.element("Type \(ScriptedAthlete.email)")
        app.scroll(app.topList, to: hint)
        XCTAssertTrue(hint.isHittable, "The address to type is not said under the field.")
        auditScreen("Delete account form", in: app)
        let providers = app.element("These providers will be disconnected: Strava")
        app.scroll(app.topList, to: providers)
        XCTAssertTrue(providers.isHittable, "The providers to disconnect are not named.")
        // The password row comes just before the button: once it is in, the list has built the button.
        app.scroll(app.topList, to: app.secureTextFields.firstMatch)
        let submit = app.buttons.matching(NSPredicate(format: "label == 'Delete account'")).allElementsBoundByIndex.last
        if let submit {
            app.scroll(app.topList, to: submit)
            waitFor(
                submit, NSPredicate(format: "enabled == false"), in: app,
                "Deletion is offered before the email is typed.")
        } else {
            XCTFail("The deletion form offers no Delete account button: \(app.debugDescription)")
        }
        app.scroll(app.topList, to: email, whenAbsent: .towardsStart)
        return email
    }

    /// Types the account's address as the confirmation; the line saying which address to type goes.
    @MainActor
    private func typeTheAccountEmail(into email: XCUIElement, in app: XCUIApplication) {
        email.tap()
        email.typeText(ScriptedAthlete.email)
        XCTAssertTrue(
            app.element("Type \(ScriptedAthlete.email)").waitForNonExistence(timeout: UITestTimeout.step),
            "The address to type is still said once it is typed.")
    }

    /// The filled password field still reads as the password: its name is drawn over it, on its row,
    /// since the prompt that named it went with the first character typed and the system keeps the
    /// dots out of a screenshot. The field keeps what was typed, so the refusal points at it.
    @MainActor
    private func assertPasswordIsNamed(_ password: XCUIElement, in app: XCUIApplication) {
        // The audit scrolls the form; at the largest text size the field can leave the screen.
        app.scroll(app.topList, to: password, whenAbsent: .towardsStart)
        XCTAssertTrue(password.waitUntilHittable(), "The refused password's field cannot be tapped.")
        XCTAssertFalse((password.value as? String ?? "").isEmpty, "The refused password was cleared from its field.")
        let name = app.staticTexts.matching(NSPredicate(format: "label == 'Password'")).firstMatch
        XCTAssertTrue(name.waitUntilHittable(), "The password field carries no visible name: \(app.debugDescription)")
        XCTAssertLessThanOrEqual(name.frame.maxY, password.frame.minY + 1, "The password's name is not over its field.")
        XCTAssertLessThan(
            password.frame.minY - name.frame.maxY, Self.nameGap,
            "The password's name \(name.frame) is not on its field's row \(password.frame).")
    }

    /// The coach's screen: the summary of what the coach gets, the coach's permissions, and the
    /// read log. The switches the web's Group info → Sharing writes can be flipped; wellness and
    /// health records are shown as they stand, not as switches. The notices the member has not
    /// answered sit under the summary, so each row is scrolled to.
    @MainActor
    private func readCoachRelationship(_ app: XCUIApplication, _ athlete: ScriptedAthlete) {
        XCTAssertTrue(
            app.element("Your coach's AI tools").waitForExistence(timeout: UITestTimeout.step),
            "The coach's screen did not load: \(app.debugDescription)")
        auditScreen("Settings, Coach relationship", in: app)
        let sees = app.element(containing: "\(ScriptedAthlete.coachName) sees: your training, your plan")
        app.scroll(app.topList, to: sees, whenAbsent: .towardsStart)
        XCTAssertTrue(sees.exists, "The coach's screen does not say what the coach sees: \(app.debugDescription)")
        let heading = app.element("What your human coach can do")
        app.scroll(app.topList, to: heading)
        let permissions = app.switches
        XCTAssertTrue(heading.exists, "The coach's permissions have no heading.")
        XCTAssertGreaterThan(permissions.count, 0, "The coach's permissions are not listed.")
        let written = [
            "Share my training with my coach", "Group overview in AI tools", "Missed planned sessions",
            "Unusual breaks",
        ]
        // A switch carries its row's label; the system's own switch inside it has none.
        for permission in permissions.allElementsBoundByIndex where !permission.label.isEmpty {
            XCTAssertTrue(
                written.contains { permission.label.hasPrefix($0) },
                "\(permission.label) is a switch, though the web grants it in its own block.")
            waitFor(
                permission, NSPredicate(format: "isEnabled == true"), in: app,
                "\(permission.label) is held still, though the web's Sharing writes it")
        }
        let values = { permissions.allElementsBoundByIndex.compactMap { $0.value as? String } }
        waitFor(
            permissions.firstMatch, NSPredicate { _, _ in values().contains("1") && values().contains("0") }, in: app,
            "The permissions do not show the server's mix of granted and not granted: \(values())")
        for held in ["Wellness data", "Health records"] {
            let row = app.element(held)
            app.scroll(app.topList, to: row)
            XCTAssertEqual(row.value as? String, "Off", "\(held) does not show the server's answer as it stands.")
        }
        let readLog = app.element("What your coach read")
        app.scroll(app.topList, to: readLog)
        XCTAssertTrue(readLog.exists, "The read log is missing.")
        XCTAssertTrue(
            athlete.count("GET /api/groups/\(ScriptedAthlete.coachedGroupID)/members/me/coach-reads") >= 1,
            "The read log was never read from the server.")
        app.navigationBars.buttons.element(boundBy: 0).tap()

    }

    /// Data sources: the connected one apart, WHOOP's terms before its connect, Intervals.icu's sheet.
    @MainActor
    private func readDataSources(_ app: XCUIApplication, _ athlete: ScriptedAthlete) {
        let sources = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Data sources'")).firstMatch
        app.scroll(app.topList, to: sources)
        sources.tap()
        XCTAssertTrue(
            app.element(containing: "Strava").waitForExistence(timeout: UITestTimeout.step),
            "The connected source is not listed: \(app.debugDescription)")
        auditScreen("Settings, Data sources", in: app)

        openConnect("WHOOP", in: app)
        XCTAssertTrue(
            app.navigationBars["Before you connect WHOOP"].waitForExistence(timeout: UITestTimeout.step),
            "WHOOP, whose card says a consent is required, opened without its notice: \(app.debugDescription)")
        auditScreen("WHOOP consent notice", in: app)
        let proceed = app.buttons["Continue"].firstMatch
        waitFor(
            proceed, NSPredicate(format: "enabled == false"), in: app,
            "Continue is offered before the notice is accepted.")
        let consent = app.switches.matching(NSPredicate(format: "label BEGINSWITH 'As the owner of this data'"))
            .firstMatch
        XCTAssertTrue(consent.exists, "The notice asks for no consent: \(app.debugDescription)")
        // The switch is drawn at the row's trailing edge; a tap on the row's middle lands on its words.
        if consent.switches.firstMatch.exists {
            consent.switches.firstMatch.tap()
        } else {
            consent.tap()
        }
        waitFor(
            proceed, NSPredicate(format: "isEnabled == true"), in: app, "Accepting the notice did not offer Continue.")
        auditScreen("WHOOP consent notice, accepted", in: app)
        app.closeSheet(timeout: UITestTimeout.step)

        openConnect("Intervals.icu", in: app)
        XCTAssertTrue(
            app.navigationBars["Connect Intervals.icu"].waitForExistence(timeout: UITestTimeout.step),
            "Intervals.icu did not open its sheet: \(app.debugDescription)")
        auditScreen("Connect Intervals.icu sheet", in: app)
        app.closeSheet(timeout: UITestTimeout.step)
        XCTAssertEqual(athlete.count("GET /api/providers") >= 1, true, "The sources were never read from the server.")
        app.navigationBars.buttons.element(boundBy: 0).tap()
    }

    /// Launches, signs in and opens Settings from the avatar.
    @MainActor
    private func openSettings(_ athlete: ScriptedAthlete) -> XCUIApplication {
        let app = launchApp(.athlete)
        app.openSettingsFromHome()
        return app
    }

    /// Opens the connect sheet of the unconnected source `provider`.
    @MainActor
    private func openConnect(_ provider: String, in app: XCUIApplication) {
        let row = app.buttons["Connect \(provider)"]
        app.scroll(app.topList, to: row)
        XCTAssertTrue(row.exists, "\(provider) is not offered: \(app.debugDescription)")
        row.tap()
    }

    /// Taps Delete, then confirms in the alert.
    @MainActor
    private func confirmDeletion(_ app: XCUIApplication) {
        let submit = app.buttons.matching(NSPredicate(format: "label == 'Delete account'")).allElementsBoundByIndex.last
        if let submit {
            app.scroll(app.topList, to: submit)
            waitFor(
                submit, NSPredicate(format: "enabled == true"), in: app,
                "Deletion is not offered with the email and a password typed.")
            submit.tap()
        }
        let confirm = app.alerts.buttons["Delete my account"]
        XCTAssertTrue(confirm.waitForExistence(timeout: UITestTimeout.step), "Deletion was not confirmed first.")
        confirm.tap()
    }
}
