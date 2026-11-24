//
//  ThreadViews.swift
//  MessageThreadingGroupChannelSwiftUI
//

import SwiftUI
import SwiftUICommonModule
@preconcurrency import SendbirdChatSDK

// MARK: - Channel screen

/// The channel screen. It lists only top-level messages and pushes the thread of a message when asked to.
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

/// Opens the thread of a message from the rows of the channel screen.
@MainActor
@Observable
final class ThreadRouter {
    /// The parent message of the open thread.
    var parentMessage: BaseMessage?

    /// Top-level messages only, each with its thread info (the reply count, the last reply time and the users who replied most).
    nonisolated static func channelMessageListParams() -> MessageListParams {
        let params = GroupChannelModel.defaultParams()
        params.replyType = .none
        params.includeThreadInfo = true
        params.includeParentMessageInfo = false
        return params
    }
}

/// The number of replies of a message, with the users who replied. Tapping it opens the thread.
struct ThreadSummaryButton: View {
    let message: BaseMessage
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

/// Reply in Thread in the context menu of a top-level message.
struct ReplyInThreadMenuItem: View {
    let message: BaseMessage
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

/// The replies of a message in its thread.
///
/// `BaseMessage.getThreadedMessages(timestamp:params:completionHandler:)` loads the replies,
/// and a reply is a message sent with `parentMessageId`.
@MainActor
@Observable
final class ThreadModel {
    let channel: GroupChannel
    private(set) var parent: BaseMessage
    /// The replies, oldest first.
    private(set) var replies: [BaseMessage] = []
    /// Increases on every change. The SDK updates messages in place, so the rows read it to redraw.
    private(set) var revision = 0
    var error: Error?

    @ObservationIgnored private let events = ThreadEvents()
    private var identifier: String { "ThreadModel.\(parent.messageId)" }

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
    }

    /// Starts receiving new replies, then loads the latest 100 replies.
    func start() async {
        SendbirdChat.addChannelDelegate(events, identifier: identifier)
        let params = ThreadedMessageListParams()
        params.previousResultSize = 100
        params.nextResultSize = 0
        do {
            let (parent, loadedReplies) = try await parent.getThreadedMessages(timestamp: .max, params: params)
            self.parent = parent
            // Keeps the replies that arrived or were sent while loading.
            let newer = replies.filter { reply in
                loadedReplies.contains { $0.messageId == reply.messageId && reply.messageId > 0 } == false
            }
            replies = (loadedReplies + newer).sorted { $0.createdAt < $1.createdAt }
            revision += 1
        } catch {
            self.error = error
        }
    }

    /// Stops receiving replies.
    func stop() {
        SendbirdChat.removeChannelDelegate(forIdentifier: identifier)
    }

    /// Sends a reply to the parent message. It shows as pending until the server accepts it, or as failed.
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

    /// Adds a reply, or replaces it when it is already listed, for example a pending one that succeeded.
    private func upsert(_ reply: BaseMessage) {
        if let index = replies.firstIndex(where: { $0.requestId.isEmpty == false && $0.requestId == reply.requestId || $0.messageId == reply.messageId && reply.messageId > 0 }) {
            replies[index] = reply
        } else {
            replies.append(reply)
        }
        revision += 1
    }
}

/// Receives the replies of one thread on the main queue, where the SDK calls delegates by default.
@MainActor
final class ThreadEvents: NSObject, @preconcurrency GroupChannelDelegate {
    var channelURL = ""
    var parentMessageId: Int64 = 0
    var onReceive: (BaseMessage) -> Void = { _ in }
    var onUpdate: (BaseMessage) -> Void = { _ in }
    var onDelete: (Int64) -> Void = { _ in }
    var onThreadInfoUpdate: (ThreadInfoUpdateEvent) -> Void = { _ in }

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
}

/// The parent message on top, then its replies, and an input that sends replies.
struct ThreadView: View {
    @State private var model: ThreadModel

    init(channel: GroupChannel, parent: BaseMessage) {
        _model = State(initialValue: ThreadModel(channel: channel, parent: parent))
    }

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 8) {
                MessageRow(message: model.parent)
                    .id(model.revision)
                Text(replyCountText)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .padding(.vertical, 4)
                    .accessibilityIdentifier("thread.replyCount")
                Divider()
                ForEach(model.replies, id: \.listID) { reply in
                    MessageRow(message: reply)
                        .id("\(reply.listID)-\(model.revision)")
                }
            }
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
    /// Loads the replies of this message around `timestamp`, and the latest state of this message.
    func getThreadedMessages(timestamp: Int64, params: ThreadedMessageListParams) async throws -> (parent: BaseMessage, replies: [BaseMessage]) {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<SDKObject<(BaseMessage, [BaseMessage])>, Error>) in
            getThreadedMessages(timestamp: timestamp, params: params) { parent, replies, error in
                if let error {
                    continuation.resume(throwing: error)
                } else {
                    continuation.resume(returning: SDKObject(value: (parent ?? self, replies ?? [])))
                }
            }
        }.value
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

/// Carries SDK objects, which are not `Sendable`, across a continuation. The SDK calls back on the main queue by default.
private struct SDKObject<Value>: @unchecked Sendable {
    let value: Value
}
