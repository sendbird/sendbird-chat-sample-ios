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
    init() {
        SampleEnvironment.initializeSendbirdChat()
    }

    var body: some Scene {
        WindowGroup {
            GroupChannelSampleView(title: "Members Read Message") { channel in
                ReadMembersChannelView(channel: channel)
            }
        }
    }
}

struct ReadMembersChannelView: View {
    let channel: GroupChannel
    @State private var shownMessage: ShownMessage?

    var body: some View {
        GroupChannelView(channel: channel)
            .messageAccessory { item in
                ReadMembersButton(item: item) { shownMessage = $0 }
            }
            .sheet(item: $shownMessage) { shown in
                ReadMembersView(message: shown.message)
                    .environment(shown.channelModel)
            }
    }
}

/// The channel object's read status updates as members read, and the message collection reports it as a
/// channel update, which redraws the views that read `model.channel`. Supergroup channels don't keep read receipts.
struct ReadMembersButton: View {
    let item: MessageItem
    let showMembers: (ShownMessage) -> Void
    @Environment(GroupChannelModel.self) private var model

    var body: some View {
        let message = item.message
        if message.isMine, message.sendingStatus == .succeeded, model.channel.isSuper == false {
            // `includeAllMembers: false` leaves out the current user and the sender.
            let readMembers = model.channel.getReadMembers(message: message, includeAllMembers: false)
            Button {
                showMembers(ShownMessage(message: message, channelModel: model))
            } label: {
                Label(readMembers.isEmpty ? "Not read yet" : "Read by \(readMembers.count)", systemImage: readMembers.isEmpty ? "eye.slash" : "eye")
                    .font(.caption)
            }
            .buttonStyle(.borderless)
            .accessibilityIdentifier("readMembers.\(message.message)")
        }
    }
}

/// The sheet is presented outside the channel screen, so it gets the screen's model to follow the read status.
struct ShownMessage: Identifiable {
    let message: BaseMessage
    let channelModel: GroupChannelModel
    var id: String { message.listID }
}

/// Reads `model.channel`, so the list updates while it is open.
struct ReadMembersView: View {
    let message: BaseMessage
    @Environment(GroupChannelModel.self) private var model
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            let members = model.channel.getReadMembers(message: message, includeAllMembers: false)
            List(members, id: \.userId) { member in
                HStack {
                    AvatarView(user: member, size: 32)
                    Text(member.displayName)
                }
                .accessibilityIdentifier("readMember.\(member.userId)")
            }
            .overlay {
                if members.isEmpty {
                    ContentUnavailableView("No Members Read the Message", systemImage: "eye.slash")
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
