//
//  HideOrArchiveGroupChannelApp.swift
//  HideOrArchiveGroupChannelSwiftUI
//
//  Removes group channels from the current user's channel list without leaving them:
//  - Hide: `hide(hidePreviousMessages:allowAutoUnhide: true)`. The channel comes back when a new message arrives.
//  - Archive: `hide(hidePreviousMessages:allowAutoUnhide: false)`. The channel stays hidden until `unhide()`.
//  The channel list shows unhidden channels only. Hidden and archived channels are listed with
//  `channelHiddenStateFilter = .hiddenOnly`, where they can be unhidden.
//

import SwiftUI
import SwiftUICommonModule
@preconcurrency import SendbirdChatSDK

@main
struct HideOrArchiveGroupChannelApp: App {
    init() {
        SampleEnvironment.initializeSendbirdChat()
    }

    var body: some Scene {
        WindowGroup {
            HideOrArchiveSampleView()
        }
    }
}

struct HideOrArchiveSampleView: View {
    @State private var isShowingHiddenChannels = false
    @State private var hiding = ChannelHiding()

    var body: some View {
        GroupChannelSampleView(title: "Hide or Archive Channels", makeQuery: Self.unhiddenChannelsQuery)
            .groupChannelSwipeActions(HideSwipeActions())
            .groupChannelListToolbarItems(HiddenChannelsButton(isShowing: $isShowingHiddenChannels))
            .environment(hiding)
            .sheet(isPresented: $isShowingHiddenChannels) {
                NavigationStack {
                    HiddenChannelListView()
                        .toolbar {
                            ToolbarItem(placement: .confirmationAction) {
                                Button("Done") { isShowingHiddenChannels = false }
                            }
                        }
                }
            }
            .errorAlert($hiding.error)
    }

    nonisolated static func unhiddenChannelsQuery() -> GroupChannelListQuery {
        GroupChannel.createMyGroupChannelListQuery {
            $0.order = .latestLastMessage
            $0.limit = 20
            $0.includeEmptyChannel = true
            $0.channelHiddenStateFilter = .unhiddenOnly
        }
    }
}

@MainActor
@Observable
final class ChannelHiding {
    var error: (any Error)?

    /// The list's collection removes the channel when the server's channel-hidden event arrives.
    func hide(_ channel: GroupChannel, allowAutoUnhide: Bool) async {
        do {
            try await channel.hide(hidePreviousMessages: false, allowAutoUnhide: allowAutoUnhide)
        } catch {
            self.error = error
        }
    }
}

struct HideSwipeActions: ContentProvider {
    func makeBody(_ channel: GroupChannel) -> some View {
        HideButton(channel: channel)
        ArchiveButton(channel: channel)
    }
}

struct HideButton: View {
    let channel: GroupChannel
    @Environment(ChannelHiding.self) private var hiding

    var body: some View {
        Button("Hide", systemImage: "eye.slash") {
            Task { await hiding.hide(channel, allowAutoUnhide: true) }
        }
        .tint(.gray)
    }
}

struct ArchiveButton: View {
    let channel: GroupChannel
    @Environment(ChannelHiding.self) private var hiding

    var body: some View {
        Button("Archive", systemImage: "archivebox") {
            Task { await hiding.hide(channel, allowAutoUnhide: false) }
        }
        .tint(.orange)
    }
}

struct HiddenChannelsButton: View {
    @Binding var isShowing: Bool

    var body: some View {
        Button("Hidden Channels", systemImage: "archivebox") { isShowing = true }
    }
}

struct HiddenChannelListView: View {
    @State private var model = GroupChannelListModel {
        GroupChannel.createMyGroupChannelListQuery {
            $0.order = .latestLastMessage
            $0.limit = 20
            $0.includeEmptyChannel = true
            $0.channelHiddenStateFilter = .hiddenOnly
        }
    }

    var body: some View {
        List {
            ForEach(model.items) { item in
                let channel = item.channel
                GroupChannelRow(item: item) { HiddenStateLabel(item: $0) }
                    .accessibilityElement(children: .combine)
                    .swipeActions {
                        // The list's collection removes the channel when the server's channel-changed event arrives.
                        Button("Unhide", systemImage: "eye") {
                            Task {
                                do {
                                    try await channel.unhide()
                                } catch {
                                    model.error = error
                                }
                            }
                        }
                        .tint(.blue)
                    }
            }
            if model.hasNext, model.channels.isEmpty == false {
                NextPageRow(id: model.channels.count, hasFailed: model.hasFailedNextPage, load: model.loadNextPage)
            }
        }
        .listStyle(.plain)
        .overlay {
            if model.hasLoaded, model.channels.isEmpty {
                ContentUnavailableView("No Hidden Channels", systemImage: "archivebox")
            }
        }
        .navigationTitle("Hidden Channels")
        .navigationBarTitleDisplayMode(.inline)
        .refreshable { await model.reload() }
        .task { await model.reload() }
        .errorAlert($model.error)
    }
}

struct HiddenStateLabel: View {
    let item: ChannelItem

    var body: some View {
        // `hiddenPreventAutoUnhide` is an archived channel, `hiddenAllowAutoUnhide` a hidden one.
        let isArchived = item.channel.hiddenState == .hiddenPreventAutoUnhide
        Label(isArchived ? "Archived" : "Hidden", systemImage: isArchived ? "archivebox" : "eye.slash")
            .font(.caption)
            .foregroundStyle(.secondary)
    }
}

// MARK: - Async wrappers
// Async wrappers of the SDK's completion handler methods, written for this sample. The SDK doesn't have these methods.

@MainActor
extension GroupChannel {

    func hide(hidePreviousMessages: Bool, allowAutoUnhide: Bool) async throws {
        try await withSendbirdCompletion { completion in
            hide(hidePreviousMessages: hidePreviousMessages, allowAutoUnhide: allowAutoUnhide, completionHandler: completion)
        }
    }

    func unhide() async throws {
        try await withSendbirdCompletion { completion in
            unhide(completionHandler: completion)
        }
    }
}
