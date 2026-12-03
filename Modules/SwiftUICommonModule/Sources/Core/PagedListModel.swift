//
//  PagedListModel.swift
//  SwiftUICommonModule
//

import Foundation
import Observation
@preconcurrency import SendbirdChatSDK

@MainActor
@Observable
public final class PagedListModel<Item> {

    public private(set) var items: [Item] = []
    public private(set) var isLoading = false
    /// `true` once the first page has loaded or failed to load.
    public private(set) var hasLoaded = false
    public private(set) var hasNext = false
    /// `true` after the last `loadNextPage()` failed, until the next attempt.
    public private(set) var hasFailedNextPage = false
    public var error: (any Error)?

    @ObservationIgnored private var makeSource: @MainActor () -> PageSource<Item>
    @ObservationIgnored private var source: PageSource<Item>?
    @ObservationIgnored private var generation = 0

    /// - Parameter makeSource: Creates a new query. It is called on every `reload()`.
    public init(_ makeSource: @escaping @MainActor () -> PageSource<Item>) {
        self.makeSource = makeSource
    }

    /// Replaces the query, for example when the search text changes. Later `reload()` calls use it too.
    public func reload(_ makeSource: @escaping @MainActor () -> PageSource<Item>) async {
        self.makeSource = makeSource
        await reload()
    }

    /// Loads the first page with a new query. The current items stay until the page arrives.
    public func reload() async {
        generation += 1
        let generation = generation
        let source = makeSource()
        self.source = source
        hasFailedNextPage = false
        isLoading = true
        defer {
            if generation == self.generation {
                isLoading = false
                hasLoaded = true
                hasNext = source.hasNext()
            }
        }
        do {
            let page = try await source.loadNext()
            guard generation == self.generation else { return }
            items = page
        } catch {
            guard generation == self.generation else { return }
            items = []
            self.error = error
        }
    }

    public func loadNextPage() async {
        guard let source, source.hasNext(), isLoading == false else { return }
        let generation = generation
        hasFailedNextPage = false
        isLoading = true
        defer {
            if generation == self.generation {
                isLoading = false
                hasNext = source.hasNext()
            }
        }
        do {
            let page = try await source.loadNext()
            guard generation == self.generation else { return }
            items += page
        } catch {
            guard generation == self.generation else { return }
            hasFailedNextPage = true
            self.error = error
        }
    }
}

public struct PageSource<Item> {
    public var hasNext: @MainActor () -> Bool
    public var loadNext: @MainActor () async throws -> [Item]

    public init(hasNext: @escaping @MainActor () -> Bool, loadNext: @escaping @MainActor () async throws -> [Item]) {
        self.hasNext = hasNext
        self.loadNext = loadNext
    }
}

@MainActor
public extension PageSource where Item == User {

    static func applicationUsers(nicknamePrefix: String = "", limit: UInt = 20) -> PageSource<User> {
        let query = SendbirdChat.createApplicationUserListQuery {
            $0.limit = limit
            if nicknamePrefix.isEmpty == false { $0.nicknameStartsWithFilter = nicknamePrefix }
        }
        return PageSource(hasNext: { query.hasNext }, loadNext: { try await query.loadNextPage() })
    }

    static func participants(of channel: OpenChannel) -> PageSource<User> {
        let query = channel.createParticipantListQuery()
        return PageSource(hasNext: { query?.hasNext ?? false }, loadNext: { try await query?.loadNextPage() ?? [] })
    }
}

@MainActor
public extension PageSource where Item == Member {

    static func members(of channel: GroupChannel, limit: UInt = 20) -> PageSource<Member> {
        let query = channel.createMemberListQuery { $0.limit = limit }
        return PageSource(hasNext: { query?.hasNext ?? false }, loadNext: { try await query?.loadNextPage() ?? [] })
    }
}

@MainActor
public extension PageSource where Item == OpenChannel {

    /// The open channels of the application, optionally only those whose name contains `name`.
    static func openChannels(named name: String = "", limit: UInt = 20) -> PageSource<OpenChannel> {
        let query = OpenChannel.createOpenChannelListQuery {
            $0.limit = limit
            if name.isEmpty == false { $0.channelNameFilter = name }
        }
        return PageSource(hasNext: { query.hasNext }, loadNext: { try await query.loadNextPage() })
    }
}

public struct SampleFile: Sendable {
    public let data: Data
    public let name: String
    public let mimeType: String

    public init(data: Data, name: String, mimeType: String) {
        self.data = data
        self.name = name
        self.mimeType = mimeType
    }
}
