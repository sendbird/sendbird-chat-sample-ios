//
//  PagedListModel.swift
//  SwiftUICommonModule
//

import Foundation
import Observation
@preconcurrency import SendbirdChatSDK

/// Loads a list page by page from an SDK query, such as users, members or open channels.
@MainActor
@Observable
public final class PagedListModel<Item> {

    public private(set) var items: [Item] = [] {
        didSet { revision += 1 }
    }
    /// Increases on every change. The SDK updates channels, users and messages in place, and `@Observable`
    /// skips notifying when an array holds the same objects, so views read `revision` to redraw.
    public private(set) var revision = 0
    public private(set) var isLoading = false
    public var error: Error?

    public var hasNext: Bool { source?.hasNext() ?? true }

    @ObservationIgnored private let makeSource: @MainActor () -> PageSource<Item>
    @ObservationIgnored private var source: PageSource<Item>?
    @ObservationIgnored private var generation = 0

    /// - Parameter makeSource: Creates a new query. It is called on every `reload()`.
    public init(_ makeSource: @escaping @MainActor () -> PageSource<Item>) {
        self.makeSource = makeSource
    }

    /// Creates a new query and loads the first page.
    public func reload() async {
        // Pages of the previous query that arrive later are ignored, see `loadNextPage()`.
        generation += 1
        source = makeSource()
        items = []
        isLoading = false
        await loadNextPage()
    }

    /// Loads the next page, if any.
    public func loadNextPage() async {
        if source == nil { source = makeSource() }
        guard let source, source.hasNext(), isLoading == false else { return }
        let generation = generation
        isLoading = true
        defer { if generation == self.generation { isLoading = false } }
        do {
            let page = try await source.loadNext()
            guard generation == self.generation else { return }
            items += page
        } catch {
            guard generation == self.generation else { return }
            self.error = error
        }
    }

    /// Redraws the items, for example after changing an item in place.
    public func refresh() {
        revision += 1
    }

    /// Removes the items matching `predicate` without reloading, for example after a user leaves.
    public func removeAll(where predicate: (Item) -> Bool) {
        items.removeAll(where: predicate)
    }
}

/// A page-by-page source of items, usually backed by an SDK query.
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

    /// The users of the application, optionally only those whose nickname starts with `nicknamePrefix`.
    static func applicationUsers(nicknamePrefix: String = "", limit: UInt = 20) -> PageSource<User> {
        let query = SendbirdChat.createApplicationUserListQuery {
            $0.limit = limit
            if nicknamePrefix.isEmpty == false { $0.nicknameStartsWithFilter = nicknamePrefix }
        }
        return PageSource(hasNext: { query.hasNext }, loadNext: { try await query.loadNextPage() })
    }

    /// The participants of an open channel.
    static func participants(of channel: OpenChannel) -> PageSource<User> {
        let query = channel.createParticipantListQuery()
        return PageSource(hasNext: { query?.hasNext ?? false }, loadNext: { try await query?.loadNextPage() ?? [] })
    }
}

@MainActor
public extension PageSource where Item == Member {

    /// The members of a group channel.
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

/// A file picked by the user, ready to be sent as a file message.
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
