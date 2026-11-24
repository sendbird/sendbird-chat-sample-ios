//
//  MembersReadMessageGroupChannelApp.swift
//  MembersReadMessageGroupChannelSwiftUI
//
//  See which members read a message with `GroupChannel.getReadMembers(message:includeAllMembers:)`.
//  Under each of your messages, the number of members who read it updates in real time,
//  and tapping it lists those members.
//

import SwiftUI
import SwiftUICommonModule
@preconcurrency import SendbirdChatSDK

@main
struct MembersReadMessageGroupChannelApp: App {
    /// The sheet lives here, above the message rows, because the rows are recreated when messages or the channel change.
    @State private var shownMessage: ChannelMessage?

    init() {
        SampleEnvironment.initializeSendbirdChat()
    }

    var body: some Scene {
        WindowGroup {
            GroupChannelSampleView(title: "Members Read Message")
                .messageAccessory { message in
                    ReadMembersButton(message: message) { shownMessage = $0 }
                }
                .sheet(item: $shownMessage) { shown in
                    ReadMembersView(channel: shown.channel, message: shown.message)
                }
        }
    }
}

/// The channel object's read status updates as members read, and the message collection reports it as a
/// channel update that redraws the rows. Supergroup channels don't keep read receipts.
struct ReadMembersButton: View {
    let message: BaseMessage
    let showMembers: (ChannelMessage) -> Void
    @Environment(\.messageRevision) private var revision
    @Environment(GroupChannelModel.self) private var model

    var body: some View {
        if message.isMine, message.sendingStatus == .succeeded, model.channel.isSuper == false {
            // `includeAllMembers: false` leaves out the current user and the sender.
            let readMembers = model.channel.getReadMembers(message: message, includeAllMembers: false)
            Button {
                showMembers(ChannelMessage(channel: model.channel, message: message))
            } label: {
                Label(readMembers.isEmpty ? "Not read yet" : "Read by \(readMembers.count)", systemImage: readMembers.isEmpty ? "eye.slash" : "eye")
                    .font(.caption)
            }
            .buttonStyle(.borderless)
            .accessibilityIdentifier("readMembers.\(message.message)")
        }
    }
}

struct ChannelMessage: Identifiable {
    let channel: GroupChannel
    let message: BaseMessage
    var id: String { message.listID }
}

struct ReadMembersView: View {
    let channel: GroupChannel
    let message: BaseMessage
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            let members = channel.getReadMembers(message: message, includeAllMembers: false)
            List(members, id: \.userId) { member in
                HStack {
                    AvatarView(user: member, size: 32)
                    Text(member.displayName)
                }
                .accessibilityIdentifier("readMember.\(member.userId)")
            }
            .overlay {
                if members.isEmpty {
                    EmptyStateView("No Members Read the Message", systemImage: "eye.slash")
                }
            }
            .navigationTitle("Read By")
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
