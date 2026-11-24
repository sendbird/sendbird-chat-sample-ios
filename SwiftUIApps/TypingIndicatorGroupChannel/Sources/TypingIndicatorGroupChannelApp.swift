//
//  TypingIndicatorGroupChannelApp.swift
//  TypingIndicatorGroupChannelSwiftUI
//
//  Show who is typing in a group channel. The message input calls `GroupChannel.startTyping()` while
//  the user types and `endTyping()` when the text is sent or cleared. The other members receive
//  `GroupChannelDelegate.channelDidUpdateTypingStatus(_:)`, or with a message collection
//  `messageCollection(_:channelContext:updatedChannel:)` with the source `.eventTypingStatusUpdated`,
//  and read `GroupChannel.getTypingUsers()`.
//

import SwiftUI
import SwiftUICommonModule
@preconcurrency import SendbirdChatSDK

@main
struct TypingIndicatorGroupChannelApp: App {
    init() {
        SampleEnvironment.initializeSendbirdChat()
    }

    var body: some Scene {
        WindowGroup {
            GroupChannelSampleView(title: "Typing Indicator")
                .groupChannelHeader { _ in
                    TypingIndicatorView()
                }
                .groupChannelInput { _ in
                    TypingMessageInput()
                }
        }
    }
}

// MARK: - Sending the typing status

struct TypingMessageInput: View {
    @Environment(GroupChannelModel.self) private var model
    @State private var text = ""

    var body: some View {
        HStack(alignment: .bottom, spacing: 8) {
            TextField("Message", text: $text, axis: .vertical)
                .lineLimit(1...5)
                .textFieldStyle(.roundedBorder)
                .accessibilityIdentifier("messageInput.text")

            Button {
                let message = text.trimmingCharacters(in: .whitespacesAndNewlines)
                text = ""
                Task { await model.sendMessage(message) }
            } label: {
                Image(systemName: "arrow.up.circle.fill").font(.title2)
            }
            .disabled(text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            .accessibilityIdentifier("messageInput.send")
        }
        .padding(.horizontal)
        .padding(.vertical, 8)
        .background(.bar)
        .onChange(of: text) { _, text in
            // The SDK throttles these calls, so calling them on every change is fine.
            if text.isEmpty {
                model.channel.endTyping()
            } else {
                model.channel.startTyping()
            }
        }
        .onDisappear {
            if text.isEmpty == false { model.channel.endTyping() }
        }
    }
}

// MARK: - Receiving the typing status

/// `GroupChannelModel` increases `channelRevision` on typing status updates too, so reading it redraws this view.
struct TypingIndicatorView: View {
    @Environment(GroupChannelModel.self) private var model

    var body: some View {
        let _ = model.channelRevision
        // `getTypingUsers()` never includes the current user.
        let typingUserNames = (model.channel.getTypingUsers() ?? []).map(\.displayName)
        Group {
            if let text = typingText(typingUserNames) {
                Text(text)
                    .font(.footnote)
                    .italic()
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal)
                    .padding(.vertical, 4)
                    .accessibilityIdentifier("typingIndicator")
            }
        }
        .animation(.default, value: typingUserNames)
    }

    private func typingText(_ names: [String]) -> String? {
        switch names.count {
        case 0: nil
        case 1: "\(names[0]) is typing…"
        case 2: "\(names[0]) and \(names[1]) are typing…"
        default: "\(names[0]) and \(names.count - 1) others are typing…"
        }
    }
}
