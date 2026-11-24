//
//  ChatSession.swift
//  SwiftUICommonModule
//

import Foundation
import Observation
@preconcurrency import SendbirdChatSDK

/// The connection state of the current user. Inject it with `.environment(session)`.
@MainActor
@Observable
public final class ChatSession {

    public enum State: Equatable {
        case disconnected
        case connecting
        case connected
    }

    public private(set) var state: State = .disconnected

    /// The connected user. `nil` until the user connects.
    public private(set) var currentUser: User? {
        didSet { profile = currentUser.map(UserProfile.init) }
    }

    /// A snapshot of the connected user's profile. The SDK updates the same `User` object in place,
    /// so views read this value type to see profile changes.
    public private(set) var profile: UserProfile?

    /// The user ID used for the last successful connection. The samples reconnect with it on launch.
    public var lastUserId: String? {
        get { UserDefaults.standard.string(forKey: Self.lastUserIdKey) }
        set { UserDefaults.standard.set(newValue, forKey: Self.lastUserIdKey) }
    }

    private static let lastUserIdKey = "sendbird_swiftui_last_user_id"

    public init() { }

    /// Connects to Sendbird and, when `nickname` is set, updates the nickname of the user.
    public func connect(userId: String, nickname: String? = nil) async throws {
        state = .connecting
        do {
            let user = try await SendbirdChat.connect(userId: userId)
            if let nickname, nickname.isEmpty == false, nickname != user.nickname {
                let params = UserUpdateParams()
                params.nickname = nickname
                try await SendbirdChat.updateCurrentUserInfo(params: params)
            }
            currentUser = SendbirdChat.getCurrentUser() ?? user
            lastUserId = userId
            state = .connected
        } catch {
            state = .disconnected
            throw error
        }
    }

    /// Reconnects with the last user ID, if any.
    public func reconnectIfPossible() async {
        guard state == .disconnected, let lastUserId else { return }
        try? await connect(userId: lastUserId)
    }

    /// Disconnects and forgets the last user ID.
    public func disconnect() async {
        await SendbirdChat.disconnect()
        lastUserId = nil
        currentUser = nil
        state = .disconnected
    }

    /// Updates the nickname and the profile image of the current user.
    public func updateProfile(nickname: String?, profileImage: Data?) async throws {
        let params = UserUpdateParams()
        params.nickname = nickname
        params.profileImageData = profileImage
        try await SendbirdChat.updateCurrentUserInfo(params: params)
        currentUser = SendbirdChat.getCurrentUser()
    }
}

/// The profile of a user at a point in time.
public struct UserProfile: Equatable, Sendable {
    public let userId: String
    public let nickname: String
    public let profileURL: String?

    public init(_ user: User) {
        userId = user.userId
        nickname = user.nickname
        profileURL = user.profileURL
    }

    /// The nickname, or the user ID when the nickname is empty.
    public var displayName: String { nickname.isEmpty ? userId : nickname }
}
