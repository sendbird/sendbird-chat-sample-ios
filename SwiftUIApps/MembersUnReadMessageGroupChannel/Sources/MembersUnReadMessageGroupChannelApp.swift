//
//  MembersUnReadMessageGroupChannelApp.swift
//  MembersUnReadMessageGroupChannelSwiftUI
//
//  See which members have not read a message yet with `GroupChannel.getUnreadMembers(message:includeAllMembers:)`.
//  Under each of your messages, the number of members who have not read it updates in real time,
//  and tapping it lists those members.
//

import SwiftUI
import SwiftUICommonModule
@preconcurrency import SendbirdChatSDK

@main
struct MembersUnReadMessageGroupChannelApp: App {
    @State private var shownMessage: ChannelMessage?

    init() {
        SampleEnvironment.initializeSendbirdChat()
    }

    var body: some Scene {
        WindowGroup {
            GroupChannelSampleView(title: "Members Unread Message")
                .messageAccessory { item in
                    UnreadMembersButton(item: item) { shownMessage = $0 }
                }
                .sheet(item: $shownMessage) { shown in
                    UnreadMembersView(channel: shown.channel, message: shown.message)
                }
        }
    }
}

/// The channel object's read status updates as members read, and the message collection reports it as a
/// channel update, which redraws the views that read `model.channel`. Supergroup channels don't keep read receipts.
struct UnreadMembersButton: View {
    let item: MessageItem
    let showMembers: (ChannelMessage) -> Void
    @Environment(GroupChannelModel.self) private var model

    var body: some View {
        let message = item.message
        if message.isMine, message.sendingStatus == .succeeded, model.channel.isSuper == false {
            // `getUnreadMemberCount(_:)` returns only a number, and counts only members who joined,
            // while this list also includes invited members.
            let unreadMembers = model.channel.getUnreadMembers(message: message, includeAllMembers: false)
            Button {
                showMembers(ChannelMessage(channel: model.channel, message: message))
            } label: {
                Label(unreadMembers.isEmpty ? "Read by everyone" : "Unread by \(unreadMembers.count)", systemImage: unreadMembers.isEmpty ? "checkmark.circle" : "envelope.badge")
                    .font(.caption)
            }
            .buttonStyle(.borderless)
            .accessibilityIdentifier("unreadMembers.\(message.message)")
        }
    }
}

struct ChannelMessage: Identifiable {
    let channel: GroupChannel
    let message: BaseMessage
    var id: String { message.listID }
}

struct UnreadMembersView: View {
    let channel: GroupChannel
    let message: BaseMessage
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            // `includeAllMembers: false` leaves out the current user and the sender.
            let members = channel.getUnreadMembers(message: message, includeAllMembers: false)
            List(members, id: \.userId) { member in
                HStack {
                    AvatarView(user: member, size: 32)
                    Text(member.displayName)
                }
                .accessibilityIdentifier("unreadMember.\(member.userId)")
            }
            .overlay {
                if members.isEmpty {
                    ContentUnavailableView("All Members Read the Message", systemImage: "checkmark.circle")
                }
            }
            .navigationTitle("Unread By")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                        .accessibilityIdentifier("sheet.done")
                }
            }
        }
    }
}
