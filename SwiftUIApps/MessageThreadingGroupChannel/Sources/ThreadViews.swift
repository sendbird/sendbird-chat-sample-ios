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
    let item: MessageItem
    @Environment(ThreadRouter.self) private var router: ThreadRouter?

    var body: some View {
        let message = item.message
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
    let item: MessageItem
    @Environment(ThreadRouter.self) private var router: ThreadRouter?

    var body: some View {
        let message = item.message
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
    private(set) var isParentDeleted = false
    private(set) var loadFailed = false
    var error: (any Error)?

    /// The SDK updates messages in place, so each message has a version that increases when it changes.
    private var versions = Versions()

    var items: [MessageItem] {
        ([parent] + replies).map { MessageItem(message: $0, version: versions[$0.listID]) }
    }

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
                self.increaseVersion(of: message)
            } else {
                self.upsert(message)
            }
        }
        events.onDelete = { [weak self] messageId in
            guard let self else { return }
            if messageId == self.parent.messageId {
                self.isParentDeleted = true
            } else {
                self.replies.removeAll { $0.messageId == messageId }
            }
        }
        events.onThreadInfoUpdate = { [weak self] event in
            guard let self else { return }
            _ = self.parent.apply(event)
            self.increaseVersion(of: self.parent)
        }
        // No delegate event reports the replies sent while disconnected, so they are loaded again.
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

    func load() async {
        guard isParentDeleted == false else { return }
        let params = ThreadedMessageListParams()
        params.previousResultSize = 100
        params.nextResultSize = 0
        do {
            let (parent, loadedReplies) = try await parent.getThreadedMessages(timestamp: .max, params: params)
            self.parent = parent
            increaseVersion(of: parent)
            // Keeps the unsent replies, and those that arrived or were sent while loading.
            let newestLoaded = loadedReplies.map(\.createdAt).max() ?? 0
            let kept = replies.filter { reply in
                (reply.sendingStatus != .succeeded || reply.createdAt > newestLoaded)
                    && loadedReplies.contains { $0.messageId == reply.messageId && reply.messageId > 0 } == false
            }
            replies = (loadedReplies + kept).sorted { $0.createdAt < $1.createdAt }
            loadFailed = false
        } catch {
            loadFailed = true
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
            increaseVersion(of: reply)
        } else {
            replies.append(reply)
        }
    }

    private func increaseVersion(of message: BaseMessage) {
        versions.increase([message.listID])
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
        guard channel.channelURL == channelURL,
              message.parentMessageId == parentMessageId || message.messageId == parentMessageId else { return }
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
        MessageListView(items: model.items, hasPrevious: false, loadPrevious: { }) { item in
            if item.id == model.parent.listID {
                VStack(alignment: .leading, spacing: 8) {
                    if model.isParentDeleted {
                        Text("This message was deleted.")
                            .foregroundStyle(.secondary)
                            .accessibilityIdentifier("thread.parentDeleted")
                    } else {
                        MessageRow(item: item)
                    }
                    if model.loadFailed {
                        HStack {
                            Text("Couldn't load the replies.")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            Button("Retry") { Task { await model.load() } }
                                .font(.caption.bold())
                                .buttonStyle(.borderless)
                                .accessibilityIdentifier("thread.retry")
                        }
                        .padding(.vertical, 4)
                    } else {
                        Text(replyCountText)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .padding(.vertical, 4)
                            .accessibilityIdentifier("thread.replyCount")
                    }
                    Divider()
                }
            } else {
                MessageRow(item: item)
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if model.isParentDeleted {
                Text("You can't reply because the message was deleted.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity)
                    .padding()
                    .background(.bar)
                    .accessibilityIdentifier("thread.replyDisabled")
            } else {
                MessageInputBar(placeholder: "Reply in thread", onSendText: model.sendReply)
            }
        }
        .messageAccessory { _ in EmptyView() }
        .navigationTitle("Thread")
        .navigationBarTitleDisplayMode(.inline)
        .task { await model.start() }
        .errorAlert($model.error)
    }

    private var replyCountText: String {
        let count = model.parent.threadInfo.replyCount
        return count == 1 ? "1 reply" : "\(count) replies"
    }
}

// MARK: - Async wrappers
// Async wrappers of the SDK's completion handler methods, written for this sample. The SDK doesn't have these methods.

@MainActor
extension GroupChannel {
    /// `onPending` receives the pending message right away, and the failed message if sending fails.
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
