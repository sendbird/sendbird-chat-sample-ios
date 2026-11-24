//
//  CategorizeMessageOpenChannelApp.swift
//  CategorizeMessageOpenChannelSwiftUI
//
//  Categorizes messages with their custom type. The sample "pins" a message by setting its
//  custom type to "Pinned", and lists the pinned messages with a message list filtered by custom type.
//  "Pinned" here is only a category. For real pinned messages, use `pinMessage(messageId:)`.
//

import SwiftUI
import SwiftUICommonModule
@preconcurrency import SendbirdChatSDK

@main
struct CategorizeMessageOpenChannelApp: App {
    init() {
        SampleEnvironment.initializeSendbirdChat()
    }

    var body: some Scene {
        WindowGroup {
            CategorizeMessageSampleView()
        }
    }
}

/// The open channel sample with pin actions on messages and a list of pinned messages.
struct CategorizeMessageSampleView: View {
    /// The channel whose pinned messages are shown in a sheet.
    @State private var pinnedMessagesChannel: OpenChannel?

    var body: some View {
        OpenChannelSampleView(title: "Categorize Message")
            .messageMenuItems { message in
                PinMenuItems(message: message)
            }
            .messageAccessory { message in
                if message.isPinned {
                    Label("Pinned", systemImage: "pin.fill")
                        .font(.caption)
                        .foregroundStyle(.orange)
                        .accessibilityIdentifier("category.Pinned")
                }
            }
            .openChannelMenuItems { channel in
                Button("Pinned Messages", systemImage: "pin") { pinnedMessagesChannel = channel }
            }
            .sheet(isPresented: isShowingPinnedMessages) {
                if let channel = pinnedMessagesChannel {
                    NavigationStack {
                        PinnedMessagesView(channel: channel)
                            .toolbar {
                                ToolbarItem(placement: .confirmationAction) {
                                    Button("Done") { pinnedMessagesChannel = nil }
                                        .accessibilityIdentifier("sheet.done")
                                }
                            }
                    }
                }
            }
    }

    private var isShowingPinnedMessages: Binding<Bool> {
        Binding(get: { pinnedMessagesChannel != nil }, set: { if $0 == false { pinnedMessagesChannel = nil } })
    }
}

/// The custom type of pinned messages.
let pinnedCustomType = "Pinned"

extension BaseMessage {
    /// Whether the message is in the "Pinned" category.
    var isPinned: Bool { customType == pinnedCustomType }
}

/// Context menu items that pin or unpin a message by changing its custom type.
struct PinMenuItems: View {
    let message: BaseMessage
    @Environment(OpenChannelModel.self) private var model

    var body: some View {
        if message.isMine, message is UserMessage, message.sendingStatus == .succeeded {
            if message.isPinned {
                Button("Unpin Message", systemImage: "pin.slash") { Task { await setCustomType("") } }
            } else {
                Button("Pin Message", systemImage: "pin") { Task { await setCustomType(pinnedCustomType) } }
            }
        }
    }

    /// Updates the custom type of the message. An empty custom type removes the category.
    /// Participants receive the updated message with `channel(_:didUpdate:)`.
    private func setCustomType(_ customType: String) async {
        let params = UserMessageUpdateParams()
        params.customType = customType
        do {
            try await model.channel.updateUserMessage(messageId: message.messageId, params: params)
        } catch {
            model.error = error
        }
    }
}

/// The latest messages of the "Pinned" category.
struct PinnedMessagesView: View {
    let channel: OpenChannel
    @State private var messages: [BaseMessage] = []
    @State private var isLoading = true
    @State private var error: Error?

    var body: some View {
        List(messages, id: \.messageId) { message in
            MessageRow(message: message)
                .listRowSeparator(.hidden)
        }
        .listStyle(.plain)
        .accessibilityIdentifier("pinnedMessagesList")
        .overlay {
            if isLoading {
                ProgressView()
            } else if messages.isEmpty {
                EmptyStateView("No Pinned Messages", systemImage: "pin.slash")
            }
        }
        .navigationTitle("Pinned Messages")
        .navigationBarTitleDisplayMode(.inline)
        .task { await load() }
        .errorAlert($error)
    }

    /// Loads the latest pinned messages with a message list filtered by custom type.
    private func load() async {
        let params = MessageListParams()
        params.previousResultSize = 100
        params.nextResultSize = 0
        params.customTypes = [pinnedCustomType]
        do {
            messages = try await channel.getMessages(byTimestamp: .max, params: params)
        } catch {
            self.error = error
        }
        isLoading = false
    }
}
