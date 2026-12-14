// ABOUTME: Audits the screen on display with XCTest's accessibility audit and keeps its screenshot.
// ABOUTME: A finding of a gating audit type fails the test; every other finding is attached to the result as a report.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import XCTest

@MainActor
extension XCTestCase {
    /// The audit types whose findings fail the test. A type joins this set once no screen the UI tests
    /// reach raises it, so a regression in that type fails CI from then on. Until then its findings are
    /// reported, never excused: each one is attached to the result bundle with the screen's screenshot,
    /// and there is no list of ignored elements.
    static var gatingAuditTypes: XCUIAccessibilityAuditType { [] }

    /// Audits the screen `app` shows, named `screen` in the report, for every audit type, and attaches
    /// its screenshot to the result bundle whatever the outcome, so a run is also the screen walk.
    ///
    /// Every issue the audit raises is listed, each on its own line naming the screen, the audit type,
    /// the element's label and frame, and the audit's description. An issue of a gating type fails the
    /// test; the rest go into one `accessibility findings` attachment per screen.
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
        for type in Self.auditTypes {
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
