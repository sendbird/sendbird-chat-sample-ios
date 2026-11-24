//
//  GroupChannelModel.swift
//  SwiftUICommonModule
//

import Foundation
import Observation
@preconcurrency import SendbirdChatSDK

/// Keeps the messages of a group channel up to date with a `MessageCollection`, and sends messages.
///
/// The collection loads messages from the local cache and the server, adds the messages you send
/// as pending until they succeed or fail, and calls its delegate on every change.
@MainActor
@Observable
public final class GroupChannelModel {

    /// The latest state of the channel.
    public private(set) var channel: GroupChannel

    /// Succeeded, pending and failed messages, oldest first.
    public private(set) var messages: [BaseMessage] = []
    /// Increases on every change of the messages or the channel, except typing status changes,
    /// which no message shows. The SDK updates channels and messages in place, and `@Observable`
    /// skips notifying when an array holds the same objects, so views read `revision` to redraw.
    public private(set) var revision = 0
    /// Increases on every change of the channel, including typing status changes.
    public private(set) var channelRevision = 0
    public private(set) var hasPrevious = false
    public private(set) var hasNext = false
    public private(set) var isLoading = false

    /// `true` once the channel is deleted or the current user is no longer a member.
    public private(set) var isChannelDeleted = false
    public var error: Error?

    @ObservationIgnored private var collection: MessageCollection?
    @ObservationIgnored private var params: MessageListParams?
    @ObservationIgnored private let events = MessageCollectionEvents()
    @ObservationIgnored private let makeParams: () -> MessageListParams
    @ObservationIgnored private var fileDataForResending: [String: Data] = [:]

    /// - Parameters:
    ///   - channel: The channel to show.
    ///   - makeParams: Builds the parameters of the collection, for example to include reactions or thread info.
    public init(channel: GroupChannel, makeParams: @escaping () -> MessageListParams = GroupChannelModel.defaultParams) {
        self.channel = channel
        self.makeParams = makeParams
        events.onMessagesChange = { [weak self] in self?.syncMessages() }
        events.onChannelUpdate = { [weak self] channel, source in
            guard let self else { return }
            self.channel = channel
            self.channelRevision += 1
            if source != .eventTypingStatusUpdated {
                self.revision += 1
            }
        }
        events.onChannelDelete = { [weak self] in self?.isChannelDeleted = true }
        events.onHugeGap = { [weak self] in Task { await self?.start() } }
    }

    /// 20 messages around the starting point, with replies, thread info and parent message info.
    nonisolated public static func defaultParams() -> MessageListParams {
        let params = MessageListParams()
        params.previousResultSize = 20
        params.nextResultSize = 20
        params.replyType = .all
        params.includeThreadInfo = true
        params.includeParentMessageInfo = true
        return params
    }

    // MARK: Loading

    /// Starts the collection from the latest message. The cached messages show first. The server's messages
    /// replace them only when the cache doesn't cover the latest messages; later changes arrive as events.
    public func start() async {
        collection?.dispose()
        let params = makeParams()
        self.params = params
        let collection = SendbirdChat.createMessageCollection(channel: channel, startingPoint: .max, params: params)
        collection.delegate = events
        self.collection = collection
        isLoading = true
        let error: SBError? = await withCheckedContinuation { continuation in
            collection.startCollection(
                initPolicy: .cacheAndReplaceByApi,
                cacheResultHandler: { [events] _, _ in
                    // The cached messages arrive first. Show them while the server responds.
                    MainActor.assumeIsolated { events.onMessagesChange() }
                },
                apiResultHandler: { _, error in
                    continuation.resume(returning: error)
                }
            )
        }
        // A newer `start()` replaced this collection, for example after a huge gap. Its own call reports the result.
        guard self.collection === collection else { return }
        if let error { self.error = error }
        syncMessages()
        isLoading = false
    }

    /// Loads older messages, if any.
    public func loadPrevious() async {
        guard let collection, collection.hasPrevious, isLoading == false else { return }
        isLoading = true
        defer { isLoading = false }
        do {
            _ = try await collection.loadPrevious()
            syncMessages()
        } catch {
            self.error = error
        }
    }

    /// Loads newer messages, if any.
    public func loadNext() async {
        guard let collection, collection.hasNext, isLoading == false else { return }
        isLoading = true
        defer { isLoading = false }
        do {
            _ = try await collection.loadNext()
            syncMessages()
        } catch {
            self.error = error
        }
    }

    /// Stops receiving message events.
    public func dispose() {
        collection?.dispose()
        collection = nil
    }

    // MARK: Sending

    /// Sends a text message.
    public func sendMessage(_ text: String) async {
        await sendMessage(params: UserMessageCreateParams(message: text))
    }

    /// Sends a user message. The collection shows it as pending right away.
    public func sendMessage(params: UserMessageCreateParams) async {
        await send { completion in
            channel.sendUserMessage(params: params) { message, error in completion(message, error) }
        }
    }

    /// Sends a file message with a thumbnail for images.
    public func sendFile(_ file: SampleFile) async {
        let params = FileMessageCreateParams(file: file.data)
        params.fileName = file.name
        params.fileSize = UInt(file.data.count)
        params.mimeType = file.mimeType
        params.thumbnailSizes = [.make(maxWidth: 320, maxHeight: 320)]
        await sendFile(params: params, data: file.data)
    }

    /// Sends a file message. `data` is kept to resend the message if it fails.
    public func sendFile(params: FileMessageCreateParams, data: Data?) async {
        await send { completion in
            let pending = channel.sendFileMessage(params: params) { message, error in completion(message, error) }
            if let pending, let data { fileDataForResending[pending.requestId] = data }
            return pending
        }
    }

    /// Resends a failed user or file message.
    public func resend(_ message: BaseMessage) async {
        if let userMessage = message as? UserMessage {
            await send { completion in
                channel.resendUserMessage(userMessage) { message, error in completion(message, error) }
            }
        } else if let fileMessage = message as? FileMessage {
            let data = fileDataForResending[fileMessage.requestId]
            await send { completion in
                channel.resendFileMessage(fileMessage, binaryData: data) { message, error in completion(message, error) }
            }
        }
    }

    /// Updates the text of a user message.
    public func update(_ message: UserMessage, text: String) async {
        do {
            try await channel.updateUserMessage(messageId: message.messageId, params: UserMessageUpdateParams(message: text))
        } catch {
            self.error = error
        }
    }

    /// Deletes a sent message, or removes a failed one from the collection.
    public func delete(_ message: BaseMessage) async {
        if message.sendingStatus == .failed {
            // The collection removes failed messages asynchronously and sends no event, so redraw when it is done.
            collection?.removeFailed(messages: [message]) { [weak self] _, _ in
                MainActor.assumeIsolated { self?.syncMessages() }
            }
            return
        }
        guard message.sendingStatus == .succeeded else { return }
        do {
            try await channel.deleteMessage(message)
        } catch {
            self.error = error
        }
    }

    /// Marks all messages in the channel as read.
    public func markAsRead() async {
        try? await channel.markAsRead()
    }

    // MARK: Private

    /// Redraws the channel and its messages, for example after applying a reaction event to a message in place.
    public func refresh() {
        syncMessages()
    }

    /// Waits for the result of a send or a resend. The collection shows the message as pending, then as sent or failed.
    private func send(_ start: (@escaping (BaseMessage?, SBError?) -> Void) -> BaseMessage?) async {
        let result = await withCheckedContinuation { (continuation: CheckedContinuation<UncheckedBox<(message: BaseMessage?, error: SBError?)>, Never>) in
            _ = start { message, error in
                continuation.resume(returning: UncheckedBox((message, error)))
            }
        }.value
        if let message = result.message, message.sendingStatus == .succeeded {
            fileDataForResending[message.requestId] = nil
        }
        guard let error = result.error else { return }
        // With local caching, a message sent while offline stays pending and is resent automatically
        // on reconnection, even though its completion reports an error. Don't alert for those.
        let isWaitingForResend = collection?.pendingMessages.contains { $0.requestId == result.message?.requestId } ?? false
        if isWaitingForResend == false {
            self.error = error
        }
    }

    private func syncMessages() {
        revision += 1
        guard let collection else { return }
        // Sent messages come ordered from the collection. Unsent ones belong after the latest message,
        // so they show only once the list reaches the end, ordered by when they were created on this device.
        // The collection keeps every unsent message of the channel. Show only those the list params would show,
        // for example no replies when the params exclude them.
        let unsent = (collection.failedMessages + collection.pendingMessages)
            .filter { params?.belongsTo($0) ?? true }
            .sorted { $0.createdAt < $1.createdAt }
        messages = collection.succeededMessages + (collection.hasNext ? [] : unsent)
        hasPrevious = collection.hasPrevious
        hasNext = collection.hasNext
    }
}

/// Receives the events of a `MessageCollection` on the main queue, where the SDK calls delegates by default.
@MainActor
final class MessageCollectionEvents: NSObject, @preconcurrency MessageCollectionDelegate {
    var onMessagesChange: () -> Void = { }
    var onChannelUpdate: (GroupChannel, CollectionEventSource) -> Void = { _, _ in }
    var onChannelDelete: () -> Void = { }
    var onHugeGap: () -> Void = { }

    func messageCollection(_ collection: MessageCollection, context: MessageContext, channel: GroupChannel, addedMessages: [BaseMessage]) {
        onMessagesChange()
    }

    func messageCollection(_ collection: MessageCollection, context: MessageContext, channel: GroupChannel, updatedMessages: [BaseMessage]) {
        onMessagesChange()
    }

    func messageCollection(_ collection: MessageCollection, context: MessageContext, channel: GroupChannel, deletedMessages: [BaseMessage]) {
        onMessagesChange()
    }

    func messageCollection(_ collection: MessageCollection, channelContext: ChannelContext, updatedChannel: GroupChannel) {
        onChannelUpdate(updatedChannel, channelContext.source)
    }

    func messageCollection(_ collection: MessageCollection, channelContext: ChannelContext, deletedChannel channelURL: String) {
        onChannelDelete()
    }

    func didDetectHugeGap(_ collection: MessageCollection) {
        onHugeGap()
    }
}
