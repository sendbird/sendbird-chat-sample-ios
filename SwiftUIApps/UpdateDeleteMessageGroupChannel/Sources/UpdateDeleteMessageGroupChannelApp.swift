//
//  UpdateDeleteMessageGroupChannelApp.swift
//  UpdateDeleteMessageGroupChannelSwiftUI
//
//  Update and delete messages in a group channel.
//
//  - The sender of a message updates it with `updateUserMessage(messageId:params:)` and deletes it with
//    `deleteMessage(_:)`. Long-press your message and choose Edit or Delete
//    (see `GroupChannelModel.update(_:text:)` and `GroupChannelModel.delete(_:)` in SwiftUICommonModule).
//  - An operator of the channel can update and delete any message of the channel with the same calls.
//    Long-press a message of another member and choose Edit as Operator or Delete as Operator.
//    Other members get an error if they try.
//
//  The other members see the change in real time: their `MessageCollection` calls its delegate with the
//  updated or deleted messages, and an edited message shows "Edited" next to its time.
//

import SwiftUI
import SwiftUICommonModule
@preconcurrency import SendbirdChatSDK

@main
struct UpdateDeleteMessageGroupChannelApp: App {
    @State private var moderation = MessageModeration()

    init() {
        SampleEnvironment.initializeSendbirdChat()
    }

    var body: some Scene {
        WindowGroup {
            GroupChannelSampleView(title: "Update and Delete Messages")
                .messageMenuItems { message in
                    OperatorMessageMenuItems(message: message)
                }
                // The context menu closes when an item is chosen, so the edit prompt lives at the root.
                .textPrompt("Edit Message", isPresented: $moderation.isEditing, initialText: moderation.editingMessage?.message ?? "") { text in
                    Task { await moderation.update(text: text) }
                }
                .errorAlert($moderation.error)
                .environment(moderation)
        }
    }
}

/// Updates and deletes the messages of other members as an operator.
@MainActor
@Observable
final class MessageModeration {
    /// The message being edited and its channel.
    private(set) var editingMessage: UserMessage?
    private var editingChannel: GroupChannel?
    var isEditing = false
    var error: Error?

    /// Asks for the new text of a message.
    func edit(_ message: UserMessage, in channel: GroupChannel) {
        editingMessage = message
        editingChannel = channel
        isEditing = true
    }

    /// Operators can update any message of the channel with the same API the sender uses.
    func update(text: String) async {
        guard let message = editingMessage, let channel = editingChannel else { return }
        do {
            try await channel.updateUserMessage(messageId: message.messageId, params: UserMessageUpdateParams(message: text))
        } catch {
            self.error = error
        }
    }

    /// Operators can delete any message of the channel with the same API the sender uses.
    func delete(_ message: BaseMessage, in channel: GroupChannel) async {
        do {
            try await channel.deleteMessage(message)
        } catch {
            self.error = error
        }
    }
}

/// Edit as Operator and Delete as Operator for the messages of other members.
struct OperatorMessageMenuItems: View {
    let message: BaseMessage
    @Environment(GroupChannelModel.self) private var model
    @Environment(MessageModeration.self) private var moderation

    var body: some View {
        if message.isMine == false, message is AdminMessage == false, model.channel.myRole == .operator {
            if let userMessage = message as? UserMessage {
                Button("Edit as Operator", systemImage: "pencil") {
                    moderation.edit(userMessage, in: model.channel)
                }
            }
            Button("Delete as Operator", systemImage: "trash", role: .destructive) {
                Task { await moderation.delete(message, in: model.channel) }
            }
        }
    }
}
