//
//  MessageThreadingOpenChannelApp.swift
//  MessageThreadingOpenChannelSwiftUI
//
//  Replies to messages in threads: a reply is a message sent with `parentMessageId`.
//  The thread screen loads the replies of a parent message with `getThreadedMessages(timestamp:params:)`.
//  Open channels don't receive `channel(_:didUpdateThreadInfo:)` (group channels do), so the channel
//  screen reloads its messages, with their thread info, when a reply arrives.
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

/// A thread to show: its parent message and the model of the channel screen it comes from.
struct OpenThread {
    let parent: BaseMessage
    let channelModel: OpenChannelModel
}

/// The open channel sample with threads.
struct MessageThreadingSampleView: View {
    /// The thread shown in a sheet.
    @State private var openThread: OpenThread?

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
            .sheet(isPresented: Binding(get: { openThread != nil }, set: { if $0 == false { closeThread() } })) {
                if let openThread {
                    ThreadView(parent: openThread.parent, channel: openThread.channelModel.channel)
                }
            }
    }

    /// Closes the thread, then reloads the channel screen to show the replies sent from the thread.
    private func closeThread() {
        guard let model = openThread?.channelModel else { return }
        openThread = nil
        Task { await model.loadLatest() }
    }
}

/// The context menu item that opens the thread of a message. Replies have no threads of their own.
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

/// Under a reply, the message it replies to. Under a parent message, its reply count.
struct ThreadSummaryView: View {
    let message: BaseMessage
    let onOpen: (OpenThread) -> Void
    @Environment(OpenChannelModel.self) private var model

    var body: some View {
        if message.parentMessageId != 0 {
            let parentText = message.parentMessage?.message ?? ""
            Label("Reply to: \(parentText)", systemImage: "arrow.turn.down.right")
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .accessibilityIdentifier("thread.parent.\(parentText)")
        } else if message.threadInfo.replyCount > 0 {
            let count = message.threadInfo.replyCount
            Button(count == 1 ? "1 reply" : "\(count) replies") {
                onOpen(OpenThread(parent: message, channelModel: model))
            }
            .font(.caption.bold())
            .accessibilityIdentifier("thread.replies.\(message.message)")
        }
    }
}

/// Reloads the channel screen when a reply from another participant arrives, so the reply count of its parent
/// stays current. It shows nothing; it lives in the channel screen's header to share its lifetime.
struct ReplyCountUpdater: View {
    @Environment(OpenChannelModel.self) private var model
    @State private var events = ReplyEvents()

    var body: some View {
        Color.clear
            .frame(height: 0)
            .onAppear {
                events.onReply = { [model] in
                    Task { await model.loadLatest() }
                }
                events.start(channelURL: model.channel.channelURL)
            }
            .onDisappear { events.stop() }
    }
}

/// Receives the replies sent to one channel by other users or devices.
/// The SDK doesn't report messages sent from this device back to it.
@MainActor
final class ReplyEvents: NSObject, @preconcurrency OpenChannelDelegate {
    var onReply: () -> Void = { }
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
        onReply()
    }
}

// MARK: - Thread screen

/// The parent message, its replies, and an input to reply.
struct ThreadView: View {
    @State private var thread: ThreadModel
    @Environment(\.dismiss) private var dismiss

    init(parent: BaseMessage, channel: OpenChannel) {
        _thread = State(initialValue: ThreadModel(parent: parent, channel: channel))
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

/// A text field and a send button for replies.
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

/// Loads the replies of a parent message, sends replies, and receives the replies of other participants.
@MainActor
@Observable
final class ThreadModel: NSObject, @preconcurrency OpenChannelDelegate {
    let parent: BaseMessage
    let channel: OpenChannel
    /// The replies, oldest first.
    private(set) var replies: [BaseMessage] = [] {
        didSet { revision += 1 }
    }
    private(set) var revision = 0
    var error: Error?
    @ObservationIgnored private let identifier = UUID().uuidString

    init(parent: BaseMessage, channel: OpenChannel) {
        self.parent = parent
        self.channel = channel
    }

    /// Starts listening to new replies and loads the latest 100. Load older replies with the
    /// `createdAt` of the oldest one as the timestamp if a thread can be longer.
    func start() async {
        SendbirdChat.addChannelDelegate(self, identifier: identifier)
        let params = ThreadedMessageListParams()
        params.previousResultSize = 100
        params.nextResultSize = 0
        params.isInclusive = true
        do {
            replies = try await parent.getThreadedMessages(timestamp: .max, params: params)
        } catch {
            self.error = error
        }
    }

    func stop() {
        SendbirdChat.removeChannelDelegate(forIdentifier: identifier)
    }

    /// Sends a reply: a user message whose `parentMessageId` is the parent's ID.
    /// The SDK doesn't report it back through `channel(_:didReceive:)` on this device, so it is appended here.
    func sendReply(_ text: String) async {
        let params = UserMessageCreateParams(message: text)
        params.parentMessageId = parent.messageId
        do {
            let reply = try await channel.sendUserMessage(params: params)
            append(reply)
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
    /// Loads the replies of this parent message around a timestamp.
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
}

@MainActor
extension BaseChannel {
    /// Sends a user message and returns it once the server accepts it.
    func sendUserMessage(params: UserMessageCreateParams) async throws -> UserMessage {
        try await withSendbirdResult { completion in
            sendUserMessage(params: params, completionHandler: completion)
        }
    }
}
