//
//  ChatSession.swift
//  SwiftUICommonModule
//

import Foundation
import Observation
@preconcurrency import SendbirdChatSDK

@MainActor
@Observable
public final class ChatSession {

    public enum State: Equatable {
        case disconnected
        case connecting
        case connected
    }

    public private(set) var state: State = .disconnected

    public private(set) var currentUser: User? {
        didSet { profile = currentUser.map(UserProfile.init) }
    }

    /// A snapshot of the connected user's profile. The SDK updates the same `User` object in place,
    /// so views read this value type to see profile changes.
    public private(set) var profile: UserProfile?

    public var lastUserId: String? {
        get { UserDefaults.standard.string(forKey: Self.lastUserIdKey) }
        set { UserDefaults.standard.set(newValue, forKey: Self.lastUserIdKey) }
    }

    private static let lastUserIdKey = "sendbird_swiftui_last_user_id"

    /// Runs before `disconnect()` closes the connection, for work that needs the connection, such as
    /// unregistering the push token. Set it with the `.onWillDisconnect { }` modifier.
    @ObservationIgnored public var willDisconnect: (@MainActor () async -> Void)?

    public init() { }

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

    public func reconnectIfPossible() async {
        guard state == .disconnected, let lastUserId else { return }
        try? await connect(userId: lastUserId)
    }

    public func disconnect() async {
        await willDisconnect?()
        await SendbirdChat.disconnect()
        lastUserId = nil
        currentUser = nil
        state = .disconnected
    }

    public func updateProfile(nickname: String?, profileImage: Data?) async throws {
        let params = UserUpdateParams()
        params.nickname = nickname
        params.profileImageData = profileImage
        try await SendbirdChat.updateCurrentUserInfo(params: params)
        currentUser = SendbirdChat.getCurrentUser()
    }
}

public struct UserProfile: Equatable, Sendable {
    public let userId: String
    public let nickname: String
    public let profileURL: String?

    public init(_ user: User) {
        userId = user.userId
        nickname = user.nickname
        profileURL = user.profileURL
    }

    public var displayName: String { nickname.isEmpty ? userId : nickname }
}
