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
    @State private var sheet = MuteMembersSheet()

    var body: some View {
        GroupChannelView(channel: channel)
            .groupChannelInput(MutedAwareMessageInput())
            .groupChannelMenuItems(MuteMembersChannelMenu())
            .environment(sheet)
            .sheet(isPresented: $sheet.isPresented) {
                NavigationStack {
                    MuteMembersView(channel: channel)
                        .toolbar {
                            ToolbarItem(placement: .confirmationAction) {
                                Button("Done") { sheet.isPresented = false }
                            }
                        }
                }
            }
    }
}

@MainActor
@Observable
final class MuteMembersSheet {
    var isPresented = false
}

struct MuteMembersChannelMenu: ContentProvider {
    func makeBody(_ channel: GroupChannel) -> some View {
        if channel.myRole == .operator {
            MuteMembersButton()
        }
    }
}

struct MuteMembersButton: View {
    @Environment(MuteMembersSheet.self) private var sheet

    var body: some View {
        Button("Mute Members", systemImage: "speaker.slash") { sheet.isPresented = true }
    }
}

/// The SDK updates the channel's `myMutedState` in place and the message collection reports the channel update,
/// which redraws the views that read `model.channel`.
struct MutedAwareMessageInput: View {
    @Environment(GroupChannelModel.self) private var model

    var body: some View {
        if model.channel.myMutedState == .muted {
            Label("You are muted in this channel", systemImage: "speaker.slash.fill")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity)
                .padding()
                .background(.bar)
        } else {
            MessageInputBar(onSendText: model.sendMessage, onSendFile: model.sendFile)
        }
    }
}

struct MuteMembersView: View {
    /// In seconds. The user is unmuted automatically when it ends.
    static let muteSeconds = 600

    let channel: GroupChannel
    /// Changing it reloads the members, with their muted states, from the server.
    @State private var reloadID = 0
    /// A tap before the response would send the same request again, from the member's state before the first tap.
    @State private var pendingUserIds: Set<String> = []
    @State private var error: (any Error)?

    var body: some View {
        MemberListView(title: "Mute Members", reloadID: reloadID, source: { .members(of: channel) }) { member in
            if member.userId != SendbirdChat.getCurrentUser()?.userId {
                HStack {
                    if member.isMuted {
                        Image(systemName: "speaker.slash.fill").foregroundStyle(.secondary)
                    }
                    Button(member.isMuted ? "Unmute" : "Mute") {
                        Task { await toggleMute(member) }
                    }
                    .buttonStyle(.bordered)
                    .disabled(pendingUserIds.contains(member.userId))
                }
            }
        }
        .errorAlert($error)
    }

    private func toggleMute(_ member: Member) async {
        pendingUserIds.insert(member.userId)
        defer { pendingUserIds.remove(member.userId) }
        do {
            if member.isMuted {
                try await channel.unmuteUser(userId: member.userId)
            } else {
                try await channel.muteUser(userId: member.userId, seconds: Self.muteSeconds, description: "Muted in the sample")
            }
            reloadID += 1
        } catch {
            self.error = error
        }
    }
}

// MARK: - Async wrappers
// Async wrappers of the SDK's completion handler methods, written for this sample. The SDK doesn't have these methods.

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
