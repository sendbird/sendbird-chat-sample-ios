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
            OpenChannelSampleView(title: "Update Message") { channel in
                UpdateMessageChannelView(channel: channel)
            }
        }
    }
}

struct UpdateMessageChannelView: View {
    let channel: OpenChannel
    @State private var presenter = UpdateMessagePresenter()
    @State private var error: (any Error)?

    var body: some View {
        OpenChannelView(channel: channel)
            // "Update Message" replaces the default Edit item, which would do the same.
            .messageMenuItems(replacingDefaults: true, UpdateMessageMenu())
            .messageAccessory(UpdatedTimeAccessory())
            .environment(presenter)
            .textPrompt("Update Message", item: $presenter.updatingMessage, initialText: \.message) { message, text in
                Task { await update(message, text: text) }
            }
            .errorAlert($error)
    }

    /// The channel screen shows the new text when `channel(_:didUpdate:)` arrives, which `OpenChannelModel` applies.
    private func update(_ message: UserMessage, text: String) async {
        let params = UserMessageUpdateParams(message: text)
        do {
            try await channel.updateUserMessage(messageId: message.messageId, params: params)
        } catch {
            self.error = error
        }
    }
}

@MainActor
@Observable
final class UpdateMessagePresenter {
    var updatingMessage: UserMessage?
}

struct UpdateMessageMenu: ContentProvider {
    func makeBody(_ item: MessageItem) -> some View {
        UpdateMessageMenuItems(item: item)
    }
}

struct UpdatedTimeAccessory: ContentProvider {
    func makeBody(_ item: MessageItem) -> some View {
        let message = item.message
        if message.updatedAt > 0 {
            Text("Updated \(Date(timeIntervalSince1970: TimeInterval(message.updatedAt) / 1000), format: .dateTime.hour().minute().second())")
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
    }
}

/// The default message actions, with "Update Message" in place of Edit.
struct UpdateMessageMenuItems: View {
    let item: MessageItem
    @Environment(OpenChannelModel.self) private var model
    @Environment(UpdateMessagePresenter.self) private var presenter

    var body: some View {
        let message = item.message
        if message.message.isEmpty == false {
            Button("Copy", systemImage: "doc.on.doc") { UIPasteboard.general.string = message.message }
        }
        if message.isMine {
            if message.sendingStatus == .failed {
                Button("Resend", systemImage: "arrow.clockwise") { Task { await model.resend(message) } }
            }
            if let userMessage = message as? UserMessage, message.sendingStatus == .succeeded {
                Button("Update Message", systemImage: "square.and.pencil") { presenter.updatingMessage = userMessage }
            }
            if message.sendingStatus != .pending {
                Button("Delete", systemImage: "trash", role: .destructive) { Task { await model.delete(message) } }
            }
        }
    }
}
