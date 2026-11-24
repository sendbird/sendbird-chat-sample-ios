//
//  UpdateMessageOpenChannelApp.swift
//  UpdateMessageOpenChannelSwiftUI
//
//  Updates the text of a sent message with `updateUserMessage(messageId:params:)`.
//  Every participant receives the updated message with `channel(_:didUpdate:)`,
//  and `updatedAt` tells when the message was last changed.
//

import SwiftUI
import SwiftUICommonModule
@preconcurrency import SendbirdChatSDK

@main
struct UpdateMessageOpenChannelApp: App {
    init() {
        SampleEnvironment.initializeSendbirdChat()
    }

    var body: some Scene {
        WindowGroup {
            UpdateMessageSampleView()
        }
    }
}

/// The open channel sample with an "Update Message" action and the update time under updated messages.
struct UpdateMessageSampleView: View {
    /// The message being updated, and the model of its channel screen.
    @State private var updating: (message: UserMessage, model: OpenChannelModel)?

    var body: some View {
        OpenChannelSampleView(title: "Update Message")
            .messageMenuItems { message in
                UpdateMenuItem(message: message) { updating = $0 }
            }
            .messageAccessory { message in
                if message.updatedAt > 0 {
                    Text("Updated \(Date(timeIntervalSince1970: TimeInterval(message.updatedAt) / 1000), format: .dateTime.hour().minute().second())")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .accessibilityIdentifier("updatedAt.\(message.message)")
                }
            }
            .textPrompt(
                "Update Message",
                isPresented: Binding(get: { updating != nil }, set: { if $0 == false { updating = nil } }),
                initialText: updating?.message.message ?? ""
            ) { text in
                guard let updating else { return }
                Task { await update(updating.message, text: text, in: updating.model) }
            }
    }

    /// Updates the text of the message on the server. The channel screen shows the new text
    /// when `channel(_:didUpdate:)` arrives; `OpenChannelModel` applies it to the message list.
    private func update(_ message: UserMessage, text: String, in model: OpenChannelModel) async {
        let params = UserMessageUpdateParams(message: text)
        do {
            try await model.channel.updateUserMessage(messageId: message.messageId, params: params)
        } catch {
            model.error = error
        }
    }
}

/// The context menu item that starts updating one of the current user's sent text messages.
struct UpdateMenuItem: View {
    let message: BaseMessage
    let onUpdate: ((message: UserMessage, model: OpenChannelModel)) -> Void
    @Environment(OpenChannelModel.self) private var model

    var body: some View {
        if message.isMine, message.sendingStatus == .succeeded, let userMessage = message as? UserMessage {
            Button("Update Message", systemImage: "square.and.pencil") {
                onUpdate((userMessage, model))
            }
        }
    }
}
