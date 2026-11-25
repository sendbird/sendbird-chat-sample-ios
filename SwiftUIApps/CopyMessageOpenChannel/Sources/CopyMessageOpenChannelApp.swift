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

struct CopyMessageSampleView: View {
    var body: some View {
        OpenChannelSampleView(title: "Copy Message") { channel in
            CopyMessageChannelView(channel: channel)
        }
    }
}

struct CopyMessageChannelView: View {
    let channel: OpenChannel
    @State private var copyingMessage: MessageItem?

    var body: some View {
        OpenChannelView(channel: channel)
            .messageMenuItems { item in
                CopyMenuItem(item: item) { copyingMessage = $0 }
            }
            .sheet(item: $copyingMessage) { item in
                CopyMessageView(message: item.message, sourceChannel: channel)
            }
    }
}

struct CopyMenuItem: View {
    let item: MessageItem
    let onCopy: (MessageItem) -> Void

    var body: some View {
        let message = item.message
        // The Sendbird docs describe copying the user's own messages.
        if message.isMine, message.sendingStatus == .succeeded, message is UserMessage || message is FileMessage {
            Button("Copy to Channel", systemImage: "arrowshape.turn.up.right") { onCopy(item) }
        }
    }
}

struct CopyMessageView: View {
    let message: BaseMessage
    let sourceChannel: OpenChannel
    @Environment(\.dismiss) private var dismiss
    @State private var searchText = ""
    @State private var channels = PagedListModel<OpenChannel> { .openChannels() }
    @State private var isCopying = false
    @State private var copiedTo: OpenChannel?
    @State private var error: (any Error)?

    var body: some View {
        NavigationStack {
            List {
                // The SDK doesn't report the user's own new messages back to the device that sent them,
                // so a copy into the current channel would not show up there: the picker leaves it out.
                ForEach(channels.items.filter { $0.channelURL != sourceChannel.channelURL }, id: \.channelURL) { channel in
                    Button {
                        Task { await copy(to: channel) }
                    } label: {
                        HStack(spacing: 12) {
                            AvatarView(url: channel.coverURL, name: channel.displayName, size: 36)
                            Text(channel.displayName)
                        }
                    }
                    .disabled(isCopying)
                    .accessibilityIdentifier("copyTarget.\(channel.displayName)")
                }
                // The first page comes from `.task(id: searchText)`.
                if channels.hasNext, channels.items.isEmpty == false {
                    ProgressView()
                        .frame(maxWidth: .infinity)
                        .task(id: channels.items.count) { await channels.loadNextPage() }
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
                await channels.reload { .openChannels(named: name) }
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
            .alert(
                "Message Copied",
                isPresented: Binding(get: { copiedTo != nil }, set: { if $0 == false { copiedTo = nil } }),
                presenting: copiedTo
            ) { _ in
                Button("OK") { dismiss() }
            } message: { channel in
                Text("The message was copied to \(channel.displayName).")
            }
            .errorAlert($error)
        }
    }

    /// A copy is a new message in the target, and only participants can send to an open channel,
    /// so the user enters the target for the copy, then exits it.
    private func copy(to target: OpenChannel) async {
        guard isCopying == false else { return }
        isCopying = true
        defer { isCopying = false }
        do {
            try await target.enter()
            if let userMessage = message as? UserMessage {
                _ = try await sourceChannel.copyUserMessage(userMessage, to: target)
            } else if let fileMessage = message as? FileMessage {
                _ = try await sourceChannel.copyFileMessage(fileMessage, to: target)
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

    func copyUserMessage(_ message: UserMessage, to target: BaseChannel) async throws -> UserMessage {
        try await withSendbirdResult { completion in
            _ = copyUserMessage(message, toTargetChannel: target, completionHandler: completion)
        }
    }

    func copyFileMessage(_ message: FileMessage, to target: BaseChannel) async throws -> FileMessage {
        try await withSendbirdResult { completion in
            _ = copyFileMessage(message, toTargetChannel: target, completionHandler: completion)
        }
    }
}
