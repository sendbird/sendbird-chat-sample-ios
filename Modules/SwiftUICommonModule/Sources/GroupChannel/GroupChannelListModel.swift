//
//  GroupChannelListModel.swift
//  SwiftUICommonModule
//

import Foundation
import Observation
@preconcurrency import SendbirdChatSDK

/// Keeps the current user's group channels up to date with a `GroupChannelCollection`.
///
/// The collection loads channels from the local cache and the server,
/// and calls its delegate whenever a channel is added, updated or removed.
@MainActor
@Observable
public final class GroupChannelListModel {

    public private(set) var channels: [GroupChannel] = []
    /// Increases on every change. The SDK updates channels and messages in place, and `@Observable`
    /// skips notifying when an array holds the same objects, so views read `revision` to redraw.
    public private(set) var revision = 0
    public private(set) var hasNext = false
    public private(set) var isLoading = false
    public var error: Error?

    @ObservationIgnored private var collection: GroupChannelCollection?
    @ObservationIgnored private let events = GroupChannelCollectionEvents()
    @ObservationIgnored private let makeQuery: () -> GroupChannelListQuery

    /// - Parameter makeQuery: Builds the query of the collection. Override it to filter or order channels.
    public init(makeQuery: @escaping () -> GroupChannelListQuery = GroupChannelListModel.defaultQuery) {
        self.makeQuery = makeQuery
        events.onChange = { [weak self] in self?.syncChannels() }
    }

    /// The channels of the current user, including empty ones, ordered by their latest message.
    nonisolated public static func defaultQuery() -> GroupChannelListQuery {
        GroupChannel.createMyGroupChannelListQuery {
            $0.order = .latestLastMessage
            $0.limit = 20
            $0.includeEmptyChannel = true
        }
    }

    /// Creates a new collection and loads the first page.
    public func reload() async {
        collection?.dispose()
        collection = SendbirdChat.createGroupChannelCollection(query: makeQuery())
        collection?.delegate = events
        await loadNextPage()
    }

    /// Loads the next page, if any.
    public func loadNextPage() async {
        guard let collection, isLoading == false else { return }
        if collection.hasNext == false, channels.isEmpty == false { return }
        isLoading = true
        defer { isLoading = false }
        do {
            _ = try await collection.loadMore()
            syncChannels()
        } catch {
            self.error = error
        }
    }

    /// Stops receiving channel events.
    public func dispose() {
        collection?.dispose()
        collection = nil
    }

    /// Redraws the channels, for example after changing a channel in place.
    public func refresh() {
        syncChannels()
    }

    private func syncChannels() {
        channels = collection?.sortedChannelList ?? []
        hasNext = collection?.hasNext ?? false
        revision += 1
    }
}

/// Receives the events of a `GroupChannelCollection` on the main queue, where the SDK calls delegates by default.
@MainActor
final class GroupChannelCollectionEvents: NSObject, @preconcurrency GroupChannelCollectionDelegate {
    var onChange: () -> Void = { }

    func channelCollection(_ collection: GroupChannelCollection, context: ChannelContext, addedChannels channels: [GroupChannel]) {
        onChange()
    }

    func channelCollection(_ collection: GroupChannelCollection, context: ChannelContext, updatedChannels channels: [GroupChannel]) {
        onChange()
    }

    func channelCollection(_ collection: GroupChannelCollection, context: ChannelContext, deletedChannelURLs: [String]) {
        onChange()
    }
}

extension GroupChannelCollection {

    /// `channelList`, with channels without messages placed by their creation time.
    ///
    /// Workaround for the Chat SDK (4.39.15): with the `.latestLastMessage` order, the collection lists
    /// channels without messages last, and compares their creation time in seconds with the time of the
    /// last message of other channels in milliseconds. So a new empty channel is listed last, or not at all
    /// while the collection has more pages (`hasNext`); the samples open a channel right after creating it.
    /// This sorts the list again by the latest activity, with both times in milliseconds.
    var sortedChannelList: [GroupChannel] {
        let channels = channelList
        guard query.order == .latestLastMessage else { return channels }
        func latestActivity(_ channel: GroupChannel) -> Int64 {
            channel.lastMessage?.createdAt ?? channel.createdAt * 1000
        }
        return channels.enumerated()
            .sorted { lhs, rhs in
                let lhsTime = latestActivity(lhs.element), rhsTime = latestActivity(rhs.element)
                return lhsTime != rhsTime ? lhsTime > rhsTime : lhs.offset < rhs.offset
            }
            .map(\.element)
    }
}
