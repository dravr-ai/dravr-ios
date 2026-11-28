// ABOUTME: Secret storage as a boundary, with the live implementation on the Security framework's Keychain.
// ABOUTME: Items are generic passwords, readable after first unlock and never synced or migrated off the device.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// Copyright (c) 2026 dravr.ai

public import Foundation
import Security

/// The name of one stored secret.
public struct SecureStoreKey: RawRepresentable, Hashable, Sendable {
    /// The item's account name in the store.
    public let rawValue: String

    /// Creates a key.
    public init(rawValue: String) {
        self.rawValue = rawValue
    }

    /// The access token (a JWT).
    public static let accessToken = Self(rawValue: "access_token")
    /// The rotating refresh token.
    public static let refreshToken = Self(rawValue: "refresh_token")
    /// The signed-in user, as JSON.
    public static let user = Self(rawValue: "user")
    /// The id of the App Attest key the server registered for this install.
    public static let appAttestKeyID = Self(rawValue: "app_attest_key_id")
}

/// Why a secret could not be read or written.
public enum SecureStoreError: Error, Equatable, Sendable {
    /// The Keychain refused, with its `OSStatus`.
    case keychain(status: Int32)
    /// The Keychain returned something that is not the item's data.
    case unexpectedItem
}

/// Stores small secrets. Synchronous: a Keychain call does no I/O worth suspending for.
public protocol SecureStore: Sendable {
    /// Returns the secret stored under `key`, or `nil` when there is none.
    ///
    /// - Throws: ``SecureStoreError``.
    func data(for key: SecureStoreKey) throws(SecureStoreError) -> Data?

    /// Stores `data` under `key`, replacing what was there.
    ///
    /// - Throws: ``SecureStoreError``.
    func set(_ data: Data, for key: SecureStoreKey) throws(SecureStoreError)

    /// Removes the secret stored under `key`. Removing a missing secret succeeds.
    ///
    /// - Throws: ``SecureStoreError``.
    func remove(_ key: SecureStoreKey) throws(SecureStoreError)
}

/// ``SecureStore`` on the Keychain.
///
/// Items are generic passwords under one service, with
/// `kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly`: readable by a background launch (a
/// notification extension, a widget refresh) once the device has been unlocked after boot, and
/// never included in a backup that restores to another device.
///
/// `accessGroup` is `nil` for the app's own Keychain. Sharing the session with the extensions
/// needs a Keychain access group both sides are entitled to; see the package README.
public struct KeychainStore: SecureStore {
    /// The service the app's session items are stored under.
    public static let sessionService = "ai.dravr.app.session"

    private let service: String
    private let accessGroup: String?

    /// Creates a store.
    ///
    /// - Parameters:
    ///   - service: the `kSecAttrService` all items share.
    ///   - accessGroup: the Keychain access group, or `nil` for the app's default group.
    public init(service: String = Self.sessionService, accessGroup: String? = nil) {
        self.service = service
        self.accessGroup = accessGroup
    }

    /// Returns the item stored under `key`.
    public func data(for key: SecureStoreKey) throws(SecureStoreError) -> Data? {
        var query = baseQuery(for: key)
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var item: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &item)
        switch status {
        case errSecSuccess:
            guard let data = item as? Data else {
                throw .unexpectedItem
            }
            return data
        case errSecItemNotFound:
            return nil
        default:
            throw .keychain(status: status)
        }
    }

    /// Stores `data` under `key`.
    public func set(_ data: Data, for key: SecureStoreKey) throws(SecureStoreError) {
        let query = baseQuery(for: key)
        let update = [kSecValueData as String: data]
        let updateStatus = SecItemUpdate(query as CFDictionary, update as CFDictionary)
        switch updateStatus {
        case errSecSuccess:
            return
        case errSecItemNotFound:
            var item = query
            item[kSecValueData as String] = data
            item[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
            let addStatus = SecItemAdd(item as CFDictionary, nil)
            guard addStatus == errSecSuccess else {
                throw .keychain(status: addStatus)
            }
        default:
            throw .keychain(status: updateStatus)
        }
    }

    /// Removes the item stored under `key`.
    public func remove(_ key: SecureStoreKey) throws(SecureStoreError) {
        let status = SecItemDelete(baseQuery(for: key) as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else {
            throw .keychain(status: status)
        }
    }

    private func baseQuery(for key: SecureStoreKey) -> [String: Any] {
        var query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: key.rawValue,
        ]
        if let accessGroup {
            query[kSecAttrAccessGroup as String] = accessGroup
        }
        return query
    }
}
