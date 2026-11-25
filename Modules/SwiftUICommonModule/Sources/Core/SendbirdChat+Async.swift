//
//  SendbirdChat+Async.swift
//  SwiftUICommonModule
//
//  Swift concurrency wrappers of the completion handler APIs the samples use.
//  They are main actor isolated because the samples use SDK objects from SwiftUI views,
//  and the SDK calls its completion handlers on the main queue by default.
//

import Foundation
@preconcurrency import SendbirdChatSDK

public struct MissingResultError: LocalizedError {
    public init() { }
    public var errorDescription: String? { "The Sendbird Chat SDK returned no result." }
}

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

    /// With local caching and a stored session, connecting while offline returns the cached user together
    /// with an error, and the SDK keeps reconnecting in the background. This returns the user in that case,
    /// so the app can show its cached channels and messages.
    @discardableResult
    static func connect(userId: String, authToken: String? = nil) async throws -> User {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<User, Error>) in
            connect(userId: userId, authToken: authToken) { user, error in
                if let user {
                    continuation.resume(returning: user)
                } else {
                    continuation.resume(throwing: error ?? MissingResultError())
                }
            }
        }
    }

    static func disconnect() async {
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            disconnect { continuation.resume() }
        }
    }

    static func updateCurrentUserInfo(params: UserUpdateParams) async throws {
        try await withSendbirdCompletion { completion in
            updateCurrentUserInfo(params: params, progressHandler: nil, completionHandler: completion)
        }
    }
}

// MARK: - BaseChannel

@MainActor
public extension BaseChannel {

    @discardableResult
    func updateUserMessage(messageId: Int64, params: UserMessageUpdateParams) async throws -> UserMessage {
        try await withSendbirdResult { completion in
            updateUserMessage(messageId: messageId, params: params, completionHandler: completion)
        }
    }

    func deleteMessage(_ message: BaseMessage) async throws {
        try await withSendbirdCompletion { completion in
            deleteMessage(message, completionHandler: completion)
        }
    }

    func getMessages(byTimestamp timestamp: Int64, params: MessageListParams) async throws -> [BaseMessage] {
        try await withSendbirdResult { completion in
            getMessagesByTimestamp(timestamp, params: params, completionHandler: completion)
        }
    }
}

// MARK: - GroupChannel

@MainActor
public extension GroupChannel {

    static func createChannel(params: GroupChannelCreateParams) async throws -> GroupChannel {
        try await withSendbirdResult { completion in
            createChannel(params: params, completionHandler: completion)
        }
    }

    static func getChannel(url: String) async throws -> GroupChannel {
        try await withSendbirdResult { completion in
            getChannel(url: url, completionHandler: completion)
        }
    }

    @discardableResult
    func update(params: GroupChannelUpdateParams) async throws -> GroupChannel {
        try await withSendbirdResult { completion in
            update(params: params, completionHandler: completion)
        }
    }

    internal func inviteUsers(_ users: [User]) async throws {
        try await withSendbirdCompletion { completion in
            inviteUsers(users, completionHandler: completion)
        }
    }

    internal func leave() async throws {
        try await withSendbirdCompletion { completion in
            leave(completionHandler: completion)
        }
    }

    /// Only operators can delete a channel.
    func delete() async throws {
        try await withSendbirdCompletion { completion in
            delete(completionHandler: completion)
        }
    }

    func markAsRead() async throws {
        try await withSendbirdCompletion { completion in
            markAsRead(completionHandler: completion)
        }
    }
}

// MARK: - OpenChannel

@MainActor
public extension OpenChannel {

    static func createChannel(params: OpenChannelCreateParams) async throws -> OpenChannel {
        try await withSendbirdResult { completion in
            createChannel(params: params, completionHandler: completion)
        }
    }

    static func getChannel(url: String) async throws -> OpenChannel {
        try await withSendbirdResult { completion in
            getChannel(url: url, completionHandler: completion)
        }
    }

    @discardableResult
    func update(params: OpenChannelUpdateParams) async throws -> OpenChannel {
        try await withSendbirdResult { completion in
            update(params: params, completionHandler: completion)
        }
    }

    /// You must enter an open channel to receive and send messages.
    func enter() async throws {
        try await withSendbirdCompletion { completion in
            enter(completionHandler: completion)
        }
    }

    func exit() async throws {
        try await withSendbirdCompletion { completion in
            exit(completionHandler: completion)
        }
    }

    /// Only operators can delete a channel.
    func delete() async throws {
        try await withSendbirdCompletion { completion in
            delete(completionHandler: completion)
        }
    }
}

// MARK: - Queries

@MainActor
public extension ApplicationUserListQuery {
    func loadNextPage() async throws -> [User] {
        try await withSendbirdResult { completion in loadNextPage(completionHandler: completion) }
    }
}

@MainActor
public extension MemberListQuery {
    func loadNextPage() async throws -> [Member] {
        try await withSendbirdResult { completion in loadNextPage(completionHandler: completion) }
    }
}

@MainActor
public extension ParticipantListQuery {
    func loadNextPage() async throws -> [User] {
        try await withSendbirdResult { completion in loadNextPage(completionHandler: completion) }
    }
}

@MainActor
public extension OpenChannelListQuery {
    func loadNextPage() async throws -> [OpenChannel] {
        try await withSendbirdResult { completion in loadNextPage(completionHandler: completion) }
    }
}

@MainActor
public extension GroupChannelCollection {
    internal func loadMore() async throws -> [GroupChannel] {
        try await withSendbirdResult { completion in loadMore(completionHandler: completion) }
    }
}

@MainActor
public extension MessageCollection {
    func loadPrevious() async throws -> [BaseMessage] {
        try await withSendbirdResult { completion in loadPrevious(completionHandler: completion) }
    }
}

@MainActor
public extension BaseMessage {
    /// The parent message, which the SDK passes again with its latest thread info, and the replies.
    func getThreadedMessages(timestamp: Int64, params: ThreadedMessageListParams) async throws -> (parent: BaseMessage, replies: [BaseMessage]) {
        try await withSendbirdResult { completion in
            getThreadedMessages(timestamp: timestamp, params: params) { parent, replies, error in
                completion(error == nil ? (parent ?? self, replies ?? []) : nil, error)
            }
        }
    }
}
