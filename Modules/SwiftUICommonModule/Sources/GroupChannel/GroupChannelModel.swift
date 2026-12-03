//
//  GroupChannelModel.swift
//  SwiftUICommonModule
//

import Foundation
import Observation
@preconcurrency import SendbirdChatSDK

@MainActor
@Observable
public final class GroupChannelModel {

    /// The SDK updates the channel object in place. Reading `channel` also reads its version,
    /// so a view that reads it redraws on every channel update, including typing status changes.
    public var channel: GroupChannel {
        _ = channelVersion
        return storedChannel
    }

    public private(set) var messages: [BaseMessage] = []
    public private(set) var hasPrevious = false
    public private(set) var hasNext = false
    public private(set) var isLoading = false
    /// `true` after the last `loadPrevious()` failed, until the next attempt.
    public private(set) var hasFailedToLoadPrevious = false

    /// `true` once the channel is deleted or the current user is no longer a member.
    public private(set) var isChannelDeleted = false
    public var error: (any Error)?

    private var channelVersion = 0
    private var messageVersions = Versions()

    /// The messages with their versions, for views that show what changes in a message.
    public var items: [MessageItem] {
        messages.map { MessageItem(message: $0, version: messageVersions[$0.listID]) }
    }

    @ObservationIgnored private var storedChannel: GroupChannel
    @ObservationIgnored private var collection: MessageCollection?
    @ObservationIgnored private var params: MessageListParams?
    @ObservationIgnored private let events = MessageCollectionEvents()
    @ObservationIgnored private let makeParams: () -> MessageListParams
    @ObservationIgnored private var fileDataForResending: [String: Data] = [:]
    @ObservationIgnored private var isStarting = false

    public init(channel: GroupChannel, makeParams: @escaping () -> MessageListParams = GroupChannelModel.defaultParams) {
        self.storedChannel = channel
        self.makeParams = makeParams
        events.onMessagesChange = { [weak self] updatedMessages in
            self?.messageVersions.increase(updatedMessages.map(\.listID))
            self?.syncMessages()
        }
        events.onChannelUpdate = { [weak self] channel in
            self?.storedChannel = channel
            self?.channelVersion += 1
        }
        events.onChannelDelete = { [weak self] in self?.isChannelDeleted = true }
        events.onHugeGap = { [weak self] in Task { await self?.start() } }
    }

    isolated deinit {
        collection?.dispose()
    }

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
        isStarting = true
        let error: SBError? = await withCheckedContinuation { continuation in
            collection.startCollection(
                initPolicy: .cacheAndReplaceByApi,
                cacheResultHandler: { [weak self] _, _ in
                    self?.syncMessages()
                },
                apiResultHandler: { _, error in
                    continuation.resume(returning: error)
                }
            )
        }
        // A newer `start()` replaced this collection, for example after a huge gap. Its own call reports the result.
        guard self.collection === collection else { return }
        if let error { self.error = error }
        isStarting = false
        syncMessages()
        isLoading = false
    }

    public func startIfNeeded() async {
        guard collection == nil else { return }
        await start()
    }

    public func loadPrevious() async {
        guard let collection, collection.hasPrevious, isLoading == false else { return }
        hasFailedToLoadPrevious = false
        isLoading = true
        defer { if collection === self.collection { isLoading = false } }
        do {
            _ = try await collection.loadPrevious()
            guard collection === self.collection else { return }
            syncMessages()
        } catch {
            // A disposed or replaced collection fails with `collectionDisposed`, which isn't worth showing.
            guard collection === self.collection else { return }
            hasFailedToLoadPrevious = true
            self.error = error
        }
    }

    // MARK: Sending

    public func sendMessage(_ text: String) async {
        await sendMessage(params: UserMessageCreateParams(message: text))
    }

    /// The collection shows it as pending right away.
    public func sendMessage(params: UserMessageCreateParams) async {
        await send { completion in
            channel.sendUserMessage(params: params) { message, error in completion(message, error) }
        }
    }

    public func sendFile(_ file: SampleFile) async {
        let params = FileMessageCreateParams(file: file.data)
        params.fileName = file.name
        params.fileSize = UInt(file.data.count)
        params.mimeType = file.mimeType
        params.thumbnailSizes = [.make(maxWidth: 320, maxHeight: 320)]
        await sendFile(params: params, data: file.data)
    }

    /// `data` is kept to resend the message if it fails.
    public func sendFile(params: FileMessageCreateParams, data: Data?) async {
        await send { completion in
            let pending = channel.sendFileMessage(params: params) { message, error in completion(message, error) }
            if let pending, let data { fileDataForResending[pending.requestId] = data }
            return pending
        }
    }

    /// Returns the pending message right away, for example to cancel the upload with its request ID.
    /// Unlike `sendFile(params:data:)`, the caller handles the result, and no error goes to `error`.
    /// `data` is kept to resend the message if it fails.
    @discardableResult
    public func sendFile(
        params: FileMessageCreateParams,
        data: Data?,
        progressHandler: @escaping @MainActor (_ totalBytesSent: Int64, _ totalBytesExpectedToSend: Int64) -> Void,
        completionHandler: @escaping @MainActor (FileMessage?, SBError?) -> Void
    ) -> FileMessage? {
        let pending = channel.sendFileMessage(
            params: params,
            progressHandler: { _, _, totalBytesSent, totalBytesExpectedToSend in
                progressHandler(totalBytesSent, totalBytesExpectedToSend)
            },
            completionHandler: { [weak self] message, error in
                if let message, message.sendingStatus == .succeeded || message.sendingStatus == .canceled {
                    self?.fileDataForResending[message.requestId] = nil
                }
                completionHandler(message, error)
            }
        )
        if let pending, let data { fileDataForResending[pending.requestId] = data }
        return pending
    }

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

    public func update(_ message: UserMessage, text: String) async {
        do {
            try await channel.updateUserMessage(messageId: message.messageId, params: UserMessageUpdateParams(message: text))
        } catch {
            self.error = error
        }
    }

    public func delete(_ message: BaseMessage) async {
        if message.sendingStatus == .failed {
            fileDataForResending[message.requestId] = nil
            // The collection removes failed messages asynchronously and sends no event, so redraw when it is done.
            collection?.removeFailed(messages: [message]) { [weak self] _, _ in
                self?.syncMessages()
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

    public func markAsRead() async {
        try? await channel.markAsRead()
    }

    /// Call after applying an event to a message in place, such as a reaction event.
    public func refresh(_ message: BaseMessage) {
        messageVersions.increase([message.listID])
    }

    /// Call after changing the channel in place, such as freezing it.
    public func refreshChannel() {
        channelVersion += 1
    }

    // MARK: Private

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
        guard let collection else { return }
        // Sent messages come ordered from the collection. Unsent ones belong after the latest message,
        // so they show only once the list reaches the end, ordered by when they were created on this device.
        // The collection keeps every unsent message of the channel. Show only those the list params would show,
        // for example no replies when the params exclude them.
        let unsent = (collection.failedMessages + collection.pendingMessages)
            .filter { params?.belongsTo($0) ?? true }
            .sorted { $0.createdAt < $1.createdAt }
        messages = collection.succeededMessages + (collection.hasNext ? [] : unsent)
        // Older messages load only after the collection starts. Showing `hasPrevious` before that would make the list
        // ask for them while the cached messages show, and not again.
        hasPrevious = collection.hasPrevious && isStarting == false
        hasNext = collection.hasNext
    }
}

/// The SDK calls delegates on the main queue by default.
@MainActor
final class MessageCollectionEvents: NSObject, @preconcurrency MessageCollectionDelegate {
    /// Receives the messages that changed in place.
    var onMessagesChange: (_ updatedMessages: [BaseMessage]) -> Void = { _ in }
    var onChannelUpdate: (GroupChannel) -> Void = { _ in }
    var onChannelDelete: () -> Void = { }
    var onHugeGap: () -> Void = { }

    func messageCollection(_ collection: MessageCollection, context: MessageContext, channel: GroupChannel, addedMessages: [BaseMessage]) {
        onMessagesChange([])
    }

    func messageCollection(_ collection: MessageCollection, context: MessageContext, channel: GroupChannel, updatedMessages: [BaseMessage]) {
        onMessagesChange(updatedMessages)
    }

    func messageCollection(_ collection: MessageCollection, context: MessageContext, channel: GroupChannel, deletedMessages: [BaseMessage]) {
        onMessagesChange([])
    }

    func messageCollection(_ collection: MessageCollection, channelContext: ChannelContext, updatedChannel: GroupChannel) {
        onChannelUpdate(updatedChannel)
    }

    func messageCollection(_ collection: MessageCollection, channelContext: ChannelContext, deletedChannel channelURL: String) {
        onChannelDelete()
    }

    func didDetectHugeGap(_ collection: MessageCollection) {
        onHugeGap()
    }
}
