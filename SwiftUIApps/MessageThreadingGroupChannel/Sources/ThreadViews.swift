//
//  ThreadViews.swift
//  MessageThreadingGroupChannelSwiftUI
//

import SwiftUI
import SwiftUICommonModule
@preconcurrency import SendbirdChatSDK

// MARK: - Channel screen

struct ThreadedChannelView: View {
    let channel: GroupChannel
    @State private var router = ThreadRouter()

    var body: some View {
        GroupChannelView(channel: channel, makeParams: ThreadRouter.channelMessageListParams)
            .environment(router)
            .navigationDestination(item: $router.parentMessage) { parent in
                ThreadView(channel: channel, parent: parent)
            }
    }
}

@MainActor
@Observable
final class ThreadRouter {
    var parentMessage: BaseMessage?

    nonisolated static func channelMessageListParams() -> MessageListParams {
        let params = GroupChannelModel.defaultParams()
        params.replyType = .none
        params.includeThreadInfo = true
        params.includeParentMessageInfo = false
        return params
    }
}

struct ThreadSummaryButton: View {
    let message: BaseMessage
    @Environment(\.messageRevision) private var revision
    @Environment(ThreadRouter.self) private var router: ThreadRouter?

    var body: some View {
        let threadInfo = message.threadInfo
        if threadInfo.replyCount > 0, let router {
            Button {
                router.parentMessage = message
            } label: {
                HStack(spacing: 4) {
                    ForEach(threadInfo.mostRepliedUsers.prefix(3), id: \.userId) { user in
                        AvatarView(user: user, size: 18)
                    }
                    Text(threadInfo.replyCount == 1 ? "1 reply" : "\(threadInfo.replyCount) replies")
                        .font(.caption.bold())
                    Image(systemName: "chevron.right")
                        .font(.caption2)
                }
            }
            .buttonStyle(.borderless)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(threadInfo.replyCount == 1 ? "1 reply" : "\(threadInfo.replyCount) replies")
            .accessibilityAddTraits(.isButton)
            .accessibilityIdentifier("thread.\(message.message)")
        }
    }
}

struct ReplyInThreadMenuItem: View {
    let message: BaseMessage
    @Environment(\.messageRevision) private var revision
    @Environment(ThreadRouter.self) private var router: ThreadRouter?

    var body: some View {
        if message.sendingStatus == .succeeded, message.parentMessageId == 0, let router {
            Button("Reply in Thread", systemImage: "bubble.left.and.bubble.right") {
                router.parentMessage = message
            }
        }
    }
}

// MARK: - Thread screen

/// Loads replies with `BaseMessage.getThreadedMessages(timestamp:params:completionHandler:)`; a reply is a message sent with `parentMessageId`.
@MainActor
@Observable
final class ThreadModel {
    let channel: GroupChannel
    private(set) var parent: BaseMessage
    private(set) var replies: [BaseMessage] = []
    /// Increases on every change. The rows receive it as `messageRevision`.
    private(set) var revision = 0
    var error: Error?

    @ObservationIgnored private let events = ThreadEvents()
    @ObservationIgnored private let identifier = UUID().uuidString

    init(channel: GroupChannel, parent: BaseMessage) {
        self.channel = channel
        self.parent = parent
        events.channelURL = channel.channelURL
        events.parentMessageId = parent.messageId
        events.onReceive = { [weak self] reply in self?.upsert(reply) }
        events.onUpdate = { [weak self] message in
            guard let self else { return }
            if message.messageId == self.parent.messageId {
                self.parent = message
                self.revision += 1
            } else {
                self.upsert(message)
            }
        }
        events.onDelete = { [weak self] messageId in
            self?.replies.removeAll { $0.messageId == messageId }
            self?.revision += 1
        }
        events.onThreadInfoUpdate = { [weak self] event in
            _ = self?.parent.apply(event)
            self?.revision += 1
        }
        // No delegate event reports the replies sent while disconnected, so they are loaded again.
        events.onReconnect = { [weak self] in Task { await self?.load() } }
    }

    func start() async {
        SendbirdChat.addChannelDelegate(events, identifier: identifier)
        SendbirdChat.addConnectionDelegate(events, identifier: identifier)
        await load()
    }

    func stop() {
        SendbirdChat.removeChannelDelegate(forIdentifier: identifier)
        SendbirdChat.removeConnectionDelegate(forIdentifier: identifier)
    }

    private func load() async {
        let params = ThreadedMessageListParams()
        params.previousResultSize = 100
        params.nextResultSize = 0
        do {
            let (parent, loadedReplies) = try await parent.getThreadedMessages(timestamp: .max, params: params)
            self.parent = parent
            // Keeps the unsent replies, and those that arrived or were sent while loading.
            let newestLoaded = loadedReplies.map(\.createdAt).max() ?? 0
            let kept = replies.filter { reply in
                (reply.sendingStatus != .succeeded || reply.createdAt > newestLoaded)
                    && loadedReplies.contains { $0.messageId == reply.messageId && reply.messageId > 0 } == false
            }
            replies = (loadedReplies + kept).sorted { $0.createdAt < $1.createdAt }
            revision += 1
        } catch {
            self.error = error
        }
    }

    func sendReply(_ text: String) async {
        let params = UserMessageCreateParams(message: text)
        params.parentMessageId = parent.messageId
        do {
            let reply = try await channel.sendUserMessage(params: params) { [weak self] pending in
                self?.upsert(pending)
            }
            upsert(reply)
        } catch {
            self.error = error
        }
    }

    /// Replaces the reply when it is already listed, for example a pending one that succeeded.
    private func upsert(_ reply: BaseMessage) {
        if let index = replies.firstIndex(where: { $0.requestId.isEmpty == false && $0.requestId == reply.requestId || $0.messageId == reply.messageId && reply.messageId > 0 }) {
            replies[index] = reply
        } else {
            replies.append(reply)
        }
        revision += 1
    }
}

/// The SDK calls delegates on the main queue by default.
@MainActor
final class ThreadEvents: NSObject, @preconcurrency GroupChannelDelegate, @preconcurrency ConnectionDelegate {
    var channelURL = ""
    var parentMessageId: Int64 = 0
    var onReceive: (BaseMessage) -> Void = { _ in }
    var onUpdate: (BaseMessage) -> Void = { _ in }
    var onDelete: (Int64) -> Void = { _ in }
    var onThreadInfoUpdate: (ThreadInfoUpdateEvent) -> Void = { _ in }
    var onReconnect: () -> Void = { }

    func channel(_ channel: BaseChannel, didReceive message: BaseMessage) {
        guard channel.channelURL == channelURL, message.parentMessageId == parentMessageId else { return }
        onReceive(message)
    }

    func channel(_ channel: BaseChannel, didUpdate message: BaseMessage) {
        guard channel.channelURL == channelURL, message.parentMessageId == parentMessageId else { return }
        onUpdate(message)
    }

    func channel(_ channel: BaseChannel, messageWasDeleted messageId: Int64) {
        guard channel.channelURL == channelURL else { return }
        onDelete(messageId)
    }

    func channel(_ channel: BaseChannel, didUpdateThreadInfo threadInfoUpdateEvent: ThreadInfoUpdateEvent) {
        guard threadInfoUpdateEvent.targetMessageId == parentMessageId else { return }
        onThreadInfoUpdate(threadInfoUpdateEvent)
    }

    func didSucceedReconnection() {
        onReconnect()
    }
}

struct ThreadView: View {
    @State private var model: ThreadModel

    init(channel: GroupChannel, parent: BaseMessage) {
        _model = State(initialValue: ThreadModel(channel: channel, parent: parent))
    }

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 8) {
                MessageRow(message: model.parent)
                Text(replyCountText)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .padding(.vertical, 4)
                    .accessibilityIdentifier("thread.replyCount")
                Divider()
                ForEach(model.replies, id: \.listID) { reply in
                    MessageRow(message: reply)
                }
            }
            .environment(\.messageRevision, model.revision)
            .padding()
        }
        .defaultScrollAnchor(.bottom)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            MessageInputBar(placeholder: "Reply in thread", onSendText: model.sendReply)
        }
        // The rows of the thread show no thread summary.
        .messageAccessory { _ in EmptyView() }
        .navigationTitle("Thread")
        .navigationBarTitleDisplayMode(.inline)
        .task { await model.start() }
        .onDisappear { model.stop() }
        .errorAlert($model.error)
    }

    private var replyCountText: String {
        let count = model.parent.threadInfo.replyCount
        return count == 1 ? "1 reply" : "\(count) replies"
    }
}

// MARK: - Async wrappers

@MainActor
extension BaseMessage {
    func getThreadedMessages(timestamp: Int64, params: ThreadedMessageListParams) async throws -> (parent: BaseMessage, replies: [BaseMessage]) {
        try await withCheckedThrowingContinuation { continuation in
            getThreadedMessages(timestamp: timestamp, params: params) { parent, replies, error in
                if let error {
                    continuation.resume(throwing: error)
                } else {
                    // The SDK calls back on the main queue, where the messages are used.
                    nonisolated(unsafe) let result = (parent: parent ?? self, replies: replies ?? [])
                    continuation.resume(returning: result)
                }
            }
        }
    }
}

@MainActor
extension GroupChannel {
    /// Sends a user message. `onPending` receives the pending message right away, and the failed message if sending fails.
    func sendUserMessage(params: UserMessageCreateParams, onPending: @escaping (UserMessage) -> Void) async throws -> UserMessage {
        try await withSendbirdResult { completion in
            let pending = sendUserMessage(params: params) { message, error in
                // On failure, the SDK passes the failed message with the error.
                if error != nil, let message { onPending(message) }
                completion(message, error)
            }
            onPending(pending)
        }
    }
}
