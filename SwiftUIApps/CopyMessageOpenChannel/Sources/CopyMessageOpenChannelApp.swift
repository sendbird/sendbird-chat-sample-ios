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

struct CopyRequest: Identifiable {
    let id = UUID()
    let message: BaseMessage
    let sourceChannel: BaseChannel
}

struct CopyMessageSampleView: View {
    @State private var copyRequest: CopyRequest?

    var body: some View {
        OpenChannelSampleView(title: "Copy Message")
            .messageMenuItems { message in
                CopyMenuItem(message: message) { copyRequest = $0 }
            }
            .sheet(item: $copyRequest) { request in
                CopyMessageView(request: request)
            }
    }
}

struct CopyMenuItem: View {
    let message: BaseMessage
    let onCopy: (CopyRequest) -> Void
    @Environment(\.messageRevision) private var revision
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

struct CopyMessageView: View {
    let request: CopyRequest
    @Environment(\.dismiss) private var dismiss
    @State private var searchText = ""
    /// Created in `.task(id:)`: an initial model would load the first page from the progress row, then again when the task replaces it.
    @State private var channels: PagedListModel<OpenChannel>?
    @State private var isCopying = false
    @State private var copiedTo: OpenChannel?
    @State private var error: Error?

    var body: some View {
        NavigationStack {
            List {
                // The SDK doesn't report the user's own new messages back to the device that sent them,
                // so a copy into the current channel would not show up there: the picker leaves it out.
                ForEach((channels?.items ?? []).filter { $0.channelURL != request.sourceChannel.channelURL }, id: \.channelURL) { channel in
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
                if channels?.hasNext ?? true {
                    ProgressView()
                        .frame(maxWidth: .infinity)
                        .task { await channels?.loadNextPage() }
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
                let model = PagedListModel<OpenChannel> { .openChannels(named: name) }
                channels = model
                await model.reload()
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

    /// A copy is a new message in the target, and only participants can send to an open channel,
    /// so the user enters the target for the copy, then exits it.
    private func copy(to target: OpenChannel) async {
        guard isCopying == false else { return }
        isCopying = true
        defer { isCopying = false }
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
