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
    @State private var sheet = PinnedMessagesSheet()

    var body: some View {
        OpenChannelSampleView(title: "Categorize Message")
            .messageMenuItems(PinMessageMenu())
            .messageAccessory(PinnedCategoryAccessory())
            .openChannelMenuItems(PinnedMessagesChannelMenu())
            .environment(sheet)
            .sheet(item: $sheet.item) { item in
                NavigationStack {
                    PinnedMessagesView(channel: item.channel)
                        .toolbar {
                            ToolbarItem(placement: .confirmationAction) {
                                Button("Done") { sheet.item = nil }
                            }
                        }
                }
            }
    }
}

struct PinMessageMenu: ContentProvider {
    func makeBody(_ item: MessageItem) -> some View {
        PinMenuItems(item: item)
    }
}

struct PinnedCategoryAccessory: ContentProvider {
    func makeBody(_ item: MessageItem) -> some View {
        if item.message.isInPinnedCategory {
            Label("Pinned", systemImage: "pin.fill")
                .font(.caption)
                .foregroundStyle(.orange)
        }
    }
}

@MainActor
@Observable
final class PinnedMessagesSheet {
    struct Item: Identifiable {
        let channel: OpenChannel
        var id: String { channel.channelURL }
    }

    var item: Item?
}

struct PinnedMessagesChannelMenu: ContentProvider {
    func makeBody(_ channel: OpenChannel) -> some View {
        PinnedMessagesButton(channel: channel)
    }
}

struct PinnedMessagesButton: View {
    let channel: OpenChannel
    @Environment(PinnedMessagesSheet.self) private var sheet

    var body: some View {
        Button("Pinned Messages", systemImage: "pin") {
            sheet.item = PinnedMessagesSheet.Item(channel: channel)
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
        .overlay {
            if isLoading {
                ProgressView()
            } else if loadFailed {
                ContentUnavailableView {
                    Label("Couldn't Load Pinned Messages", systemImage: "exclamationmark.triangle")
                } actions: {
                    Button("Retry") { Task { await load() } }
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
