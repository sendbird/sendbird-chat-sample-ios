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
    init() {
        SampleEnvironment.initializeSendbirdChat()
    }

    var body: some Scene {
        WindowGroup {
            GroupChannelSampleView(title: "Update and Delete Messages") { channel in
                ModeratedChannelView(channel: channel)
            }
        }
    }
}

struct ModeratedChannelView: View {
    let channel: GroupChannel
    @State private var editingMessage: UserMessage?
    @State private var error: (any Error)?

    var body: some View {
        GroupChannelView(channel: channel)
            .messageMenuItems { item in
                OperatorMessageMenuItems(
                    message: item.message,
                    onEdit: { editingMessage = $0 },
                    onDelete: { message in Task { await delete(message) } }
                )
            }
            // The context menu closes when an item is chosen, so the edit prompt belongs to the channel screen.
            .textPrompt(
                "Edit Message",
                isPresented: Binding(get: { editingMessage != nil }, set: { if $0 == false { editingMessage = nil } }),
                initialText: editingMessage?.message ?? ""
            ) { text in
                guard let message = editingMessage else { return }
                Task { await update(message, text: text) }
            }
            .errorAlert($error)
    }

    private func update(_ message: UserMessage, text: String) async {
        do {
            try await channel.updateUserMessage(messageId: message.messageId, params: UserMessageUpdateParams(message: text))
        } catch {
            self.error = error
        }
    }

    private func delete(_ message: BaseMessage) async {
        do {
            try await channel.deleteMessage(message)
        } catch {
            self.error = error
        }
    }
}

struct OperatorMessageMenuItems: View {
    let message: BaseMessage
    let onEdit: (UserMessage) -> Void
    let onDelete: (BaseMessage) -> Void
    @Environment(GroupChannelModel.self) private var model

    var body: some View {
        if message.isMine == false, message is AdminMessage == false, model.channel.myRole == .operator {
            if let userMessage = message as? UserMessage {
                Button("Edit as Operator", systemImage: "pencil") { onEdit(userMessage) }
            }
            Button("Delete as Operator", systemImage: "trash", role: .destructive) { onDelete(message) }
        }
    }
}
