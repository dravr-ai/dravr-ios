// ABOUTME: Where the answer that has not reached the server waits across a relaunch: one JSON file in Application Support.
// ABOUTME: The boundary protocol and its file conformance; the outbox receives storage in its initializer.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

public import DravrPlan
public import Foundation

/// An answer on its way to the server, kept until the server holds it.
public struct PendingCheckIn: Codable, Equatable, Sendable {
    /// Whose answer it is: another account's answer is never sent for this one.
    public let userID: String
    /// The answer.
    public let answer: CheckInAnswer
    /// The stored answer to change instead of giving a new one; `nil` for the day's first.
    public let editing: String?
    /// When the athlete gave it.
    public let queuedAt: Date
    /// The day it answers, as the push whose action gave it named it; `nil` for today's. Optional
    /// in the file too, so an answer kept before the field existed still reads.
    public let forDate: CivilDate?

    /// Creates a pending answer.
    public init(userID: String, answer: CheckInAnswer, editing: String?, queuedAt: Date, forDate: CivilDate? = nil) {
        self.userID = userID
        self.answer = answer
        self.editing = editing
        self.queuedAt = queuedAt
        self.forDate = forDate
    }
}

/// Why the pending answer could not be kept or read.
public enum CheckInStorageError: Error, Equatable, Sendable {
    /// The stored file exists and cannot be read as a pending answer.
    case unreadable
    /// The pending answer cannot be written.
    case unwritable
}

/// The place a pending answer is kept.
public protocol CheckInOutboxStorage: Sendable {
    /// The pending answer, `nil` when there is none.
    func load() async throws(CheckInStorageError) -> PendingCheckIn?

    /// Keeps `pending`, or forgets the pending answer when it is `nil`.
    func save(_ pending: PendingCheckIn?) async throws(CheckInStorageError)
}

/// One JSON file. The file is readable after the first unlock, because a lock-screen action
/// answers while the phone is locked.
public struct FileCheckInOutboxStorage: CheckInOutboxStorage {
    private let url: URL

    /// Creates the storage over `url`, whose folder is made when the first answer is kept.
    public init(url: URL) {
        self.url = url
    }

    /// The pending answer, `nil` when there is none.
    public func load() async throws(CheckInStorageError) -> PendingCheckIn? {
        guard FileManager.default.fileExists(atPath: url.path) else {
            return nil
        }
        do {
            return try JSONDecoder().decode(PendingCheckIn.self, from: Data(contentsOf: url))
        } catch {
            throw .unreadable
        }
    }

    /// Keeps `pending`, or removes the file when it is `nil`.
    public func save(_ pending: PendingCheckIn?) async throws(CheckInStorageError) {
        do {
            guard let pending else {
                if FileManager.default.fileExists(atPath: url.path) {
                    try FileManager.default.removeItem(at: url)
                }
                return
            }
            try FileManager.default.createDirectory(
                at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try JSONEncoder().encode(pending).write(
                to: url, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        } catch {
            throw .unwritable
        }
    }
}
