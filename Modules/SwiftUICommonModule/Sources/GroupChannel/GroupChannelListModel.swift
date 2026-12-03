//
//  GroupChannelListModel.swift
//  SwiftUICommonModule
//

import Foundation
import Observation
@preconcurrency import SendbirdChatSDK

@MainActor
@Observable
public final class GroupChannelListModel {

    public private(set) var channels: [GroupChannel] = []
    public private(set) var hasNext = false
    public private(set) var isLoading = false
    /// `true` once the first page has loaded or failed to load.
    public private(set) var hasLoaded = false
    /// `true` after the last `loadNextPage()` failed, until the next attempt.
    public private(set) var hasFailedNextPage = false
    public var error: (any Error)?
    private var versions = Versions()

    /// The channels with their versions, for views that show what changes in a channel.
    public var items: [ChannelItem] {
        channels.map { ChannelItem(channel: $0, version: versions[$0.channelURL]) }
    }

    @ObservationIgnored private var collection: GroupChannelCollection?
    @ObservationIgnored private let events = GroupChannelCollectionEvents()
    @ObservationIgnored private let makeQuery: () -> GroupChannelListQuery
    @ObservationIgnored private let channelEvents = NewChannelEvents()
    @ObservationIgnored private let channelEventsIdentifier = UUID().uuidString
    @ObservationIgnored private var channelsFromEvents: [String: GroupChannel] = [:]

    public init(makeQuery: @escaping () -> GroupChannelListQuery = GroupChannelListModel.defaultQuery) {
        self.makeQuery = makeQuery
        events.onChange = { [weak self] updatedChannels in
            self?.versions.increase(updatedChannels.map(\.channelURL))
            self?.syncChannels()
        }
        channelEvents.onJoin = { [weak self] channel in self?.addChannelFromEvent(channel) }
        channelEvents.onChange = { [weak self] channel in self?.updateChannelFromEvent(channel) }
        channelEvents.onRemove = { [weak self] channelURL in self?.removeChannelFromEvent(channelURL) }
        // The channels added from events may have been deleted or left while the device was offline, and the
        // collection ignores changes to channels it doesn't list. A new collection lists them from the server.
        channelEvents.onReconnect = { [weak self] in
            guard let self, channelsFromEvents.isEmpty == false else { return }
            Task { await self.reload() }
        }
    }

    isolated deinit {
        collection?.dispose()
        SendbirdChat.removeChannelDelegate(forIdentifier: channelEventsIdentifier)
        SendbirdChat.removeConnectionDelegate(forIdentifier: channelEventsIdentifier)
    }

    nonisolated public static func defaultQuery() -> GroupChannelListQuery {
        GroupChannel.createMyGroupChannelListQuery {
            $0.order = .latestLastMessage
            $0.limit = 20
            $0.includeEmptyChannel = true
        }
    }

    public func reload() async {
        // Not in `init`: a view creates a new model every time SwiftUI recreates the view, and `@State` keeps
        // only the first one. Adding the delegate again with the same identifier replaces them.
        SendbirdChat.addChannelDelegate(channelEvents, identifier: channelEventsIdentifier)
        SendbirdChat.addConnectionDelegate(channelEvents, identifier: channelEventsIdentifier)
        collection?.dispose()
        collection = SendbirdChat.createGroupChannelCollection(query: makeQuery())
        collection?.delegate = events
        channelsFromEvents = [:]
        isLoading = false
        await loadNextPage()
        hasLoaded = true
    }

    public func loadNextPage() async {
        guard let collection, isLoading == false else { return }
        if collection.hasNext == false, channels.isEmpty == false { return }
        hasFailedNextPage = false
        isLoading = true
        // A `reload()` during the request replaced the collection. The new collection reports its own results.
        defer { if collection === self.collection { isLoading = false } }
        do {
            _ = try await collection.loadMore()
            guard collection === self.collection else { return }
            syncChannels()
        } catch {
            guard collection === self.collection else { return }
            hasFailedNextPage = true
            self.error = error
        }
    }

    /// Both the invitation and the join arrive for a new channel, so adding the same channel again does nothing.
    private func addChannelFromEvent(_ channel: GroupChannel) {
        guard let collection,
              collection.query.belongsTo(channel: channel),
              collection.channelList.contains(where: { $0.channelURL == channel.channelURL }) == false else { return }
        channelsFromEvents[channel.channelURL] = channel
        syncChannels()
    }

    private func updateChannelFromEvent(_ channel: GroupChannel) {
        guard let collection, channelsFromEvents[channel.channelURL] != nil else { return }
        channelsFromEvents[channel.channelURL] = collection.query.belongsTo(channel: channel) ? channel : nil
        versions.increase([channel.channelURL])
        syncChannels()
    }

    private func removeChannelFromEvent(_ channelURL: String) {
        guard channelsFromEvents.removeValue(forKey: channelURL) != nil else { return }
        syncChannels()
    }

    private func syncChannels() {
        guard let collection else {
            channels = []
            hasNext = false
            return
        }
        let listedURLs = Set(collection.channelList.map(\.channelURL))
        channelsFromEvents = channelsFromEvents.filter { listedURLs.contains($0.key) == false }
        channels = collection.sortedChannelList(adding: Array(channelsFromEvents.values))
        hasNext = collection.hasNext
    }
}

/// The SDK calls delegates on the main queue by default.
@MainActor
final class GroupChannelCollectionEvents: NSObject, @preconcurrency GroupChannelCollectionDelegate {
    /// Receives the channels that changed in place.
    var onChange: (_ updatedChannels: [GroupChannel]) -> Void = { _ in }

    func channelCollection(_ collection: GroupChannelCollection, context: ChannelContext, addedChannels channels: [GroupChannel]) {
        onChange([])
    }

    func channelCollection(_ collection: GroupChannelCollection, context: ChannelContext, updatedChannels channels: [GroupChannel]) {
        onChange(channels)
    }

    func channelCollection(_ collection: GroupChannelCollection, context: ChannelContext, deletedChannelURLs: [String]) {
        onChange([])
    }
}

/// Workaround for the Chat SDK (4.39.15): the collection doesn't add a new channel without messages, such as
/// a channel the current user was just invited to, while it has more pages and its last listed channel has
/// a message. It compares the channel's creation time in seconds with message times in milliseconds.
/// The SDK still reports the channel in real time to channel delegates, so the list adds it from these events
/// when it matches the query, and follows its changes until the collection lists it.
@MainActor
final class NewChannelEvents: NSObject, @preconcurrency GroupChannelDelegate, @preconcurrency ConnectionDelegate {
    var onJoin: (GroupChannel) -> Void = { _ in }
    var onChange: (GroupChannel) -> Void = { _ in }
    var onRemove: (String) -> Void = { _ in }
    var onReconnect: () -> Void = { }

    func didSucceedReconnection() {
        onReconnect()
    }

    func channel(_ channel: GroupChannel, didReceiveInvitation invitees: [User]?, inviter: User?) {
        guard invitees?.contains(where: isCurrentUser) == true else { return }
        onJoin(channel)
    }

    func channel(_ channel: GroupChannel, userDidJoin user: User) {
        guard isCurrentUser(user) else { return }
        onJoin(channel)
    }

    func channel(_ channel: GroupChannel, didDeclineInvitation invitee: User, inviter: User?) {
        guard isCurrentUser(invitee) else { return }
        onRemove(channel.channelURL)
    }

    // `query.belongsTo(channel:)` stays true for a private channel the user left or was banned from.
    func channel(_ channel: GroupChannel, userDidLeave user: User) {
        guard isCurrentUser(user) else { return }
        onRemove(channel.channelURL)
    }

    func channel(_ channel: BaseChannel, userWasBanned user: RestrictedUser) {
        guard isCurrentUser(user) else { return }
        onRemove(channel.channelURL)
    }

    func channelWasDeleted(_ channelURL: String, channelType: ChannelType) {
        onRemove(channelURL)
    }

    func channelWasHidden(_ channel: GroupChannel) {
        onChange(channel)
    }

    func channelWasChanged(_ channel: BaseChannel) {
        guard let channel = channel as? GroupChannel else { return }
        onChange(channel)
    }

    private func isCurrentUser(_ user: User) -> Bool {
        user.userId == SendbirdChat.getCurrentUser()?.userId
    }
}

extension GroupChannelCollection {

    /// Workaround for the Chat SDK (4.39.15): with the `.latestLastMessage` order, the collection lists
    /// channels without messages last, and compares their creation time in seconds with the time of the
    /// last message of other channels in milliseconds. This sorts the list again by the latest activity,
    /// with both times in milliseconds.
    func sortedChannelList(adding otherChannels: [GroupChannel]) -> [GroupChannel] {
        let listedURLs = Set(channelList.map(\.channelURL))
        let channels = channelList + otherChannels.filter { listedURLs.contains($0.channelURL) == false }
        guard query.order == .latestLastMessage else {
            guard otherChannels.isEmpty == false else { return channels }
            return channels.sorted { GroupChannel.compare(channelA: $0, channelB: $1, order: query.order) }
        }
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
