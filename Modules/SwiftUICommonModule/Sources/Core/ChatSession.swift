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

    /// Whether the last sign-in used an access token. The sample does not store the token, so that user
    /// enters it again after the app restarts.
    private var lastSignInUsedAccessToken: Bool {
        get { UserDefaults.standard.bool(forKey: Self.lastSignInUsedAccessTokenKey) }
        set { UserDefaults.standard.set(newValue, forKey: Self.lastSignInUsedAccessTokenKey) }
    }

    private static let lastSignInUsedAccessTokenKey = "sendbird_swiftui_last_sign_in_used_access_token"

    public var canReconnect: Bool { lastUserId != nil && lastSignInUsedAccessToken == false }

    /// The error of the last reconnection on launch, which the login screen shows.
    public var reconnectError: (any Error)?

    public init() { }

    /// - Parameter accessToken: The user's access token. A new Sendbird application requires it. The sample passes it
    ///   to the SDK and does not store it. In production, get the token from your own server, which issues it with
    ///   the Platform API, and get a new one when it expires. Never put a Platform API token in the app.
    public func connect(userId: String, accessToken: String? = nil, nickname: String? = nil) async throws {
        state = .connecting
        do {
            let user = try await SendbirdChat.connect(userId: userId, authToken: accessToken)
            if let nickname, nickname.isEmpty == false, nickname != user.nickname {
                let params = UserUpdateParams()
                params.nickname = nickname
                do {
                    try await SendbirdChat.updateCurrentUserInfo(params: params)
                } catch {
                    await SendbirdChat.disconnect()
                    throw error
                }
            }
            currentUser = SendbirdChat.getCurrentUser() ?? user
            lastUserId = userId
            lastSignInUsedAccessToken = accessToken != nil
            state = .connected
        } catch {
            state = .disconnected
            throw error
        }
    }

    public func reconnectIfPossible() async {
        guard state == .disconnected, canReconnect, let lastUserId else { return }
        do {
            try await connect(userId: lastUserId)
        } catch {
            reconnectError = error
        }
    }

    public func disconnect() async {
        await SendbirdChat.disconnect()
        lastUserId = nil
        currentUser = nil
        state = .disconnected
    }

    /// Call after changing the current user's profile with the SDK directly.
    public func reloadProfile() {
        currentUser = SendbirdChat.getCurrentUser()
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
