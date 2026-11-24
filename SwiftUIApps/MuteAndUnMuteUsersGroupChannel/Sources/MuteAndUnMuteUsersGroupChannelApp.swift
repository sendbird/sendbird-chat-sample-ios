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

/// The SDK updates the channel's `myMutedState` in place and the message collection reports the channel update,
/// so the view reads `revision` to redraw.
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

struct MuteMembersView: View {
    /// In seconds. The user is unmuted automatically when it ends.
    static let muteSeconds = 600

    let channel: GroupChannel
    /// Changing it recreates the member list, which reloads the muted states from the server.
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

    func muteUser(userId: String, seconds: Int, description: String?) async throws {
        try await withSendbirdCompletion { completion in
            muteUser(userId: userId, seconds: seconds, description: description, completionHandler: completion)
        }
    }

    func unmuteUser(userId: String) async throws {
        try await withSendbirdCompletion { completion in
            unmuteUser(userId: userId, completionHandler: completion)
        }
    }
}
