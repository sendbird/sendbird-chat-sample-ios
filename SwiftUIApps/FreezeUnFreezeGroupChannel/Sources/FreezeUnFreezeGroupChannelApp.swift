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
                    .groupChannelHeader { FrozenBanner() }
                    .groupChannelInput { FrozenAwareMessageInput() }
            }
        }
    }
}

/// The views of this sample read `model.channel`, which redraws them when the channel changes,
/// because the SDK updates `isFrozen` of the same channel object in place.
struct FreezeMenuItem: View {
    @Environment(GroupChannelModel.self) private var model

    var body: some View {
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
                model.refreshChannel()
            } catch {
                model.error = error
            }
        }
    }
}

struct FrozenBanner: View {
    @Environment(GroupChannelModel.self) private var model

    var body: some View {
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

struct FrozenAwareMessageInput: View {
    @Environment(GroupChannelModel.self) private var model

    var body: some View {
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
// Async wrappers of the SDK's completion handler methods, written for this sample. The SDK doesn't have these methods.

@MainActor
extension GroupChannel {

    func freeze() async throws {
        try await withSendbirdCompletion { completion in
            freeze(completionHandler: completion)
        }
    }

    func unfreeze() async throws {
        try await withSendbirdCompletion { completion in
            unfreeze(completionHandler: completion)
        }
    }
}
