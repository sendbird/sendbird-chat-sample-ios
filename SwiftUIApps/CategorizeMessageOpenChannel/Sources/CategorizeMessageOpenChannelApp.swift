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

struct CategorizeMessageSampleView: View {
    struct PinnedMessagesSheet: Identifiable {
        let channel: OpenChannel
        var id: String { channel.channelURL }
    }

    @State private var pinnedMessagesSheet: PinnedMessagesSheet?

    var body: some View {
        OpenChannelSampleView(title: "Categorize Message")
            .messageMenuItems { item in
                PinMenuItems(item: item)
            }
            .messageAccessory { item in
                if item.message.isInPinnedCategory {
                    Label("Pinned", systemImage: "pin.fill")
                        .font(.caption)
                        .foregroundStyle(.orange)
                        .accessibilityIdentifier("category.Pinned")
                }
            }
            .openChannelMenuItems { channel in
                Button("Pinned Messages", systemImage: "pin") { pinnedMessagesSheet = PinnedMessagesSheet(channel: channel) }
            }
            .sheet(item: $pinnedMessagesSheet) { sheet in
                NavigationStack {
                    PinnedMessagesView(channel: sheet.channel)
                        .toolbar {
                            ToolbarItem(placement: .confirmationAction) {
                                Button("Done") { pinnedMessagesSheet = nil }
                                    .accessibilityIdentifier("sheet.done")
                            }
                        }
                }
            }
    }
}

let pinnedCustomType = "Pinned"

extension BaseMessage {
    var isInPinnedCategory: Bool { customType == pinnedCustomType }
}

struct PinMenuItems: View {
    let item: MessageItem
    @Environment(OpenChannelModel.self) private var model

    private var message: BaseMessage { item.message }

    var body: some View {
        if message.isMine, message is UserMessage, message.sendingStatus == .succeeded {
            if message.isInPinnedCategory {
                Button("Unpin Message", systemImage: "pin.slash") { Task { await setCustomType("") } }
            } else {
                Button("Pin Message", systemImage: "pin") { Task { await setCustomType(pinnedCustomType) } }
            }
        }
    }

    /// An empty custom type removes the category.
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

struct PinnedMessagesView: View {
    let channel: OpenChannel
    @State private var messages: [BaseMessage] = []
    @State private var isLoading = true
    @State private var loadFailed = false
    @State private var error: (any Error)?

    var body: some View {
        List(messages, id: \.messageId) { message in
            MessageRow(item: MessageItem(message: message))
                .listRowSeparator(.hidden)
        }
        .listStyle(.plain)
        .accessibilityIdentifier("pinnedMessagesList")
        .overlay {
            if isLoading {
                ProgressView()
            } else if loadFailed {
                ContentUnavailableView {
                    Label("Couldn't Load Pinned Messages", systemImage: "exclamationmark.triangle")
                } actions: {
                    Button("Retry") { Task { await load() } }
                        .accessibilityIdentifier("pinnedMessages.retry")
                }
            } else if messages.isEmpty {
                ContentUnavailableView("No Pinned Messages", systemImage: "pin.slash")
            }
        }
        .navigationTitle("Pinned Messages")
        .navigationBarTitleDisplayMode(.inline)
        .task { await load() }
        .errorAlert($error)
    }

    private func load() async {
        isLoading = true
        let params = MessageListParams()
        params.previousResultSize = 100
        params.nextResultSize = 0
        params.customTypes = [pinnedCustomType]
        do {
            messages = try await channel.getMessages(byTimestamp: .max, params: params)
            loadFailed = false
        } catch {
            loadFailed = true
            self.error = error
        }
        isLoading = false
    }
}
