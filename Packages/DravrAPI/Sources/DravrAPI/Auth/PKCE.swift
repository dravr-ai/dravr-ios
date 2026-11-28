// ABOUTME: RFC 7636 PKCE for the hosted sign-in: a random verifier, its S256 challenge and a state.
// ABOUTME: Randomness is a boundary so tests can pin the values; hashing is CryptoKit's SHA-256.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

import CryptoKit
import Foundation

/// A source of cryptographically secure random bytes.
public protocol RandomBytesGenerating: Sendable {
    /// Returns `count` random bytes.
    func bytes(count: Int) -> [UInt8]
}

/// ``RandomBytesGenerating`` on the system's secure generator.
public struct SystemRandomBytes: RandomBytesGenerating {
    /// Creates the generator.
    public init() {}

    /// Returns `count` bytes from `SystemRandomNumberGenerator`.
    public func bytes(count: Int) -> [UInt8] {
        var generator = SystemRandomNumberGenerator()
        return (0..<count).map { _ in UInt8.random(in: .min ... .max, using: &generator) }
    }
}

/// Unpadded base64url (RFC 4648 section 5), the encoding PKCE values and `state` use.
public enum Base64URL {
    /// Returns `bytes` in the URL-safe alphabet, without `=` padding.
    public static func encode(_ bytes: some Sequence<UInt8>) -> String {
        Data(bytes).base64EncodedString()
            .replacing("+", with: "-")
            .replacing("/", with: "_")
            .replacing("=", with: "")
    }
}

/// The PKCE values of one sign-in.
public enum PKCE {
    /// 32 random bytes make a 43-character verifier, the shortest RFC 7636 section 4.1 allows.
    static let verifierByteCount = 32
    /// 16 random bytes of `state`, enough that a forged callback cannot guess it.
    static let stateByteCount = 16
    /// The only challenge method the server accepts.
    static let challengeMethod = "S256"

    /// Returns a fresh code verifier.
    public static func makeVerifier(random: any RandomBytesGenerating) -> String {
        Base64URL.encode(random.bytes(count: verifierByteCount))
    }

    /// Returns a fresh `state`.
    public static func makeState(random: any RandomBytesGenerating) -> String {
        Base64URL.encode(random.bytes(count: stateByteCount))
    }

    /// Returns the S256 challenge of `verifier`: the base64url SHA-256 of its ASCII bytes.
    public static func challenge(for verifier: String) -> String {
        Base64URL.encode(SHA256.hash(data: Data(verifier.utf8)))
    }
}
