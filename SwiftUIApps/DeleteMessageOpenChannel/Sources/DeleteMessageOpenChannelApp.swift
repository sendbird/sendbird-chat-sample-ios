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

struct DeleteMessageSampleView: View {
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

    /// Every participant, including the current user, receives `channel(_:messageWasDeleted:)`,
    /// which removes the message from `OpenChannelModel`.
    private func delete(_ message: BaseMessage, in model: OpenChannelModel) async {
        do {
            try await model.channel.deleteMessage(message)
        } catch {
            model.error = error
        }
    }
}

struct DeleteForEveryoneMenuItem: View {
    let message: BaseMessage
    let onDelete: ((message: BaseMessage, model: OpenChannelModel)) -> Void
    @Environment(\.messageRevision) private var revision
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
            do {
                try await Task.sleep(for: .seconds(8))
                isVisible = false
            } catch {
                // A newer deletion restarted the timer, or the view disappeared: the state stays as it is.
            }
        }
        .onAppear { events.start(channelURL: channelURL) }
        .onDisappear { events.stop() }
    }
}

/// The SDK calls delegates on the main queue by default. `setCompletionHandlerDelegateQueue(_:)` with another queue breaks `@MainActor`.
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
