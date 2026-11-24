//
//  TypingIndicatorGroupChannelApp.swift
//  TypingIndicatorGroupChannelSwiftUI
//
//  Show who is typing in a group channel. The message input calls `GroupChannel.startTyping()` while
//  the user types and `endTyping()` when the text is sent or cleared. The other members receive
//  `GroupChannelDelegate.channelDidUpdateTypingStatus(_:)` and read `GroupChannel.getTypingUsers()`.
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
                .groupChannelHeader { channel in
                    TypingIndicatorView(channel: channel)
                }
                .groupChannelInput { _ in
                    TypingMessageInput()
                }
        }
    }
}

// MARK: - Sending the typing status

/// A message input that tells the other members when the current user is typing.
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

/// Shows the members who are typing, such as "Alice is typing…".
struct TypingIndicatorView: View {
    let channel: GroupChannel
    @State private var events: TypingEvents?
    @State private var typingUserNames: [String] = []

    var body: some View {
        Group {
            if let text = typingText {
                Text(text)
                    .font(.footnote)
                    .italic()
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal)
                    .padding(.vertical, 4)
                    .accessibilityIdentifier("typingIndicator")
            } else {
                // Keeps a view in place while nobody types, so `onAppear` runs.
                Color.clear.frame(height: 0)
            }
        }
        .animation(.default, value: typingUserNames)
        .onAppear { startListening() }
        .onDisappear { stopListening() }
    }

    private var typingText: String? {
        switch typingUserNames.count {
        case 0: nil
        case 1: "\(typingUserNames[0]) is typing…"
        case 2: "\(typingUserNames[0]) and \(typingUserNames[1]) are typing…"
        default: "\(typingUserNames[0]) and \(typingUserNames.count - 1) others are typing…"
        }
    }

    private var delegateIdentifier: String { "TypingIndicator.\(channel.channelURL)" }

    private func startListening() {
        let events = TypingEvents(channelURL: channel.channelURL)
        events.onTypingStatusUpdate = { channel in
            // `getTypingUsers()` never includes the current user.
            typingUserNames = (channel.getTypingUsers() ?? []).map(\.displayName)
        }
        // The SDK keeps a weak reference to the delegate, so the view keeps it in its state.
        self.events = events
        SendbirdChat.addChannelDelegate(events, identifier: delegateIdentifier)
        // Shows the members who were already typing. The SDK keeps the list locally.
        typingUserNames = (channel.getTypingUsers() ?? []).map(\.displayName)
    }

    private func stopListening() {
        SendbirdChat.removeChannelDelegate(forIdentifier: delegateIdentifier)
        events = nil
    }
}

/// Receives the typing events of one group channel on the main queue, where the SDK calls delegates by default.
@MainActor
final class TypingEvents: NSObject, @preconcurrency GroupChannelDelegate {
    let channelURL: String
    var onTypingStatusUpdate: (GroupChannel) -> Void = { _ in }

    init(channelURL: String) {
        self.channelURL = channelURL
    }

    func channelDidUpdateTypingStatus(_ channel: GroupChannel) {
        guard channel.channelURL == channelURL else { return }
        onTypingStatusUpdate(channel)
    }
}
