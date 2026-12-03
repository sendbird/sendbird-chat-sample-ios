//
//  DeleteMessageOpenChannelApp.swift
//  DeleteMessageOpenChannelSwiftUI
//
//  Deletes a sent message for every participant with `deleteMessage(_:)`, and listens to
//  `channel(_:messageWasDeleted:)` to learn when someone deletes a message of the channel.
//

import SwiftUI
import SwiftUICommonModule
@preconcurrency import SendbirdChatSDK

@main
struct DeleteMessageOpenChannelApp: App {
    init() {
        SampleEnvironment.initializeSendbirdChat()
    }

    var body: some Scene {
        WindowGroup {
            OpenChannelSampleView(title: "Delete Message") { channel in
                DeleteMessageChannelView(channel: channel)
            }
        }
    }
}

/// `deleteMessage(_:)` deletes a sent message for every participant: there is no way to delete it only for
/// the current user. A failed message exists only on this device, so Delete removes it from the list.
struct DeleteMessageChannelView: View {
    let channel: OpenChannel
    @State private var deletions: MessageDeletionModel
    @State private var presenter = DeleteMessagePresenter()
    @State private var isNoticeVisible = false
    @State private var error: (any Error)?

    init(channel: OpenChannel) {
        self.channel = channel
        _deletions = State(initialValue: MessageDeletionModel(channelURL: channel.channelURL))
    }

    var body: some View {
        OpenChannelView(channel: channel)
            .messageMenuItems(replacingDefaults: true, DeleteMessageMenu())
            .openChannelHeader(DeletionNotice(isVisible: isNoticeVisible))
            .environment(presenter)
            .confirmationDialog(
                "Delete this message for everyone?",
                isPresented: $presenter.pendingDeletion.isPresent,
                titleVisibility: .visible,
                presenting: presenter.pendingDeletion
            ) { item in
                Button("Delete for Everyone", role: .destructive) {
                    Task { await delete(item.message) }
                }
            }
            .onAppear { deletions.start() }
            .task(id: deletions.deletionCount) {
                guard deletions.deletionCount > 0 else { return }
                isNoticeVisible = true
                do {
                    try await Task.sleep(for: .seconds(8))
                    isNoticeVisible = false
                } catch {
                    // A newer deletion restarted the timer, or the view disappeared: the state stays as it is.
                }
            }
            .errorAlert($error)
    }

    /// Every participant, including the current user, receives `channel(_:messageWasDeleted:)`,
    /// which removes the message from `OpenChannelModel`.
    private func delete(_ message: BaseMessage) async {
        do {
            try await channel.deleteMessage(message)
        } catch {
            self.error = error
        }
    }
}

@MainActor
@Observable
final class DeleteMessagePresenter {
    var pendingDeletion: MessageItem?
}

struct DeleteMessageMenu: ContentProvider {
    func makeBody(_ item: MessageItem) -> some View {
        DeleteMessageMenuItems(item: item)
    }
}

/// Replaces the default items, whose Delete would duplicate the sample's own.
struct DeleteMessageMenuItems: View {
    let item: MessageItem
    @Environment(OpenChannelModel.self) private var model
    @Environment(DeleteMessagePresenter.self) private var presenter

    var body: some View {
        let message = item.message
        if message.message.isEmpty == false {
            Button("Copy", systemImage: "doc.on.doc") { UIPasteboard.general.string = message.message }
        }
        if message.isMine {
            switch message.sendingStatus {
            case .succeeded:
                Button("Delete", systemImage: "trash", role: .destructive) { presenter.pendingDeletion = item }
            case .failed:
                Button("Resend", systemImage: "arrow.clockwise") { Task { await model.resend(message) } }
                Button("Delete", systemImage: "trash", role: .destructive) { Task { await model.delete(message) } }
            default:
                EmptyView()
            }
        }
    }
}

struct DeletionNotice: View {
    let isVisible: Bool

    var body: some View {
        VStack(spacing: 0) {
            if isVisible {
                Label("A message was deleted", systemImage: "trash")
                    .font(.footnote)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(.thinMaterial, in: .capsule)
                    .padding(.bottom, 4)
                    .transition(.opacity)
            }
        }
        .animation(.default, value: isVisible)
    }
}

@MainActor
@Observable
final class MessageDeletionModel {
    /// Increases when anyone deletes a message of the channel.
    private(set) var deletionCount = 0

    @ObservationIgnored private let events = MessageDeletionEvents()
    @ObservationIgnored private let identifier = "MessageDeletionModel.\(UUID().uuidString)"

    init(channelURL: String) {
        events.channelURL = channelURL
        events.onDelete = { [weak self] in self?.deletionCount += 1 }
    }

    isolated deinit {
        SendbirdChat.removeChannelDelegate(forIdentifier: identifier)
    }

    func start() {
        SendbirdChat.addChannelDelegate(events, identifier: identifier)
    }
}

/// The SDK calls delegates on the main queue by default.
@MainActor
final class MessageDeletionEvents: NSObject, @preconcurrency OpenChannelDelegate {
    var channelURL = ""
    var onDelete: () -> Void = { }

    func channel(_ channel: BaseChannel, messageWasDeleted messageId: Int64) {
        guard channel.channelURL == channelURL else { return }
        onDelete()
    }
}
