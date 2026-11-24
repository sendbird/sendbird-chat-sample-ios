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

/// The group channel sample with Hide and Archive swipe actions, and a toolbar button that lists the hidden channels.
struct HideOrArchiveSampleView: View {
    @State private var isShowingHiddenChannels = false
    @State private var error: Error?

    var body: some View {
        GroupChannelSampleView(title: "Hide or Archive Channels", makeQuery: Self.unhiddenChannelsQuery)
            .groupChannelSwipeActions { channel in
                Button("Hide", systemImage: "eye.slash") {
                    hide(channel, allowAutoUnhide: true)
                }
                .tint(.gray)
                Button("Archive", systemImage: "archivebox") {
                    hide(channel, allowAutoUnhide: false)
                }
                .tint(.orange)
            }
            .groupChannelListToolbarItems {
                Button("Hidden Channels", systemImage: "archivebox") { isShowingHiddenChannels = true }
                    .accessibilityIdentifier("hiddenChannels.show")
            }
            .sheet(isPresented: $isShowingHiddenChannels) {
                NavigationStack {
                    HiddenChannelListView()
                        .toolbar {
                            ToolbarItem(placement: .confirmationAction) {
                                Button("Done") { isShowingHiddenChannels = false }
                                    .accessibilityIdentifier("sheet.done")
                            }
                        }
                }
            }
            .errorAlert($error)
    }

    /// The channels of the current user that are not hidden, ordered by their latest message.
    nonisolated static func unhiddenChannelsQuery() -> GroupChannelListQuery {
        GroupChannel.createMyGroupChannelListQuery {
            $0.order = .latestLastMessage
            $0.limit = 20
            $0.includeEmptyChannel = true
            $0.channelHiddenStateFilter = .unhiddenOnly
        }
    }

    /// Hides the channel from the current user's list. The list's collection removes it
    /// when the server's channel-hidden event arrives.
    private func hide(_ channel: GroupChannel, allowAutoUnhide: Bool) {
        Task {
            do {
                try await channel.hide(hidePreviousMessages: false, allowAutoUnhide: allowAutoUnhide)
            } catch {
                self.error = error
            }
        }
    }
}

/// The hidden and archived channels of the current user. Unhide puts a channel back in the channel list.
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
            ForEach(model.channels, id: \.channelURL) { channel in
                GroupChannelRow(channel: channel) { channel in
                    AnyView(HiddenStateLabel(channel: channel))
                }
                .id(model.revision)
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("hiddenChannel.\(channel.title)")
                .swipeActions {
                    Button("Unhide", systemImage: "eye") {
                        Task {
                            do {
                                try await channel.unhide()
                                await model.reload()
                            } catch {
                                model.error = error
                            }
                        }
                    }
                    .tint(.blue)
                }
            }
            if model.hasNext {
                ProgressView()
                    .frame(maxWidth: .infinity)
                    .task { await model.loadNextPage() }
            }
        }
        .listStyle(.plain)
        .overlay {
            if model.channels.isEmpty, model.isLoading == false {
                EmptyStateView("No Hidden Channels", systemImage: "archivebox")
            }
        }
        .navigationTitle("Hidden Channels")
        .navigationBarTitleDisplayMode(.inline)
        .refreshable { await model.reload() }
        .task { await model.reload() }
        .onDisappear { model.dispose() }
        .errorAlert($model.error)
    }
}

/// Shows whether a hidden channel comes back with a new message (hidden) or not (archived).
struct HiddenStateLabel: View {
    let channel: GroupChannel

    var body: some View {
        // `hiddenPreventAutoUnhide` is an archived channel, `hiddenAllowAutoUnhide` a hidden one.
        let isArchived = channel.hiddenState == .hiddenPreventAutoUnhide
        Label(isArchived ? "Archived" : "Hidden", systemImage: isArchived ? "archivebox" : "eye.slash")
            .font(.caption)
            .foregroundStyle(.secondary)
    }
}

// MARK: - Async wrappers

@MainActor
extension GroupChannel {

    /// Hides the channel from the current user's channel list.
    /// - Parameters:
    ///   - hidePreviousMessages: Whether the messages sent before hiding are hidden too.
    ///   - allowAutoUnhide: Whether a new message unhides the channel. `false` archives the channel.
    func hide(hidePreviousMessages: Bool, allowAutoUnhide: Bool) async throws {
        try await withSendbirdCompletion { completion in
            hide(hidePreviousMessages: hidePreviousMessages, allowAutoUnhide: allowAutoUnhide, completionHandler: completion)
        }
    }

    /// Puts a hidden or archived channel back in the channel list.
    func unhide() async throws {
        try await withSendbirdCompletion { completion in
            unhide(completionHandler: completion)
        }
    }
}
