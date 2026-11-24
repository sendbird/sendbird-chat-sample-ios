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

    public private(set) var items: [Item] = [] {
        didSet { revision += 1 }
    }
    /// Increases on every change. The SDK updates channels, users and messages in place, and `@Observable`
    /// skips notifying when an array holds the same objects, so views read `revision` to redraw.
    public private(set) var revision = 0
    public private(set) var isLoading = false
    public var error: Error?

    public var hasNext: Bool { source?.hasNext() ?? true }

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

    public func reload() async {
        generation += 1
        source = makeSource()
        items = []
        isLoading = false
        await loadNextPage()
    }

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

    /// Call after changing an item in place.
    public func refresh() {
        revision += 1
    }

    public func removeAll(where predicate: (Item) -> Bool) {
        items.removeAll(where: predicate)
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
