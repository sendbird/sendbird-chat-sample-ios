//
//  MuteAndUnMuteUsersGroupChannelApp.swift
//  MuteAndUnMuteUsersGroupChannelSwiftUI
//
//  Operators can mute members of a group channel with `muteUser(userId:seconds:description:)`.
//  A muted member stays in the channel and reads messages, but cannot send any until the mute ends
//  or an operator calls `unmuteUser(userId:)`. The channel's `myMutedState` tells whether the current user is muted.
//

import SwiftUI
import SwiftUICommonModule
@preconcurrency import SendbirdChatSDK

@main
struct MuteAndUnMuteUsersGroupChannelApp: App {
    init() {
        SampleEnvironment.initializeSendbirdChat()
    }

    var body: some Scene {
        WindowGroup {
            GroupChannelSampleView(title: "Mute/Unmute Users") { channel in
                MuteChannelView(channel: channel)
            }
        }
    }
}

/// The channel screen with a "Mute Members" menu item for operators,
/// and a message input that is replaced by a notice while the current user is muted.
struct MuteChannelView: View {
    let channel: GroupChannel
    @State private var isManagingMutes = false

    var body: some View {
        GroupChannelView(channel: channel)
            .groupChannelInput { _ in
                MutedAwareMessageInput()
            }
            .groupChannelMenuItems { channel in
                if channel.myRole == .operator {
                    Button("Mute Members", systemImage: "speaker.slash") { isManagingMutes = true }
                }
            }
            .sheet(isPresented: $isManagingMutes) {
                NavigationStack {
                    MuteMembersView(channel: channel)
                        .toolbar {
                            ToolbarItem(placement: .confirmationAction) {
                                Button("Done") { isManagingMutes = false }
                                    .accessibilityIdentifier("sheet.done")
                            }
                        }
                }
            }
    }
}

/// The message input, or a notice while an operator has muted the current user.
///
/// The SDK updates `myMutedState` of the channel in place when the current user is muted or unmuted,
/// and the message collection reports the channel update. The view reads `revision` to redraw.
struct MutedAwareMessageInput: View {
    @Environment(GroupChannelModel.self) private var model

    var body: some View {
        let _ = model.revision
        if model.channel.myMutedState == .muted {
            Label("You are muted in this channel", systemImage: "speaker.slash.fill")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity)
                .padding()
                .background(.bar)
                .accessibilityIdentifier("messageInput.muted")
        } else {
            MessageInputBar(onSendText: model.sendMessage, onSendFile: model.sendFile)
        }
    }
}

/// The members of the channel with a Mute or Unmute button.
struct MuteMembersView: View {
    /// How long a mute lasts, in seconds. The user is unmuted automatically when it ends.
    static let muteSeconds = 600

    let channel: GroupChannel
    /// Recreates the member list after a change, so it loads the new muted states from the server.
    @State private var listID = UUID()
    @State private var error: Error?

    var body: some View {
        MemberListView(channel: channel, title: "Mute Members", source: { .members(of: channel) }) { member in
            if member.userId != SendbirdChat.getCurrentUser()?.userId {
                HStack {
                    if member.isMuted {
                        Image(systemName: "speaker.slash.fill").foregroundStyle(.secondary)
                    }
                    Button(member.isMuted ? "Unmute" : "Mute") {
                        Task { await toggleMute(member) }
                    }
                    .buttonStyle(.bordered)
                }
            }
        }
        .id(listID)
        .errorAlert($error)
    }

    private func toggleMute(_ member: Member) async {
        do {
            if member.isMuted {
                try await channel.unmuteUser(userId: member.userId)
            } else {
                try await channel.muteUser(userId: member.userId, seconds: Self.muteSeconds, description: "Muted in the sample")
            }
            listID = UUID()
        } catch {
            self.error = error
        }
    }
}

// MARK: - Async wrappers

@MainActor
extension BaseChannel {

    /// Mutes a user for `seconds`. The user can read but not send messages until the mute ends.
    func muteUser(userId: String, seconds: Int, description: String?) async throws {
        try await withSendbirdCompletion { completion in
            muteUser(userId: userId, seconds: seconds, description: description, completionHandler: completion)
        }
    }

    /// Lifts the mute of a user.
    func unmuteUser(userId: String) async throws {
        try await withSendbirdCompletion { completion in
            unmuteUser(userId: userId, completionHandler: completion)
        }
    }
}
