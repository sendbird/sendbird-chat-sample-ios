//
//  MentionUsersInMessageOpenChannelApp.swift
//  MentionUsersInMessageOpenChannelSwiftUI
//
//  Mentions participants in a message with `mentionedUserIds` and `mentionType = .users`,
//  and highlights the messages that mention the current user.
//

import SwiftUI
import SwiftUICommonModule
@preconcurrency import SendbirdChatSDK

@main
struct MentionUsersInMessageOpenChannelApp: App {
    init() {
        SampleEnvironment.initializeSendbirdChat()
    }

    var body: some Scene {
        WindowGroup {
            OpenChannelSampleView(title: "Mention Users")
                .openChannelInput { channel in
                    MentionMessageInput(channel: channel)
                }
                .messageAccessory { message in
                    MentionsView(message: message)
                }
        }
    }
}

/// The message input of the channel screen, with a button to pick participants to mention.
struct MentionMessageInput: View {
    let channel: OpenChannel
    @Environment(OpenChannelModel.self) private var model
    @State private var mentionedUsers: [User] = []
    @State private var isPickingUsers = false

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Button("Mention", systemImage: "at") { isPickingUsers = true }
                    .accessibilityIdentifier("mention.pick")
                ScrollView(.horizontal) {
                    HStack {
                        ForEach(mentionedUsers, id: \.userId) { user in
                            Text("@\(user.displayName)")
                                .font(.caption)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 4)
                                .background(Color.accentColor.opacity(0.15), in: .capsule)
                                .accessibilityIdentifier("mention.chip.\(user.userId)")
                        }
                    }
                }
            }
            .padding(.horizontal)
            .padding(.top, 8)
            MessageInputBar(onSendText: send, onSendFile: model.sendFile)
        }
        .background(.bar)
        .sheet(isPresented: $isPickingUsers) {
            NavigationStack {
                MentionPickerView(channel: channel, selection: $mentionedUsers)
                    .toolbar {
                        ToolbarItem(placement: .confirmationAction) {
                            Button("Done") { isPickingUsers = false }
                                .accessibilityIdentifier("sheet.done")
                        }
                    }
            }
        }
    }

    /// Sends the text with the selected users as mentions, then clears the selection.
    private func send(_ text: String) async {
        let params = UserMessageCreateParams(message: text)
        params.mentionType = .users
        // Setting the users, not only their IDs, lets the pending message show its mentions.
        params.mentionedUsers = mentionedUsers
        mentionedUsers = []
        await model.sendMessage(params: params)
    }
}

/// Selects the participants to mention. Only participants of an open channel receive its messages,
/// and users can't mention themselves: the SDK leaves the current user out of `mentionedUsers`.
struct MentionPickerView: View {
    let channel: OpenChannel
    @Binding var selection: [User]

    var body: some View {
        ParticipantListView(title: "Mention", source: { .participants(of: channel) }) { user in
            let isSelected = selection.contains { $0.userId == user.userId }
            if user.userId != SendbirdChat.getCurrentUser()?.userId {
                Button {
                    if isSelected {
                        selection.removeAll { $0.userId == user.userId }
                    } else {
                        selection.append(user)
                    }
                } label: {
                    Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                        .font(.title3)
                }
                .accessibilityLabel(isSelected ? "Selected" : "Not selected")
                .accessibilityIdentifier("mention.select.\(user.userId)")
            }
        }
    }
}

/// The users mentioned in a message. Messages mentioning the current user get a badge.
struct MentionsView: View {
    let message: BaseMessage

    private var mentionsCurrentUser: Bool {
        message.mentionedUsers.contains { $0.userId == SendbirdChat.getCurrentUser()?.userId }
    }

    var body: some View {
        if message.mentionedUsers.isEmpty == false {
            HStack(spacing: 6) {
                Text(message.mentionedUsers.map { "@\($0.displayName)" }.joined(separator: " "))
                    .font(.caption)
                    .foregroundStyle(Color.accentColor)
                    .accessibilityIdentifier("mentions.\(message.mentionedUsers.map(\.userId).joined(separator: ","))")
                if mentionsCurrentUser, message.isMine == false {
                    Label("Mentioned you", systemImage: "at.circle.fill")
                        .font(.caption.bold())
                        .foregroundStyle(.orange)
                        .accessibilityIdentifier("mention.you")
                }
            }
        }
    }
}
