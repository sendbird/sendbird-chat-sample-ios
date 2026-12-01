//
//  MessageThreadingOpenChannelApp.swift
//  MessageThreadingOpenChannelSwiftUI
//
//  Replies to messages in threads: a reply is a message sent with `parentMessageId`.
//  The thread screen loads the replies of a parent message with `getThreadedMessages(timestamp:params:)`.
//  Open channels don't receive `channel(_:didUpdateThreadInfo:)` (group channels do), so when a reply
//  arrives or the thread closes, the channel screen fetches the parent message again with
//  `BaseMessage.getMessage(params:)` and `includeThreadInfo` to show its reply count.
//

import SwiftUI
import SwiftUICommonModule
@preconcurrency import SendbirdChatSDK

@main
struct MessageThreadingOpenChannelApp: App {
    init() {
        SampleEnvironment.initializeSendbirdChat()
    }

    var body: some Scene {
        WindowGroup {
            OpenChannelSampleView(title: "Message Threading") { channel in
                ThreadingChannelView(channel: channel)
            }
        }
    }
}

/// The views in the channel screen pass its model, which the thread screen uses to send replies.
struct OpenThread: Identifiable {
    let parent: BaseMessage
    let channelModel: OpenChannelModel
    var id: Int64 { parent.messageId }
}

struct ThreadingChannelView: View {
    @State private var replyCounts: ReplyCounts
    @State private var openThread: OpenThread?

    init(channel: OpenChannel) {
        _replyCounts = State(initialValue: ReplyCounts(channel: channel))
    }

    var body: some View {
        OpenChannelView(channel: replyCounts.channel)
            .messageMenuItems { item in
                ReplyInThreadMenuItem(message: item.message) { openThread = $0 }
            }
            .messageAccessory { item in
                ThreadSummaryView(item: item) { openThread = $0 }
            }
            .environment(replyCounts)
            .sheet(item: $openThread) { thread in
                ThreadView(parent: thread.parent, channelModel: thread.channelModel)
                    // The SDK doesn't report replies sent from this device back to it.
                    .onDisappear {
                        Task { await replyCounts.refresh(parentId: thread.parent.messageId) }
                    }
            }
            .onAppear { replyCounts.start() }
            .errorAlert($replyCounts.error)
    }
}

/// The reply counts fetched after the channel screen loaded its messages, by parent message ID.
/// It fetches the parent message again when another participant replies.
@MainActor
@Observable
final class ReplyCounts {
    let channel: OpenChannel
    var error: (any Error)?
    private var threadInfos: [Int64: ThreadInfo] = [:]

    @ObservationIgnored private let events = ReplyEvents()
    @ObservationIgnored private let identifier = UUID().uuidString

    init(channel: OpenChannel) {
        self.channel = channel
        events.channelURL = channel.channelURL
        events.onReply = { [weak self] parentId in
            Task { await self?.refresh(parentId: parentId) }
        }
    }

    isolated deinit {
        SendbirdChat.removeChannelDelegate(forIdentifier: identifier)
    }

    func start() {
        SendbirdChat.addChannelDelegate(events, identifier: identifier)
    }

    /// The loaded message wins when it has a newer reply, for example after the channel screen reloads on reconnection.
    func replyCount(of message: BaseMessage) -> Int {
        guard let fetched = threadInfos[message.messageId],
              fetched.lastRepliedAt >= message.threadInfo.lastRepliedAt else {
            return message.threadInfo.replyCount
        }
        return fetched.replyCount
    }

    func refresh(parentId: Int64) async {
        let params = MessageRetrievalParams(channelURL: channel.channelURL, channelType: .open, messageId: parentId) {
            $0.includeThreadInfo = true
        }
        do {
            let threadInfo = try await BaseMessage.getMessage(params: params).threadInfo
            // Requests can finish out of order, so a response with an older last reply doesn't replace a newer one.
            if let stored = threadInfos[parentId], stored.lastRepliedAt > threadInfo.lastRepliedAt { return }
            threadInfos[parentId] = threadInfo
        } catch {
            self.error = error
        }
    }
}

/// The SDK calls delegates on the main queue by default.
@MainActor
final class ReplyEvents: NSObject, @preconcurrency OpenChannelDelegate {
    var channelURL = ""
    var onReply: (_ parentId: Int64) -> Void = { _ in }

    func channel(_ channel: BaseChannel, didReceive message: BaseMessage) {
        guard channel.channelURL == channelURL, message.parentMessageId != 0 else { return }
        onReply(message.parentMessageId)
    }
}

/// Replies have no threads of their own.
struct ReplyInThreadMenuItem: View {
    let message: BaseMessage
    let onOpen: (OpenThread) -> Void
    @Environment(OpenChannelModel.self) private var model

    var body: some View {
        if message.parentMessageId == 0, message.sendingStatus == .succeeded, message is UserMessage || message is FileMessage {
            Button("Reply in Thread", systemImage: "arrowshape.turn.up.left") {
                onOpen(OpenThread(parent: message, channelModel: model))
            }
        }
    }
}

struct ThreadSummaryView: View {
    let item: MessageItem
    let onOpen: (OpenThread) -> Void
    @Environment(OpenChannelModel.self) private var model
    @Environment(ReplyCounts.self) private var replyCounts

    var body: some View {
        let message = item.message
        if message.parentMessageId != 0 {
            let parentText = message.parentMessage?.message ?? ""
            Label("Reply to: \(parentText)", systemImage: "arrow.turn.down.right")
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .accessibilityIdentifier("thread.parent.\(parentText)")
        } else if replyCounts.replyCount(of: message) > 0 {
            let count = replyCounts.replyCount(of: message)
            Button(count == 1 ? "1 reply" : "\(count) replies") {
                onOpen(OpenThread(parent: message, channelModel: model))
            }
            .font(.caption.bold())
            .accessibilityIdentifier("thread.replies.\(message.message)")
        }
    }
}

// MARK: - Thread screen

struct ThreadView: View {
    @State private var thread: ThreadModel
    @Environment(\.dismiss) private var dismiss

    init(parent: BaseMessage, channelModel: OpenChannelModel) {
        _thread = State(initialValue: ThreadModel(parent: parent, channelModel: channelModel))
    }

    var body: some View {
        NavigationStack {
            MessageListView(items: thread.items, hasPrevious: false, loadPrevious: { }) { item in
                MessageRow(item: item)
            }
            .safeAreaInset(edge: .top, spacing: 0) {
                VStack(alignment: .leading, spacing: 8) {
                    if thread.isParentDeleted {
                        Text("This message was deleted.")
                            .foregroundStyle(.secondary)
                            .accessibilityIdentifier("thread.parentDeleted")
                    } else {
                        MessageRow(item: MessageItem(message: thread.parent))
                    }
                    if thread.loadFailed {
                        HStack {
                            Text("Couldn't load the replies.")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            Button("Retry") { Task { await thread.load() } }
                                .font(.caption.bold())
                                .accessibilityIdentifier("thread.retry")
                        }
                    } else {
                        Text(thread.replyCount == 1 ? "1 reply" : "\(thread.replyCount) replies")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .accessibilityIdentifier("thread.replyCount")
                    }
                }
                .padding()
                .background(.bar)
            }
            .safeAreaInset(edge: .bottom, spacing: 0) {
                if thread.isParentDeleted {
                    Text("You can't reply because the message was deleted.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity)
                        .padding()
                        .background(.bar)
                        .accessibilityIdentifier("thread.replyDisabled")
                } else {
                    MessageInputBar(placeholder: "Reply", onSendText: thread.sendReply)
                }
            }
            .navigationTitle("Thread")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                        .accessibilityIdentifier("sheet.done")
                }
            }
            .task { await thread.start() }
            .errorAlert($thread.error)
        }
    }
}

@MainActor
@Observable
final class ThreadModel {
    private(set) var parent: BaseMessage
    private(set) var replies: [BaseMessage] = []
    private(set) var isParentDeleted = false
    private(set) var loadFailed = false
    var error: (any Error)?

    /// The replies older than the loaded ones. The parent's `threadInfo.replyCount` is the total of the thread.
    private var unloadedReplyCount: Int

    var replyCount: Int {
        unloadedReplyCount + replies.count
    }

    /// Received replies replace their loaded copies, so each item's message object identifies its content.
    var items: [MessageItem] {
        replies.map { MessageItem(message: $0) }
    }

    @ObservationIgnored private let channelModel: OpenChannelModel
    @ObservationIgnored private let events = ThreadEvents()
    @ObservationIgnored private let identifier = UUID().uuidString

    init(parent: BaseMessage, channelModel: OpenChannelModel) {
        self.parent = parent
        self.unloadedReplyCount = parent.threadInfo.replyCount
        self.channelModel = channelModel
        events.channelURL = channelModel.channel.channelURL
        events.parentMessageId = parent.messageId
        events.onReceive = { [weak self] reply in self?.append(reply) }
        events.onUpdate = { [weak self] message in
            guard let self else { return }
            if message.messageId == self.parent.messageId {
                self.parent = message
            } else if let index = replies.firstIndex(where: { $0.messageId == message.messageId }) {
                replies[index] = message
            }
        }
        events.onDelete = { [weak self] messageId in
            guard let self else { return }
            if messageId == self.parent.messageId {
                isParentDeleted = true
            } else {
                replies.removeAll { $0.messageId == messageId }
            }
        }
        events.onReconnect = { [weak self] in Task { await self?.load() } }
    }

    isolated deinit {
        SendbirdChat.removeChannelDelegate(forIdentifier: identifier)
        SendbirdChat.removeConnectionDelegate(forIdentifier: identifier)
    }

    func start() async {
        SendbirdChat.addChannelDelegate(events, identifier: identifier)
        SendbirdChat.addConnectionDelegate(events, identifier: identifier)
        await load()
    }

    /// Loads the latest 100. For longer threads, load older replies with the oldest reply's `createdAt` as the timestamp.
    func load() async {
        guard isParentDeleted == false else { return }
        let params = ThreadedMessageListParams()
        params.previousResultSize = 100
        params.nextResultSize = 0
        params.isInclusive = true
        do {
            let (parent, loaded) = try await parent.getThreadedMessages(timestamp: .max, params: params)
            self.parent = parent
            unloadedReplyCount = max(parent.threadInfo.replyCount - loaded.count, 0)
            // Keeps the replies that arrived or were sent while loading.
            let newestLoaded = loaded.map(\.createdAt).max() ?? 0
            let newer = replies.filter { reply in
                reply.createdAt > newestLoaded && loaded.contains { $0.messageId == reply.messageId } == false
            }
            replies = (loaded + newer).sorted { $0.createdAt < $1.createdAt }
            loadFailed = false
        } catch {
            loadFailed = true
            self.error = error
        }
    }

    /// Sends the reply with the channel screen's model, which shows it in the channel screen too.
    /// The SDK doesn't report it back through `channel(_:didReceive:)` on this device, so it is appended here.
    func sendReply(_ text: String) async {
        let params = UserMessageCreateParams(message: text)
        params.parentMessageId = parent.messageId
        do {
            append(try await channelModel.sendUserMessage(params: params))
        } catch {
            self.error = error
        }
    }

    private func append(_ reply: BaseMessage) {
        guard replies.contains(where: { $0.messageId == reply.messageId }) == false else { return }
        replies.append(reply)
    }
}

/// The SDK calls delegates on the main queue by default.
@MainActor
final class ThreadEvents: NSObject, @preconcurrency OpenChannelDelegate, @preconcurrency ConnectionDelegate {
    var channelURL = ""
    var parentMessageId: Int64 = 0
    var onReceive: (BaseMessage) -> Void = { _ in }
    var onUpdate: (BaseMessage) -> Void = { _ in }
    var onDelete: (Int64) -> Void = { _ in }
    var onReconnect: () -> Void = { }

    func channel(_ channel: BaseChannel, didReceive message: BaseMessage) {
        guard channel.channelURL == channelURL, message.parentMessageId == parentMessageId else { return }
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

    /// No delegate event reports the replies sent while disconnected, so the thread loads them again.
    func didSucceedReconnection() {
        onReconnect()
    }
}

// MARK: - Async wrappers
// Async wrappers of the SDK's completion handler methods, written for this sample. The SDK doesn't have these methods.

@MainActor
extension BaseMessage {
    static func getMessage(params: MessageRetrievalParams) async throws -> BaseMessage {
        try await withSendbirdResult { completion in
            getMessage(params: params, completionHandler: completion)
        }
    }
}
