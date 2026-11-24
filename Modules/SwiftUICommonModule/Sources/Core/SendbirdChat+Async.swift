//
//  SendbirdChat+Async.swift
//  SwiftUICommonModule
//
//  The Sendbird Chat SDK for iOS exposes completion handler APIs.
//  These extensions wrap the ones the samples use with Swift concurrency,
//  so the samples can call them with `try await`.
//  They are main actor isolated because the samples use SDK objects from SwiftUI views,
//  and the SDK calls its completion handlers on the main queue by default.
//

import Foundation
@preconcurrency import SendbirdChatSDK

/// An error thrown when the SDK calls back with neither a result nor an error.
public struct MissingResultError: LocalizedError {
    public init() { }
    public var errorDescription: String? { "The Sendbird Chat SDK returned no result." }
}

/// Bridges an SDK call that completes with `(T?, SBError?)` to `async throws -> T`.
/// Use it to wrap the APIs a sample needs, like the extensions below.
public func withSendbirdResult<T>(
    isolation: isolated (any Actor)? = #isolation,
    _ operation: (@escaping (T?, SBError?) -> Void) -> Void
) async throws -> T {
    try await withCheckedThrowingContinuation(isolation: isolation) { (continuation: CheckedContinuation<UncheckedBox<T>, Error>) in
        operation { result, error in
            if let error {
                continuation.resume(throwing: error)
            } else if let result {
                continuation.resume(returning: UncheckedBox(result))
            } else {
                continuation.resume(throwing: MissingResultError())
            }
        }
    }.value
}

/// Bridges an SDK call that completes with `SBError?` to `async throws`.
public func withSendbirdCompletion(
    isolation: isolated (any Actor)? = #isolation,
    _ operation: (@escaping (SBError?) -> Void) -> Void
) async throws {
    try await withCheckedThrowingContinuation(isolation: isolation) { (continuation: CheckedContinuation<Void, Error>) in
        operation { error in
            if let error {
                continuation.resume(throwing: error)
            } else {
                continuation.resume()
            }
        }
    }
}

/// Carries SDK objects across the continuation. The SDK calls back on the main queue
/// and the samples only touch these objects on the main actor.
struct UncheckedBox<T>: @unchecked Sendable {
    let value: T
    init(_ value: T) { self.value = value }
}

// MARK: - SendbirdChat

@MainActor
public extension SendbirdChat {

    /// Connects to Sendbird with a user ID and an optional access or session token.
    ///
    /// With local caching and a stored session, connecting while offline returns the cached user together
    /// with an error, and the SDK keeps reconnecting in the background. This returns the user in that case,
    /// so the app can show its cached channels and messages.
    @discardableResult
    static func connect(userId: String, authToken: String? = nil) async throws -> User {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<UncheckedBox<User>, Error>) in
            connect(userId: userId, authToken: authToken) { user, error in
                if let user {
                    continuation.resume(returning: UncheckedBox(user))
                } else {
                    continuation.resume(throwing: error ?? MissingResultError())
                }
            }
        }.value
    }

    /// Disconnects from Sendbird.
    static func disconnect() async {
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            disconnect { continuation.resume() }
        }
    }

    /// Updates the nickname and the profile image of the current user.
    static func updateCurrentUserInfo(params: UserUpdateParams) async throws {
        try await withSendbirdCompletion { completion in
            updateCurrentUserInfo(params: params, progressHandler: nil, completionHandler: completion)
        }
    }
}

// MARK: - BaseChannel

@MainActor
public extension BaseChannel {

    /// Updates the text of a user message.
    @discardableResult
    func updateUserMessage(messageId: Int64, params: UserMessageUpdateParams) async throws -> UserMessage {
        try await withSendbirdResult { completion in
            updateUserMessage(messageId: messageId, params: params, completionHandler: completion)
        }
    }

    /// Deletes a message.
    func deleteMessage(_ message: BaseMessage) async throws {
        try await withSendbirdCompletion { completion in
            deleteMessage(message, completionHandler: completion)
        }
    }

    /// Retrieves messages around a timestamp.
    func getMessages(byTimestamp timestamp: Int64, params: MessageListParams) async throws -> [BaseMessage] {
        try await withSendbirdResult { completion in
            getMessagesByTimestamp(timestamp, params: params, completionHandler: completion)
        }
    }
}

// MARK: - GroupChannel

@MainActor
public extension GroupChannel {

    /// Creates a group channel.
    static func createChannel(params: GroupChannelCreateParams) async throws -> GroupChannel {
        try await withSendbirdResult { completion in
            createChannel(params: params, completionHandler: completion)
        }
    }

    /// Retrieves a group channel by its URL.
    static func getChannel(url: String) async throws -> GroupChannel {
        try await withSendbirdResult { completion in
            getChannel(url: url, completionHandler: completion)
        }
    }

    /// Updates the channel, for example its name.
    @discardableResult
    func update(params: GroupChannelUpdateParams) async throws -> GroupChannel {
        try await withSendbirdResult { completion in
            update(params: params, completionHandler: completion)
        }
    }

    /// Invites users to the channel.
    func inviteUsers(_ users: [User]) async throws {
        try await withSendbirdCompletion { completion in
            inviteUsers(users, completionHandler: completion)
        }
    }

    /// Leaves the channel.
    func leave() async throws {
        try await withSendbirdCompletion { completion in
            leave(completionHandler: completion)
        }
    }

    /// Deletes the channel. Only operators can delete a channel.
    func delete() async throws {
        try await withSendbirdCompletion { completion in
            delete(completionHandler: completion)
        }
    }

    /// Marks all messages in the channel as read.
    func markAsRead() async throws {
        try await withSendbirdCompletion { completion in
            markAsRead(completionHandler: completion)
        }
    }
}

// MARK: - OpenChannel

@MainActor
public extension OpenChannel {

    /// Creates an open channel.
    static func createChannel(params: OpenChannelCreateParams) async throws -> OpenChannel {
        try await withSendbirdResult { completion in
            createChannel(params: params, completionHandler: completion)
        }
    }

    /// Retrieves an open channel by its URL.
    static func getChannel(url: String) async throws -> OpenChannel {
        try await withSendbirdResult { completion in
            getChannel(url: url, completionHandler: completion)
        }
    }

    /// Updates the channel, for example its name.
    @discardableResult
    func update(params: OpenChannelUpdateParams) async throws -> OpenChannel {
        try await withSendbirdResult { completion in
            update(params: params, completionHandler: completion)
        }
    }

    /// Enters the channel. You must enter an open channel to receive and send messages.
    func enter() async throws {
        try await withSendbirdCompletion { completion in
            enter(completionHandler: completion)
        }
    }

    /// Exits the channel.
    func exit() async throws {
        try await withSendbirdCompletion { completion in
            exit(completionHandler: completion)
        }
    }

    /// Deletes the channel. Only operators can delete a channel.
    func delete() async throws {
        try await withSendbirdCompletion { completion in
            delete(completionHandler: completion)
        }
    }
}

// MARK: - Queries

@MainActor
public extension ApplicationUserListQuery {
    /// Loads the next page of users.
    func loadNextPage() async throws -> [User] {
        try await withSendbirdResult { completion in loadNextPage(completionHandler: completion) }
    }
}

@MainActor
public extension MemberListQuery {
    /// Loads the next page of members.
    func loadNextPage() async throws -> [Member] {
        try await withSendbirdResult { completion in loadNextPage(completionHandler: completion) }
    }
}

@MainActor
public extension ParticipantListQuery {
    /// Loads the next page of participants.
    func loadNextPage() async throws -> [User] {
        try await withSendbirdResult { completion in loadNextPage(completionHandler: completion) }
    }
}

@MainActor
public extension OpenChannelListQuery {
    /// Loads the next page of open channels.
    func loadNextPage() async throws -> [OpenChannel] {
        try await withSendbirdResult { completion in loadNextPage(completionHandler: completion) }
    }
}

@MainActor
public extension GroupChannelCollection {
    /// Loads the next page of channels.
    func loadMore() async throws -> [GroupChannel] {
        try await withSendbirdResult { completion in loadMore(completionHandler: completion) }
    }
}

@MainActor
public extension MessageCollection {
    /// Loads the previous page of messages.
    func loadPrevious() async throws -> [BaseMessage] {
        try await withSendbirdResult { completion in loadPrevious(completionHandler: completion) }
    }

    /// Loads the next page of messages.
    func loadNext() async throws -> [BaseMessage] {
        try await withSendbirdResult { completion in loadNext(completionHandler: completion) }
    }
}
