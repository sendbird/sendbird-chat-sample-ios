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
            MessageThreadingSampleView()
        }
    }
}

struct OpenThread: Identifiable {
    let parent: BaseMessage
    let channelModel: OpenChannelModel
    var id: Int64 { parent.messageId }
}

struct MessageThreadingSampleView: View {
    @State private var openThread: OpenThread?
    @State private var replyCounts = ReplyCounts()

    var body: some View {
        OpenChannelSampleView(title: "Message Threading")
            .messageMenuItems { message in
                ReplyInThreadMenuItem(message: message) { openThread = $0 }
            }
            .messageAccessory { message in
                ThreadSummaryView(message: message) { openThread = $0 }
            }
            .openChannelHeader { _ in
                ReplyCountUpdater()
            }
            .environment(replyCounts)
            .sheet(item: $openThread) { thread in
                ThreadView(parent: thread.parent, channel: thread.channelModel.channel, onReplySent: thread.channelModel.add)
                    // The SDK doesn't report replies sent from this device back to it.
                    .onDisappear {
                        Task { await replyCounts.refresh(parentId: thread.parent.messageId, in: thread.channelModel) }
                    }
            }
    }
}

/// The reply counts fetched after the channel screen loaded its messages, by parent message ID.
@MainActor
@Observable
final class ReplyCounts {
    private var threadInfos: [Int64: ThreadInfo] = [:]

    /// The loaded message wins when it has a newer reply, for example after the channel screen reloads on reconnection.
    func replyCount(of message: BaseMessage) -> Int {
        guard let fetched = threadInfos[message.messageId],
              fetched.lastRepliedAt >= message.threadInfo.lastRepliedAt else {
            return message.threadInfo.replyCount
        }
        return fetched.replyCount
    }

    func refresh(parentId: Int64, in model: OpenChannelModel) async {
        let params = MessageRetrievalParams(channelURL: model.channel.channelURL, channelType: .open, messageId: parentId) {
            $0.includeThreadInfo = true
        }
        do {
            threadInfos[parentId] = try await BaseMessage.getMessage(params: params).threadInfo
        } catch {
            model.error = error
        }
    }
}

/// Replies have no threads of their own.
struct ReplyInThreadMenuItem: View {
    let message: BaseMessage
    let onOpen: (OpenThread) -> Void
    @Environment(\.messageRevision) private var revision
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
    let message: BaseMessage
    let onOpen: (OpenThread) -> Void
    @Environment(\.messageRevision) private var revision
    @Environment(OpenChannelModel.self) private var model
    @Environment(ReplyCounts.self) private var replyCounts

    var body: some View {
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

/// Shows nothing; it lives in the channel screen's header to share its lifetime.
struct ReplyCountUpdater: View {
    @Environment(OpenChannelModel.self) private var model
    @Environment(ReplyCounts.self) private var replyCounts
    @State private var events = ReplyEvents()

    var body: some View {
        Color.clear
            .frame(height: 0)
            .onAppear {
                events.onReply = { [model, replyCounts] parentId in
                    Task { await replyCounts.refresh(parentId: parentId, in: model) }
                }
                events.start(channelURL: model.channel.channelURL)
            }
            .onDisappear { events.stop() }
    }
}

@MainActor
final class ReplyEvents: NSObject, @preconcurrency OpenChannelDelegate {
    var onReply: (_ parentId: Int64) -> Void = { _ in }
    private var channelURL = ""
    private let identifier = UUID().uuidString

    func start(channelURL: String) {
        self.channelURL = channelURL
        SendbirdChat.addChannelDelegate(self, identifier: identifier)
    }

    func stop() {
        SendbirdChat.removeChannelDelegate(forIdentifier: identifier)
    }

    func channel(_ channel: BaseChannel, didReceive message: BaseMessage) {
        guard channel.channelURL == channelURL, message.parentMessageId != 0 else { return }
        onReply(message.parentMessageId)
    }
}

// MARK: - Thread screen

struct ThreadView: View {
    @State private var thread: ThreadModel
    @Environment(\.dismiss) private var dismiss

    init(parent: BaseMessage, channel: OpenChannel, onReplySent: @escaping (BaseMessage) -> Void) {
        _thread = State(initialValue: ThreadModel(parent: parent, channel: channel, onReplySent: onReplySent))
    }

    var body: some View {
        NavigationStack {
            MessageListView(messages: thread.replies, revision: thread.revision, hasPrevious: false, loadPrevious: { }) { reply in
                MessageRow(message: reply)
            }
            .safeAreaInset(edge: .top, spacing: 0) {
                VStack(alignment: .leading, spacing: 8) {
                    MessageRow(message: thread.parent)
                    Text(thread.replies.count == 1 ? "1 reply" : "\(thread.replies.count) replies")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .accessibilityIdentifier("thread.replyCount")
                }
                .padding()
                .background(.bar)
            }
            .safeAreaInset(edge: .bottom, spacing: 0) {
                ReplyInputBar(onSend: thread.sendReply)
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
            .onDisappear { thread.stop() }
            .errorAlert($thread.error)
        }
    }
}

struct ReplyInputBar: View {
    let onSend: (String) async -> Void
    @State private var text = ""

    var body: some View {
        HStack(spacing: 8) {
            TextField("Reply", text: $text, axis: .vertical)
                .lineLimit(1...5)
                .textFieldStyle(.roundedBorder)
                .accessibilityIdentifier("thread.replyInput")
            Button("Send Reply", systemImage: "arrow.up.circle.fill") {
                let reply = text.trimmingCharacters(in: .whitespacesAndNewlines)
                text = ""
                Task { await onSend(reply) }
            }
            .labelStyle(.iconOnly)
            .font(.title2)
            .disabled(text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            .accessibilityIdentifier("thread.send")
        }
        .padding(.horizontal)
        .padding(.vertical, 8)
        .background(.bar)
    }
}

@MainActor
@Observable
final class ThreadModel: NSObject, @preconcurrency OpenChannelDelegate, @preconcurrency ConnectionDelegate {
    let parent: BaseMessage
    let channel: OpenChannel
    private(set) var replies: [BaseMessage] = [] {
        didSet { revision += 1 }
    }
    private(set) var revision = 0
    var error: Error?
    @ObservationIgnored private let identifier = UUID().uuidString
    @ObservationIgnored private let onReplySent: (BaseMessage) -> Void

    init(parent: BaseMessage, channel: OpenChannel, onReplySent: @escaping (BaseMessage) -> Void) {
        self.parent = parent
        self.channel = channel
        self.onReplySent = onReplySent
    }

    func start() async {
        SendbirdChat.addChannelDelegate(self, identifier: identifier)
        SendbirdChat.addConnectionDelegate(self, identifier: identifier)
        await load()
    }

    func stop() {
        SendbirdChat.removeChannelDelegate(forIdentifier: identifier)
        SendbirdChat.removeConnectionDelegate(forIdentifier: identifier)
    }

    /// Loads the latest 100. For longer threads, load older replies with the oldest reply's `createdAt` as the timestamp.
    private func load() async {
        let params = ThreadedMessageListParams()
        params.previousResultSize = 100
        params.nextResultSize = 0
        params.isInclusive = true
        do {
            let loaded = try await parent.getThreadedMessages(timestamp: .max, params: params)
            // Keeps the replies that arrived or were sent while loading.
            let newestLoaded = loaded.map(\.createdAt).max() ?? 0
            let newer = replies.filter { reply in
                reply.createdAt > newestLoaded && loaded.contains { $0.messageId == reply.messageId } == false
            }
            replies = (loaded + newer).sorted { $0.createdAt < $1.createdAt }
        } catch {
            self.error = error
        }
    }

    /// No delegate event reports the replies sent while disconnected, so they are loaded again.
    func didSucceedReconnection() {
        Task { await load() }
    }

    /// The SDK doesn't report it back through `channel(_:didReceive:)` on this device, so it is appended here.
    func sendReply(_ text: String) async {
        let params = UserMessageCreateParams(message: text)
        params.parentMessageId = parent.messageId
        do {
            let reply = try await channel.sendUserMessage(params: params)
            append(reply)
            onReplySent(reply)
        } catch {
            self.error = error
        }
    }

    func channel(_ channel: BaseChannel, didReceive message: BaseMessage) {
        guard channel.channelURL == self.channel.channelURL, message.parentMessageId == parent.messageId else { return }
        append(message)
    }

    func channel(_ channel: BaseChannel, didUpdate message: BaseMessage) {
        guard channel.channelURL == self.channel.channelURL,
              let index = replies.firstIndex(where: { $0.messageId == message.messageId }) else { return }
        replies[index] = message
    }

    func channel(_ channel: BaseChannel, messageWasDeleted messageId: Int64) {
        guard channel.channelURL == self.channel.channelURL else { return }
        replies.removeAll { $0.messageId == messageId }
    }

    private func append(_ reply: BaseMessage) {
        guard replies.contains(where: { $0.messageId == reply.messageId }) == false else { return }
        replies.append(reply)
    }
}

// MARK: - Async wrappers

@MainActor
extension BaseMessage {
    func getThreadedMessages(timestamp: Int64, params: ThreadedMessageListParams) async throws -> [BaseMessage] {
        try await withCheckedThrowingContinuation { continuation in
            getThreadedMessages(timestamp: timestamp, params: params) { _, replies, error in
                if let error {
                    continuation.resume(throwing: error)
                } else {
                    // The SDK calls back on the main queue, where the replies are used.
                    nonisolated(unsafe) let replies = replies ?? []
                    continuation.resume(returning: replies)
                }
            }
        }
    }

    static func getMessage(params: MessageRetrievalParams) async throws -> BaseMessage {
        try await withSendbirdResult { completion in
            getMessage(params: params, completionHandler: completion)
        }
    }
}

@MainActor
extension BaseChannel {
    func sendUserMessage(params: UserMessageCreateParams) async throws -> UserMessage {
        try await withSendbirdResult { completion in
            sendUserMessage(params: params, completionHandler: completion)
        }
    }
}
