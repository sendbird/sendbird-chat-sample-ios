//
//  OpenChannelModel.swift
//  SwiftUICommonModule
//

import Foundation
import Observation
@preconcurrency import SendbirdChatSDK

/// Open channels have no message collection, so this model loads messages by timestamp
/// and reloads the latest messages after a reconnection.
@MainActor
@Observable
public final class OpenChannelModel {

    public private(set) var channel: OpenChannel

    public private(set) var messages: [BaseMessage] = [] {
        didSet { revision += 1 }
    }
    /// Increases on every change. The SDK updates channels and messages in place, and `@Observable`
    /// skips notifying when an array holds the same objects, so views read `revision` to redraw.
    public private(set) var revision = 0
    public private(set) var hasPrevious = true
    public private(set) var isLoading = false

    public private(set) var isChannelDeleted = false
    public var error: Error?

    @ObservationIgnored private let events = OpenChannelEvents()
    @ObservationIgnored private let identifier = UUID().uuidString
    @ObservationIgnored private let makeParams: () -> MessageListParams
    @ObservationIgnored private var fileDataForResending: [String: Data] = [:]
    @ObservationIgnored private var loadGeneration = 0

    nonisolated private static let pageSize = 30

    public init(channel: OpenChannel, makeParams: @escaping () -> MessageListParams = OpenChannelModel.defaultParams) {
        self.channel = channel
        self.makeParams = makeParams
        events.channelURL = channel.channelURL
        events.onReceive = { [weak self] message in self?.upsert(message) }
        // An updated message replaces its loaded copy. Older messages that are not loaded are ignored.
        events.onUpdate = { [weak self] message in self?.replace(message) }
        events.onDelete = { [weak self] messageId in self?.messages.removeAll { $0.messageId == messageId } }
        events.onChannelChange = { [weak self] channel in
            self?.channel = channel
            self?.revision += 1
        }
        events.onChannelDelete = { [weak self] in self?.isChannelDeleted = true }
        events.onReconnect = { [weak self] in Task { await self?.loadLatest() } }
    }

    nonisolated public static func defaultParams() -> MessageListParams {
        let params = MessageListParams()
        params.previousResultSize = pageSize
        params.nextResultSize = 0
        params.isInclusive = false
        params.replyType = .all
        params.includeThreadInfo = true
        params.includeParentMessageInfo = true
        params.includeMetaArray = true
        return params
    }

    // MARK: Loading

    public func start() async {
        SendbirdChat.addChannelDelegate(events, identifier: identifier)
        SendbirdChat.addConnectionDelegate(events, identifier: identifier)
        do {
            try await channel.enter()
        } catch {
            self.error = error
        }
        await loadLatest()
    }

    public func stop() async {
        SendbirdChat.removeChannelDelegate(forIdentifier: identifier)
        SendbirdChat.removeConnectionDelegate(forIdentifier: identifier)
        try? await channel.exit()
    }

    func loadLatest() async {
        loadGeneration += 1
        let generation = loadGeneration
        isLoading = true
        defer { if generation == loadGeneration { isLoading = false } }
        do {
            let latest = try await channel.getMessages(byTimestamp: .max, params: makeParams())
            guard generation == loadGeneration else { return }
            let isInLatest = { (message: BaseMessage) in latest.contains(where: { $0.isSameMessage(as: message) }) }
            // Keep the messages received in real time during the reload, which `latest` may not include yet.
            let newer = messages.filter { message in
                message.messageId != 0 && message.createdAt > (latest.last?.createdAt ?? 0) && isInLatest(message) == false
            }
            let unsent = messages.filter { message in
                (message.sendingStatus == .pending || message.sendingStatus == .failed) && isInLatest(message) == false
            }
            messages = latest + newer + unsent
            hasPrevious = latest.count >= Self.pageSize
        } catch {
            self.error = error
        }
    }

    public func loadPrevious() async {
        guard hasPrevious, isLoading == false, let oldest = messages.first?.createdAt else { return }
        let generation = loadGeneration
        isLoading = true
        defer { if generation == loadGeneration { isLoading = false } }
        do {
            let previous = try await channel.getMessages(byTimestamp: oldest, params: makeParams())
            guard generation == loadGeneration else { return }
            messages.insert(contentsOf: previous, at: 0)
            hasPrevious = previous.count >= Self.pageSize
        } catch {
            self.error = error
        }
    }

    // MARK: Sending

    public func sendMessage(_ text: String) async {
        await sendMessage(params: UserMessageCreateParams(message: text))
    }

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
            let updated = try await channel.updateUserMessage(messageId: message.messageId, params: UserMessageUpdateParams(message: text))
            upsert(updated)
        } catch {
            self.error = error
        }
    }

    public func delete(_ message: BaseMessage) async {
        if message.sendingStatus == .failed || message.sendingStatus == .pending {
            messages.removeAll { $0.requestId == message.requestId }
            return
        }
        do {
            try await channel.deleteMessage(message)
            messages.removeAll { $0.messageId == message.messageId }
        } catch {
            self.error = error
        }
    }

    /// Shows a message this device sent outside the model, such as a reply sent from a thread screen.
    /// The SDK doesn't report a message back to the device that sent it in an open channel.
    public func add(_ message: BaseMessage) {
        upsert(message)
    }

    /// Call after applying an event to a message in place, such as a reaction event.
    public func refresh() {
        revision += 1
    }

    // MARK: Private

    private func send(_ start: (@escaping (BaseMessage?, SBError?) -> Void) -> BaseMessage?) async {
        let result = await withCheckedContinuation { (continuation: CheckedContinuation<UncheckedBox<(message: BaseMessage?, error: SBError?)>, Never>) in
            let pending = start { message, error in
                continuation.resume(returning: UncheckedBox((message, error)))
            }
            if let pending { upsert(pending) }
        }.value
        if let message = result.message {
            upsert(message)
            if message.sendingStatus == .succeeded { fileDataForResending[message.requestId] = nil }
        }
        if let error = result.error { self.error = error }
    }

    private func replace(_ message: BaseMessage) {
        guard let index = messages.firstIndex(where: { $0.isSameMessage(as: message) }) else { return }
        messages[index] = message
    }

    private func upsert(_ message: BaseMessage) {
        if let index = messages.firstIndex(where: { $0.isSameMessage(as: message) }) {
            messages[index] = message
        } else {
            messages.append(message)
        }
    }
}

extension BaseMessage {
    /// Whether both objects represent the same message, matching sent messages by ID and unsent ones by request ID.
    func isSameMessage(as other: BaseMessage) -> Bool {
        if messageId != 0, messageId == other.messageId { return true }
        return requestId.isEmpty == false && requestId == other.requestId
    }
}

@MainActor
final class OpenChannelEvents: NSObject, @preconcurrency OpenChannelDelegate, @preconcurrency ConnectionDelegate {
    var channelURL = ""
    var onReceive: (BaseMessage) -> Void = { _ in }
    var onUpdate: (BaseMessage) -> Void = { _ in }
    var onDelete: (Int64) -> Void = { _ in }
    var onChannelChange: (OpenChannel) -> Void = { _ in }
    var onChannelDelete: () -> Void = { }
    var onReconnect: () -> Void = { }

    func channel(_ channel: BaseChannel, didReceive message: BaseMessage) {
        guard channel.channelURL == channelURL else { return }
        onReceive(message)
    }

    func channel(_ channel: BaseChannel, didUpdate message: BaseMessage) {
        guard channel.channelURL == channelURL else { return }
        onUpdate(message)
    }

    func channel(_ channel: BaseChannel, messageWasDeleted messageId: Int64) {
        guard channel.channelURL == channelURL else { return }
        onDelete(messageId)
    }

    func channelWasChanged(_ channel: BaseChannel) {
        guard channel.channelURL == channelURL, let openChannel = channel as? OpenChannel else { return }
        onChannelChange(openChannel)
    }

    func channelWasDeleted(_ channelURL: String, channelType: ChannelType) {
        guard channelURL == self.channelURL else { return }
        onChannelDelete()
    }

    func didSucceedReconnection() {
        onReconnect()
    }
}
