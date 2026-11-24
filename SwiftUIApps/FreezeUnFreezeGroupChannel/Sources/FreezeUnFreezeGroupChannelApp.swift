//
//  FreezeUnFreezeGroupChannelApp.swift
//  FreezeUnFreezeGroupChannelSwiftUI
//
//  Operators can freeze a group channel with `freeze()` and unfreeze it with `unfreeze()`.
//  While a channel is frozen (`isFrozen`), only operators can send messages.
//  Members see the change in real time: the message collection reports the updated channel.
//

import SwiftUI
import SwiftUICommonModule
@preconcurrency import SendbirdChatSDK

@main
struct FreezeUnFreezeGroupChannelApp: App {
    init() {
        SampleEnvironment.initializeSendbirdChat()
    }

    var body: some Scene {
        WindowGroup {
            GroupChannelSampleView(title: "Freeze/Unfreeze Channel") { channel in
                GroupChannelView(channel: channel)
                    .groupChannelMenuItems { _ in FreezeMenuItem() }
                    .groupChannelHeader { _ in FrozenBanner() }
                    .groupChannelInput { _ in FrozenAwareMessageInput() }
            }
        }
    }
}

/// Freezes or unfreezes the channel. Only operators see it.
///
/// The views of this sample read the channel from `GroupChannelModel` and its `revision`,
/// because the SDK updates `isFrozen` of the same channel object in place.
struct FreezeMenuItem: View {
    @Environment(GroupChannelModel.self) private var model

    var body: some View {
        let _ = model.revision
        let channel = model.channel
        if channel.myRole == .operator {
            if channel.isFrozen {
                Button("Unfreeze Channel", systemImage: "sun.max") { setFrozen(false) }
            } else {
                Button("Freeze Channel", systemImage: "snowflake") { setFrozen(true) }
            }
        }
    }

    private func setFrozen(_ isFrozen: Bool) {
        Task {
            do {
                if isFrozen {
                    try await model.channel.freeze()
                } else {
                    try await model.channel.unfreeze()
                }
                model.refresh()
            } catch {
                model.error = error
            }
        }
    }
}

/// Shows that the channel is frozen.
struct FrozenBanner: View {
    @Environment(GroupChannelModel.self) private var model

    var body: some View {
        let _ = model.revision
        if model.channel.isFrozen {
            Label("This channel is frozen", systemImage: "snowflake")
                .font(.footnote)
                .foregroundStyle(.blue)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 6)
                .background(.bar)
                .accessibilityIdentifier("channel.frozen")
        }
    }
}

/// The message input, or a notice for members while the channel is frozen. Operators can always send.
struct FrozenAwareMessageInput: View {
    @Environment(GroupChannelModel.self) private var model

    var body: some View {
        let _ = model.revision
        if model.channel.isFrozen, model.channel.myRole != .operator {
            Text("Only operators can send messages while the channel is frozen.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity)
                .padding()
                .background(.bar)
                .accessibilityIdentifier("messageInput.frozen")
        } else {
            MessageInputBar(onSendText: model.sendMessage, onSendFile: model.sendFile)
        }
    }
}

// MARK: - Async wrappers

@MainActor
extension GroupChannel {

    /// Freezes the channel. Only operators can send messages until it is unfrozen.
    func freeze() async throws {
        try await withSendbirdCompletion { completion in
            freeze(completionHandler: completion)
        }
    }

    /// Unfreezes the channel.
    func unfreeze() async throws {
        try await withSendbirdCompletion { completion in
            unfreeze(completionHandler: completion)
        }
    }
}
