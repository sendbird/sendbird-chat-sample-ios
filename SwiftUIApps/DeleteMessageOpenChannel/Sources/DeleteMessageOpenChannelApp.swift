//
//  DeleteMessageOpenChannelApp.swift
//  DeleteMessageOpenChannelSwiftUI
//
//  Deletes a sent message for every participant with `deleteMessage(_:)`, and listens to
//  `channel(_:messageWasDeleted:)` to learn when someone deletes a message of the channel.
//

import SwiftUI
import SwiftUICommonModule
@preconcurrency import SendbirdChatSDK

@main
struct DeleteMessageOpenChannelApp: App {
    init() {
        SampleEnvironment.initializeSendbirdChat()
    }

    var body: some Scene {
        WindowGroup {
            DeleteMessageSampleView()
        }
    }
}

/// The open channel sample with a confirmed delete action and a notice when a message is deleted.
struct DeleteMessageSampleView: View {
    /// The message waiting for the user to confirm its deletion, and its channel.
    @State private var pendingDeletion: (message: BaseMessage, model: OpenChannelModel)?

    var body: some View {
        OpenChannelSampleView(title: "Delete Message")
            .messageMenuItems { message in
                DeleteForEveryoneMenuItem(message: message) { pendingDeletion = $0 }
            }
            .openChannelHeader { channel in
                DeletionNotice(channelURL: channel.channelURL)
            }
            .confirmationDialog(
                "Delete this message for everyone?",
                isPresented: Binding(get: { pendingDeletion != nil }, set: { if $0 == false { pendingDeletion = nil } }),
                titleVisibility: .visible,
                presenting: pendingDeletion
            ) { deletion in
                Button("Delete for Everyone", role: .destructive) {
                    Task { await delete(deletion.message, in: deletion.model) }
                }
            }
    }

    /// Deletes the message on the server. Every participant, including the current user,
    /// then receives `channel(_:messageWasDeleted:)`, which removes the message from `OpenChannelModel`.
    private func delete(_ message: BaseMessage, in model: OpenChannelModel) async {
        do {
            try await model.channel.deleteMessage(message)
        } catch {
            model.error = error
        }
    }
}

/// The context menu item that asks to delete one of the current user's sent messages.
struct DeleteForEveryoneMenuItem: View {
    let message: BaseMessage
    let onDelete: ((message: BaseMessage, model: OpenChannelModel)) -> Void
    @Environment(OpenChannelModel.self) private var model

    var body: some View {
        // Only sent messages exist on the server. Failed ones are removed locally with Delete.
        if message.isMine, message.sendingStatus == .succeeded {
            Button("Delete for Everyone", systemImage: "trash.slash", role: .destructive) {
                onDelete((message, model))
            }
        }
    }
}

/// A notice shown for a few seconds above the message input when a message of the channel is deleted.
struct DeletionNotice: View {
    let channelURL: String
    @State private var events = MessageDeletionEvents()
    @State private var isVisible = false

    var body: some View {
        // The empty view keeps the stack in the hierarchy while the notice is hidden, so its delegate keeps listening.
        VStack(spacing: 0) {
            Color.clear.frame(height: 0)
            if isVisible {
                Label("A message was deleted", systemImage: "trash")
                    .font(.footnote)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(.thinMaterial, in: .capsule)
                    .padding(.bottom, 4)
                    .transition(.opacity)
                    .accessibilityIdentifier("deletionNotice")
            }
        }
        .animation(.default, value: isVisible)
        .task(id: events.deletionCount) {
            guard events.deletionCount > 0 else { return }
            isVisible = true
            try? await Task.sleep(for: .seconds(8))
            isVisible = false
        }
        .onAppear { events.start(channelURL: channelURL) }
        .onDisappear { events.stop() }
    }
}

/// Counts the messages deleted in one channel with `OpenChannelDelegate`.
@MainActor
@Observable
final class MessageDeletionEvents: NSObject, @preconcurrency OpenChannelDelegate {
    private(set) var deletionCount = 0
    @ObservationIgnored private var channelURL = ""
    @ObservationIgnored private let identifier = UUID().uuidString

    func start(channelURL: String) {
        self.channelURL = channelURL
        SendbirdChat.addChannelDelegate(self, identifier: identifier)
    }

    func stop() {
        SendbirdChat.removeChannelDelegate(forIdentifier: identifier)
    }

    func channel(_ channel: BaseChannel, messageWasDeleted messageId: Int64) {
        guard channel.channelURL == channelURL else { return }
        deletionCount += 1
    }
}
