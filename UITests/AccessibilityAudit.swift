// ABOUTME: Audits the screen on display with XCTest's accessibility audit for its gating types, and keeps its screenshot.
// ABOUTME: A gating finding fails the test; with DRAVR_ACCESSIBILITY_REPORT=YES every other type runs and is reported.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import XCTest

@MainActor
extension XCTestCase {
    /// The audit types whose findings fail the test. A type joins this set once no screen the UI tests
    /// reach raises it, so a regression in that type fails CI from then on: `trait` raised nothing on
    /// any screen, light or dark. Until a type joins, its findings are reported, never excused, and
    /// there is no list of ignored elements.
    static var gatingAuditTypes: XCUIAccessibilityAuditType { .trait }

    /// The Info.plist key of the UI test bundle that asks for every audit type to run
    /// (`DRAVR_ACCESSIBILITY_REPORT`, `YES` or `NO`).
    private static let reportKey = "DravrAccessibilityReport"

    /// Audits the screen `app` shows, named `screen` in the report, and attaches its screenshot to the
    /// result bundle whatever the outcome, so a run is also the screen walk.
    ///
    /// Only the gating types run, since only they can fail a test: an audit takes seconds per type
    /// and per screen, and the reporting types' findings went unread on every push. A bundle built
    /// with `DRAVR_ACCESSIBILITY_REPORT=YES` audits every type, for the accessibility work that reads
    /// them. Every issue raised is listed, each on its own line naming the screen, the audit type,
    /// the element's label and frame, and the audit's description. An issue of a gating type fails
    /// the test; the rest go into one `accessibility findings` attachment per screen.
    func auditScreen(
        _ screen: String, in app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line
    ) {
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = "screen: \(screen)"
        shot.lifetime = .keepAlways
        add(shot)

        var failing: [String] = []
        var reported: [String] = []
        // One audit per type: a single audit of every type at once runs out of its time budget on a
        // long screen (a reply with a chart, a table and a plan), where each type alone takes seconds.
        // A type that still runs out of time is audited once more before the test fails: a timeout
        // says the runner was slow, not that the screen has a finding.
        for type in auditedTypes() {
            var attempt = 1
            while true {
                do {
                    try app.performAccessibilityAudit(for: type) { issue in
                        let label =
                            issue.element.map { "\"\($0.label)\" (\($0.elementType.rawValue)) at \($0.frame)" }
                            ?? "no element"
                        let finding =
                            "\(Self.name(of: issue.auditType)) on \(label): \(issue.compactDescription). "
                            + issue.detailedDescription
                        if Self.gatingAuditTypes.isDisjoint(with: issue.auditType) {
                            reported.append(finding)
                        } else {
                            failing.append(finding)
                        }
                        return true
                    }
                } catch let error as NSError where error.code == Self.auditTimedOut && attempt < 2 {
                    attempt += 1
                    continue
                } catch {
                    // An audit that did not run is a finding of its type: it fails only a gating type.
                    let finding = "the \(Self.name(of: type)) audit did not run: \(error)"
                    if Self.gatingAuditTypes.isDisjoint(with: type) {
                        reported.append(finding)
                    } else {
                        XCTFail("\(screen): \(finding)", file: file, line: line)
                    }
                }
                break
            }
        }
        if !reported.isEmpty {
            let report = XCTAttachment(string: reported.map { "\(screen): \($0)" }.joined(separator: "\n"))
            report.name = "accessibility findings: \(screen)"
            report.lifetime = .keepAlways
            add(report)
        }
        for finding in failing {
            XCTFail("\(screen): \(finding)", file: file, line: line)
        }
    }

    /// The types this run audits: the gating ones, or every type in a bundle built with
    /// `DRAVR_ACCESSIBILITY_REPORT=YES`.
    private func auditedTypes() -> [XCUIAccessibilityAuditType] {
        let reportsEveryType =
            Bundle(for: type(of: self)).object(forInfoDictionaryKey: Self.reportKey) as? String == "YES"
        guard !reportsEveryType else {
            return Self.auditTypes
        }
        return Self.auditTypes.filter { !Self.gatingAuditTypes.isDisjoint(with: $0) }
    }

    /// Every audit type the SDK names, each with the name a finding is reported under.
    private static let namedAuditTypes: [(XCUIAccessibilityAuditType, String)] = [
        (.textClipped, "clipped text"), (.hitRegion, "hit region"), (.contrast, "contrast"),
        (.dynamicType, "dynamic type"), (.elementDetection, "element detection"),
        (.sufficientElementDescription, "element description"), (.trait, "trait"),
    ]

    /// The types audited one at a time: every type the SDK names. `.all` is every bit set, not a list
    /// of types, so it adds nothing to audit beyond these.
    private static var auditTypes: [XCUIAccessibilityAuditType] { namedAuditTypes.map(\.0) }

    /// The code of an audit that ran out of time (`com.apple.xcode.xctest.accessibilityAudit`, -56).
    private static let auditTimedOut = -56

    /// The audit type's name, for a finding read in a test report.
    private static func name(of type: XCUIAccessibilityAuditType) -> String {
        let matched = namedAuditTypes.filter { type.contains($0.0) }.map(\.1)
        return matched.isEmpty ? "audit type \(type.rawValue)" : matched.joined(separator: ", ")
    }
}
