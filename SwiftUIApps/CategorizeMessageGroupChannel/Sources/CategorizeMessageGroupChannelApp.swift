//
//  CategorizeMessageGroupChannelApp.swift
//  CategorizeMessageGroupChannelSwiftUI
//
//  Categorize messages in a group channel with their custom type.
//
//  - Send a message in a category: set `customType` of `UserMessageCreateParams`.
//  - Change the category of a sent message: set `customType` of `UserMessageUpdateParams`
//    and call `updateUserMessage(messageId:params:)`.
//  - Show only the messages of a category: set `customTypes` of the `MessageListParams`
//    of the message collection.
//

import SwiftUI
import SwiftUICommonModule
@preconcurrency import SendbirdChatSDK

@main
struct CategorizeMessageGroupChannelApp: App {
    init() {
        SampleEnvironment.initializeSendbirdChat()
    }

    var body: some Scene {
        WindowGroup {
            GroupChannelSampleView(title: "Categorize Messages") { channel in
                CategorizedChannelView(channel: channel)
            }
            .messageAccessory { message in
                if let category = MessageCategory(customType: message.customType) {
                    CategoryLabel(category: category)
                        .accessibilityElement(children: .combine)
                        .accessibilityIdentifier("category.\(message.message)")
                }
            }
            .messageMenuItems { message in
                CategoryMenuItems(message: message)
            }
            .groupChannelInput { _ in
                CategorizedMessageInput()
            }
        }
    }
}

/// The categories of this sample. A message stores its category in `customType`.
enum MessageCategory: String, CaseIterable, Identifiable {
    case important = "Important"
    case todo = "Todo"
    case idea = "Idea"

    var id: String { rawValue }

    /// The category of a message, or `nil` when its custom type is not a category.
    init?(customType: String?) {
        guard let customType, let category = MessageCategory(rawValue: customType) else { return nil }
        self = category
    }

    var systemImage: String {
        switch self {
        case .important: "exclamationmark.circle"
        case .todo: "checklist"
        case .idea: "lightbulb"
        }
    }
}

// MARK: - Channel screen

/// The shared channel screen with a filter in the toolbar.
/// The filter recreates the message collection with `customTypes` set to the selected category.
struct CategorizedChannelView: View {
    let channel: GroupChannel
    @State private var filter: MessageCategory?

    var body: some View {
        GroupChannelView(channel: channel) { [filter] in
            let params = GroupChannelModel.defaultParams()
            if let filter {
                // Only the messages whose custom type is one of these.
                params.customTypes = [filter.rawValue]
            }
            return params
        }
        // A new identity creates a new model, so the collection starts again with the new parameters.
        .id(filter)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Picker("Filter", selection: $filter) {
                        Text("All Messages").tag(MessageCategory?.none)
                        ForEach(MessageCategory.allCases) { category in
                            Label(category.rawValue, systemImage: category.systemImage).tag(MessageCategory?.some(category))
                        }
                    }
                } label: {
                    Image(systemName: filter == nil ? "line.3.horizontal.decrease.circle" : "line.3.horizontal.decrease.circle.fill")
                }
                .accessibilityLabel("Filter")
                .accessibilityIdentifier("category.filter")
            }
        }
    }
}

// MARK: - Sending in a category

/// The message input with a category picker. The selected category becomes the custom type of the messages you send.
struct CategorizedMessageInput: View {
    @Environment(GroupChannelModel.self) private var model
    @State private var category: MessageCategory?

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Picker("Category", selection: $category) {
                    Text("No Category").tag(MessageCategory?.none)
                    ForEach(MessageCategory.allCases) { category in
                        Label(category.rawValue, systemImage: category.systemImage).tag(MessageCategory?.some(category))
                    }
                }
                .pickerStyle(.menu)
                .accessibilityIdentifier("categoryInput.picker")
                Spacer()
            }
            .padding(.horizontal)
            .background(.bar)
            MessageInputBar(onSendText: send, onSendFile: model.sendFile)
        }
    }

    private func send(_ text: String) async {
        let params = UserMessageCreateParams(message: text)
        params.customType = category?.rawValue
        await model.sendMessage(params: params)
    }
}

// MARK: - Changing the category

/// Context menu items that change the category of your user message.
struct CategoryMenuItems: View {
    let message: BaseMessage
    @Environment(GroupChannelModel.self) private var model

    var body: some View {
        if let userMessage = message as? UserMessage, message.isMine, message.sendingStatus == .succeeded {
            Menu("Category", systemImage: "tag") {
                ForEach(MessageCategory.allCases) { category in
                    Button(category.rawValue, systemImage: category.systemImage) {
                        Task { await setCategory(category, of: userMessage) }
                    }
                }
                if MessageCategory(customType: message.customType) != nil {
                    Button("Remove Category", systemImage: "tag.slash") {
                        Task { await setCategory(nil, of: userMessage) }
                    }
                }
            }
        }
    }

    /// Updates the custom type of the message. The members see the change through their message collection.
    private func setCategory(_ category: MessageCategory?, of message: UserMessage) async {
        let params = UserMessageUpdateParams()
        // An empty custom type removes the category.
        params.customType = category?.rawValue ?? ""
        do {
            try await model.channel.updateUserMessage(messageId: message.messageId, params: params)
        } catch {
            model.error = error
        }
    }
}

/// A small label with the category of a message.
struct CategoryLabel: View {
    let category: MessageCategory

    var body: some View {
        Label(category.rawValue, systemImage: category.systemImage)
            .font(.caption2.bold())
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(.tint.opacity(0.15), in: .capsule)
    }
}
