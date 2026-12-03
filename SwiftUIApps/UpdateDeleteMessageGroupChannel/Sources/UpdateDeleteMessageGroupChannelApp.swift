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
    @State private var moderation: OperatorModeration

    init(channel: GroupChannel) {
        _moderation = State(initialValue: OperatorModeration(channel: channel))
    }

    var body: some View {
        GroupChannelView(channel: moderation.channel)
            .messageMenuItems(OperatorMessageMenu())
            .environment(moderation)
            // The context menu closes when an item is chosen, so the edit prompt belongs to the channel screen.
            .textPrompt("Edit Message", item: $moderation.editingMessage, initialText: \.message) { message, text in
                Task { await moderation.update(message, text: text) }
            }
            .errorAlert($moderation.error)
    }
}

@MainActor
@Observable
final class OperatorModeration {
    let channel: GroupChannel
    var editingMessage: UserMessage?
    var error: (any Error)?

    init(channel: GroupChannel) {
        self.channel = channel
    }

    func update(_ message: UserMessage, text: String) async {
        do {
            try await channel.updateUserMessage(messageId: message.messageId, params: UserMessageUpdateParams(message: text))
        } catch {
            self.error = error
        }
    }

    func delete(_ message: BaseMessage) async {
        do {
            try await channel.deleteMessage(message)
        } catch {
            self.error = error
        }
    }
}

struct OperatorMessageMenu: ContentProvider {
    func makeBody(_ item: MessageItem) -> some View {
        OperatorMessageMenuItems(message: item.message)
    }
}

struct OperatorMessageMenuItems: View {
    let message: BaseMessage
    @Environment(GroupChannelModel.self) private var model
    @Environment(OperatorModeration.self) private var moderation

    var body: some View {
        if message.isMine == false, message is AdminMessage == false, model.channel.myRole == .operator {
            if let userMessage = message as? UserMessage {
                Button("Edit as Operator", systemImage: "pencil") { moderation.editingMessage = userMessage }
            }
            Button("Delete as Operator", systemImage: "trash", role: .destructive) { Task { await moderation.delete(message) } }
        }
    }
}
