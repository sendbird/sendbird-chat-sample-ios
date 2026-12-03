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

    /// The SDK updates the channel object in place. Reading `channel` also reads its version,
    /// so a view that reads it redraws on every channel update.
    public var channel: OpenChannel {
        _ = channelVersion
        return storedChannel
    }

    public private(set) var messages: [BaseMessage] = []
    public private(set) var hasPrevious = false
    public private(set) var isLoading = false
    /// `true` after the last `loadPrevious()` failed, until the next attempt.
    public private(set) var hasFailedToLoadPrevious = false

    public private(set) var isChannelDeleted = false
    public var error: (any Error)?

    private var channelVersion = 0
    private var messageVersions = Versions()

    /// The messages with their versions, for views that show what changes in a message.
    public var items: [MessageItem] {
        messages.map { MessageItem(message: $0, version: messageVersions[$0.listID]) }
    }

    @ObservationIgnored private var storedChannel: OpenChannel
    @ObservationIgnored private let events = OpenChannelEvents()
    @ObservationIgnored private let identifier = UUID().uuidString
    @ObservationIgnored private let makeParams: () -> MessageListParams
    @ObservationIgnored private var fileDataForResending: [String: Data] = [:]
    @ObservationIgnored private var loadGeneration = 0
    @ObservationIgnored private var isObserving = false
    @ObservationIgnored private var hasEntered = false
    @ObservationIgnored private var entering: Task<Void, any Error>?
    @ObservationIgnored private var hasLoadedLatest = false

    /// The SDK keeps one entered state per channel URL, so `exit()` from a model that is going away would also
    /// take a newer screen of the same channel out of it. The last model of a channel exits it.
    private static var enteredModelCounts: [String: Int] = [:]

    nonisolated private static let pageSize = 30

    public init(channel: OpenChannel, makeParams: @escaping () -> MessageListParams = OpenChannelModel.defaultParams) {
        self.storedChannel = channel
        self.makeParams = makeParams
        events.channelURL = channel.channelURL
        events.onReceive = { [weak self] message in self?.upsert(message) }
        // An updated message replaces its loaded copy. Older messages that are not loaded are ignored.
        events.onUpdate = { [weak self] message in self?.replace(message) }
        events.onDelete = { [weak self] messageId in self?.messages.removeAll { $0.messageId == messageId } }
        events.onChannelChange = { [weak self] channel in
            self?.storedChannel = channel
            self?.channelVersion += 1
        }
        events.onChannelDelete = { [weak self] in self?.isChannelDeleted = true }
        // The SDK enters again only the channels whose `enter()` succeeded.
        events.onReconnect = { [weak self] in Task { await self?.start() } }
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

    isolated deinit {
        guard isObserving else { return }
        SendbirdChat.removeChannelDelegate(forIdentifier: identifier)
        SendbirdChat.removeConnectionDelegate(forIdentifier: identifier)
        guard hasEntered else { return }
        let url = storedChannel.channelURL
        let count = (Self.enteredModelCounts[url] ?? 1) - 1
        Self.enteredModelCounts[url] = count > 0 ? count : nil
        // A user can be in up to 10 open channels at a time.
        if count <= 0 { storedChannel.exit(completionHandler: nil) }
    }

    /// Enters the channel and loads the latest messages, unless it's already done.
    /// The model exits the channel when it goes away.
    public func startIfNeeded() async {
        guard hasEntered == false || hasLoadedLatest == false else { return }
        await start()
    }

    /// Enters the channel if the user isn't in it yet, and loads the latest messages.
    public func start() async {
        if isObserving == false {
            isObserving = true
            SendbirdChat.addChannelDelegate(events, identifier: identifier)
            SendbirdChat.addConnectionDelegate(events, identifier: identifier)
        }
        await enterIfNeeded()
        await loadLatest()
    }

    /// A reconnection or the view reappearing can start the model again while it is entering, so those calls wait for
    /// the same `enter()`. Entering twice would count the model twice, and the channel would never be exited.
    private func enterIfNeeded() async {
        guard hasEntered == false else { return }
        let task: Task<Void, any Error>
        if let entering {
            task = entering
        } else {
            task = Task { try await storedChannel.enter() }
            entering = task
        }
        let result = await task.result
        // The first caller to resume handles the result.
        guard entering == task else { return }
        entering = nil
        switch result {
        case .success:
            hasEntered = true
            Self.enteredModelCounts[storedChannel.channelURL, default: 0] += 1
        case .failure(let error):
            self.error = error
        }
    }

    func loadLatest() async {
        loadGeneration += 1
        let generation = loadGeneration
        let shownBeforeLoad = Set(messages.map(\.messageId).filter { $0 != 0 })
        isLoading = true
        defer { if generation == loadGeneration { isLoading = false } }
        do {
            let latest = try await channel.getMessages(byTimestamp: .max, params: makeParams())
            guard generation == loadGeneration else { return }
            let isInLatest = { (message: BaseMessage) in latest.contains(where: { $0.isSameMessage(as: message) }) }
            // Keep the messages that arrived or were sent during the reload, which `latest` may not include yet.
            // A message shown before the reload and missing from `latest` was deleted.
            let newer = messages.filter { message in
                message.messageId != 0 && shownBeforeLoad.contains(message.messageId) == false && isInLatest(message) == false
            }
            let unsent = messages.filter { message in
                (message.sendingStatus == .pending || message.sendingStatus == .failed) && isInLatest(message) == false
            }
            messages = latest + newer + unsent
            // The reloaded messages may have changed while the device was offline.
            messageVersions.increase(latest.map(\.listID))
            hasPrevious = latest.count >= Self.pageSize
            hasLoadedLatest = true
        } catch {
            self.error = error
        }
    }

    public func loadPrevious() async {
        guard hasPrevious, isLoading == false, let oldest = messages.first?.createdAt else { return }
        let generation = loadGeneration
        hasFailedToLoadPrevious = false
        isLoading = true
        defer { if generation == loadGeneration { isLoading = false } }
        do {
            let previous = try await channel.getMessages(byTimestamp: oldest, params: makeParams())
            guard generation == loadGeneration else { return }
            messages.insert(contentsOf: previous, at: 0)
            hasPrevious = previous.count >= Self.pageSize
        } catch {
            guard generation == loadGeneration else { return }
            hasFailedToLoadPrevious = true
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

    /// Sends a message and returns it once sent. Unlike `sendMessage(params:)`, the caller handles the error,
    /// for example a screen shown above the channel screen.
    @discardableResult
    public func sendUserMessage(params: UserMessageCreateParams) async throws -> BaseMessage {
        let result = await sendAndShow { completion in
            channel.sendUserMessage(params: params) { message, error in completion(message, error) }
        }
        if let error = result.error { throw error }
        guard let message = result.message else { throw MissingResultError() }
        return message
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
            // A reload during the request may have dropped an older message from the list.
            replace(updated)
        } catch {
            self.error = error
        }
    }

    public func delete(_ message: BaseMessage) async {
        if message.sendingStatus == .failed || message.sendingStatus == .pending {
            messages.removeAll { $0.requestId == message.requestId }
            fileDataForResending[message.requestId] = nil
            return
        }
        do {
            try await channel.deleteMessage(message)
            messages.removeAll { $0.messageId == message.messageId }
        } catch {
            self.error = error
        }
    }

    // MARK: Private

    private func send(_ start: (@escaping (BaseMessage?, SBError?) -> Void) -> BaseMessage?) async {
        if let error = await sendAndShow(start).error { self.error = error }
    }

    /// Shows the pending message right away, then the sent or failed message.
    private func sendAndShow(_ start: (@escaping (BaseMessage?, SBError?) -> Void) -> BaseMessage?) async -> (message: BaseMessage?, error: SBError?) {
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
        return result
    }

    private func replace(_ message: BaseMessage) {
        guard let index = messages.firstIndex(where: { $0.isSameMessage(as: message) }) else { return }
        messages[index] = message
        messageVersions.increase([message.listID])
    }

    private func upsert(_ message: BaseMessage) {
        if let index = messages.firstIndex(where: { $0.isSameMessage(as: message) }) {
            messages[index] = message
            messageVersions.increase([message.listID])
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
