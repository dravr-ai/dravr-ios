// ABOUTME: Hands a push payload to the host, which delivers it with `xcrun simctl push`: XCTest has no way to push itself.
// ABOUTME: The runner writes the payload into the directory the gate's relay watches, and waits for the relay to say it went.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import Foundation
import XCTest

/// The UI tests' side of `scripts/ci/push-relay.sh`.
///
/// A simulator's processes share the Mac's file system, so the runner writes `<id>.apns` into the
/// directory the UI test bundle's Info.plist names (`DravrPushRelayDirectory`, from the gate's
/// `DRAVR_PUSH_RELAY_DIR`), and the relay, running on the Mac beside xcodebuild, pushes it to the
/// booted simulator and renames it `<id>.sent`, or writes `<id>.failed` with simctl's words.
struct PushRelay {
    private static let infoKey = "DravrPushRelayDirectory"

    let directory: URL

    /// Reads the relay's directory from `bundle`; fails the test when the build was not given one,
    /// as a run outside `scripts/ci/pre-push-validate.sh` is not.
    init(bundle: Bundle) throws {
        let value = bundle.object(forInfoDictionaryKey: Self.infoKey) as? String ?? ""
        guard value.hasPrefix("/") else {
            throw PushRelayError.noRelay(value)
        }
        directory = URL(filePath: value, directoryHint: .isDirectory)
    }

    /// Pushes `payload` (an APNs body: `aps` and `dravr`) to the app, and waits until simctl
    /// delivered it. A push that did not go fails the test with the reason before it is thrown:
    /// XCTest has reported an error thrown from here as `CancellationError()`, which says nothing.
    func push(_ payload: [String: Any], timeout: TimeInterval) throws {
        do {
            try deliver(payload, timeout: timeout)
        } catch {
            XCTFail("The push did not reach the simulator: \(error)")
            throw error
        }
    }

    private func deliver(_ payload: [String: Any], timeout: TimeInterval) throws {
        let id = UUID().uuidString
        let data = try JSONSerialization.data(withJSONObject: payload)
        // Written whole under a name the relay ignores, then renamed: the relay never reads half a file.
        let partial = directory.appending(path: "\(id).partial")
        try data.write(to: partial)
        try FileManager.default.moveItem(at: partial, to: directory.appending(path: "\(id).apns"))
        let sent = directory.appending(path: "\(id).sent")
        let failed = directory.appending(path: "\(id).failed")
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if FileManager.default.fileExists(atPath: sent.path()) {
                return
            }
            // No `.failed` file yet is the usual answer while the relay works, so a read that
            // fails means "not failed so far", not an error to report.
            if let reason = try? String(contentsOf: failed, encoding: .utf8) {
                throw PushRelayError.notDelivered(reason)
            }
            RunLoop.current.run(until: Date().addingTimeInterval(0.2))
        }
        throw PushRelayError.timedOut(directory.path())
    }
}

/// Why a push did not reach the simulator.
enum PushRelayError: Error, CustomStringConvertible {
    case noRelay(String)
    case notDelivered(String)
    case timedOut(String)

    var description: String {
        switch self {
        case .noRelay(let value):
            "the UI test bundle names no push relay directory (\(value)): run the UI tests through "
                + "scripts/ci/pre-push-validate.sh, which starts scripts/ci/push-relay.sh"
        case .notDelivered(let reason):
            "simctl did not deliver the push: \(reason)"
        case .timedOut(let directory):
            "no relay picked the push up from \(directory)"
        }
    }
}
