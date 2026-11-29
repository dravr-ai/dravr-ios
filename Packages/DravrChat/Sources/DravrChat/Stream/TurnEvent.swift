// ABOUTME: What a client learns while a turn runs and when it ends: the six frames of the send route's stream.
// ABOUTME: Mirrors TurnEvent::frame on the server; exactly one of `done` or `failed` ends a turn.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

public import DravrAPI

/// Where a piece of progress came from. Open-ended, so a kind added later still decodes.
public struct TurnProgressKind: RawRepresentable, Hashable, Codable, Sendable {
    /// The kind as the server spells it.
    public let rawValue: String

    /// Creates a kind from its wire spelling.
    public init(rawValue: String) {
        self.rawValue = rawValue
    }

    /// A stage of the turn's fixed sequence.
    public static let stage = Self(rawValue: "stage")
    /// A tool the model asked for.
    public static let tool = Self(rawValue: "tool")
}

/// One thing the turn is doing right now: the latest known state of a stage or a tool call.
///
/// A snapshot, not a delta: a consumer keeps the newest one per ``id``.
public struct TurnProgress: Decodable, Equatable, Identifiable, Sendable {
    /// The status a stage reports as it is entered.
    public static let stageStarted = "started"
    /// The status a stage reports as it is left.
    public static let stageFinished = "finished"
    /// The status a tool call reports while it runs.
    public static let toolInProgress = "InProgress"
    /// The status a tool call reports when it ran and succeeded.
    public static let toolCompleted = "Completed"
    /// The status a tool call reports when it ran and failed.
    public static let toolFailed = "Failed"
    /// The status of a started tool call that never ran: the step leaves the trail.
    public static let toolNotRun = "NotRun"

    /// Whether this is a stage or a tool call.
    public let kind: TurnProgressKind
    /// The stage's name, or the tool call's id.
    public let id: String
    /// What to name in a status line.
    public let title: String
    /// The latest state, in the producer's own vocabulary.
    public let status: String
    /// What a tool call does for the athlete, as the catalogue key the server chose for it
    /// (`chat.turn.step.*`). Absent on a stage, and on a frame from a server that names none.
    public let step: String?
}

/// Why a turn that began did not finish: the payload of a `failed` frame.
///
/// The same facts a refused request's error body carries. ``code`` is the contract: the app
/// words the failure from it, in the person's language. Every member is optional because a
/// frame the reader could not make sense of still ends the turn.
public struct TurnFailure: Decodable, Equatable, Sendable {
    /// The server's English description, for logs.
    public let message: String?
    /// The HTTP status the failure maps to.
    public let status: Int?
    /// The server's stable error code.
    public let code: ServerErrorCode?
    /// The structured details: a quota's counts, a refusal's `reason`.
    public let details: JSONValue?

    /// `details.reason`, the machine-readable cause a route documents.
    public var reason: String? {
        details?["reason"]?.stringValue
    }

    /// Creates a failure.
    public init(message: String? = nil, status: Int? = nil, code: ServerErrorCode? = nil, details: JSONValue? = nil) {
        self.message = message
        self.status = status
        self.code = code
        self.details = details
    }

    private enum CodingKeys: String, CodingKey {
        case message = "error"
        case status
        case code
        case details
    }
}

/// One event of a turn's stream.
///
/// A turn emits any number of ``progress(_:)``, ``delta(_:)``, ``retract`` and ``block(_:)``
/// events, then exactly one of ``done(_:)`` or ``failed(_:)``.
public enum TurnEvent: Equatable, Sendable {
    /// A stage or a tool call reported its latest state.
    case progress(TurnProgress)
    /// The next slice of reply text to append to the bubble being written.
    case delta(String)
    /// The text streamed so far is not the reply: empty the bubble. A later ``delta(_:)``
    /// starts it again, and ``done(_:)`` still carries the reply.
    case retract
    /// One renderable piece of the reply, in the order the server decided.
    case block(ReplyBlock)
    /// The turn finished.
    case done(TurnEnvelope)
    /// The turn did not finish.
    case failed(TurnFailure)

    /// Whether this event ends the stream.
    public var isTerminal: Bool {
        switch self {
        case .done, .failed: true
        case .progress, .delta, .retract, .block: false
        }
    }
}

/// Why a turn's stream ended without a terminal event.
public enum TurnStreamError: Error, Equatable, Sendable {
    /// The connection broke while the body was being read. The server finishes a turn whether
    /// or not anyone is still reading, so the reply may still be written.
    case connectionLost
    /// The task reading the stream was cancelled. The server finishes the turn regardless.
    case cancelled
    /// The body ended, or its `done` frame arrived, without a reply this build can read.
    case unreadableReply
    /// The body ended with no terminal frame at all.
    case endedWithoutReply
}
