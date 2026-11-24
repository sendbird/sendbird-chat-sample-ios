//
//  CopyMessageOpenChannelApp.swift
//  CopyMessageOpenChannelSwiftUI
//
//  Copies a user or file message to another open channel with `copyUserMessage(_:toTargetChannel:)`
//  and `copyFileMessage(_:toTargetChannel:)`. The copy is a new message sent by the current user.
//

import SwiftUI
import SwiftUICommonModule
@preconcurrency import SendbirdChatSDK

@main
struct CopyMessageOpenChannelApp: App {
    init() {
        SampleEnvironment.initializeSendbirdChat()
    }

    var body: some Scene {
        WindowGroup {
            CopyMessageSampleView()
        }
    }
}

/// A message to copy, and the channel it comes from.
struct CopyRequest {
    let message: BaseMessage
    let sourceChannel: BaseChannel
}

/// The open channel sample with a "Copy to Channel" action on messages.
struct CopyMessageSampleView: View {
    /// The message being copied. The channel picker is shown while it is set.
    @State private var copyRequest: CopyRequest?

    var body: some View {
        OpenChannelSampleView(title: "Copy Message")
            .messageMenuItems { message in
                CopyMenuItem(message: message) { copyRequest = $0 }
            }
            .sheet(isPresented: Binding(get: { copyRequest != nil }, set: { if $0 == false { copyRequest = nil } })) {
                if let copyRequest {
                    CopyMessageView(request: copyRequest)
                }
            }
    }
}

/// The context menu item that starts copying one of the current user's sent user or file messages.
struct CopyMenuItem: View {
    let message: BaseMessage
    let onCopy: (CopyRequest) -> Void
    @Environment(OpenChannelModel.self) private var model

    var body: some View {
        // The Sendbird docs describe copying the user's own messages.
        if message.isMine, message.sendingStatus == .succeeded, message is UserMessage || message is FileMessage {
            Button("Copy to Channel", systemImage: "arrowshape.turn.up.right") {
                onCopy(CopyRequest(message: message, sourceChannel: model.channel))
            }
        }
    }
}

/// Picks the open channel to copy the message to, then copies it.
struct CopyMessageView: View {
    let request: CopyRequest
    @Environment(\.dismiss) private var dismiss
    @State private var searchText = ""
    @State private var channels = PagedListModel<OpenChannel> { .openChannels() }
    @State private var copiedTo: OpenChannel?
    @State private var error: Error?

    var body: some View {
        NavigationStack {
            List {
                // The SDK doesn't report the user's own new messages back to the device that sent them,
                // so a copy into the current channel would not show up there: the picker leaves it out.
                ForEach(channels.items.filter { $0.channelURL != request.sourceChannel.channelURL }, id: \.channelURL) { channel in
                    Button {
                        Task { await copy(to: channel) }
                    } label: {
                        HStack(spacing: 12) {
                            AvatarView(url: channel.coverURL, name: channel.displayName, size: 36)
                            Text(channel.displayName)
                        }
                    }
                    .accessibilityIdentifier("copyTarget.\(channel.displayName)")
                }
                if channels.hasNext {
                    ProgressView()
                        .frame(maxWidth: .infinity)
                        .task { await channels.loadNextPage() }
                }
            }
            .listStyle(.plain)
            .navigationTitle("Copy to Channel")
            .navigationBarTitleDisplayMode(.inline)
            .searchable(text: $searchText, placement: .navigationBarDrawer(displayMode: .always), prompt: "Search by channel name")
            .task(id: searchText) {
                if searchText.isEmpty == false { try? await Task.sleep(for: .milliseconds(300)) }
                guard Task.isCancelled == false else { return }
                let name = searchText
                channels = PagedListModel { .openChannels(named: name) }
                await channels.reload()
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
            .alert("Message Copied", isPresented: Binding(get: { copiedTo != nil }, set: { if $0 == false { dismiss() } })) {
                Button("OK") { dismiss() }
            } message: {
                Text("The message was copied to \(copiedTo?.displayName ?? "the channel").")
            }
            .errorAlert($error)
        }
    }

    /// Copies the message to the target channel. Copying sends a new message to the target,
    /// and only participants can send messages to an open channel, so the user enters the target
    /// for the copy, then exits it.
    private func copy(to target: OpenChannel) async {
        do {
            try await target.enter()
            if let userMessage = request.message as? UserMessage {
                _ = try await request.sourceChannel.copyUserMessage(userMessage, to: target)
            } else if let fileMessage = request.message as? FileMessage {
                _ = try await request.sourceChannel.copyFileMessage(fileMessage, to: target)
            }
            copiedTo = target
        } catch {
            self.error = error
        }
        try? await target.exit()
    }
}

// MARK: - Async wrappers

@MainActor
extension BaseChannel {

    /// Copies a user message to another channel and returns the new message.
    func copyUserMessage(_ message: UserMessage, to target: BaseChannel) async throws -> UserMessage {
        try await withSendbirdResult { completion in
            _ = copyUserMessage(message, toTargetChannel: target, completionHandler: completion)
        }
    }

    /// Copies a file message to another channel and returns the new message.
    func copyFileMessage(_ message: FileMessage, to target: BaseChannel) async throws -> FileMessage {
        try await withSendbirdResult { completion in
            _ = copyFileMessage(message, toTargetChannel: target, completionHandler: completion)
        }
    }
}
