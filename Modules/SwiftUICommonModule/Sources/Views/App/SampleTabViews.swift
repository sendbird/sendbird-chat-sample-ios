//
//  SampleTabViews.swift
//  SwiftUICommonModule
//

import SwiftUI
@preconcurrency import SendbirdChatSDK

public struct GroupChannelSampleView<ChannelScreen: View>: View {
    let title: String
    let makeQuery: () -> GroupChannelListQuery
    let channelScreen: (GroupChannel) -> ChannelScreen

    public init(
        title: String,
        makeQuery: @escaping () -> GroupChannelListQuery = GroupChannelListModel.defaultQuery,
        @ViewBuilder channelScreen: @escaping (GroupChannel) -> ChannelScreen
    ) {
        self.title = title
        self.makeQuery = makeQuery
        self.channelScreen = channelScreen
    }

    public var body: some View {
        SampleRootView(title: title) {
            GroupChannelTabs(makeQuery: makeQuery, channelScreen: channelScreen)
        }
    }
}

/// The navigation path of the group channel tab. In the environment, the channel list opens the channel it creates.
@MainActor
@Observable
public final class GroupChannelNavigation {
    public var path: [ChannelRoute<GroupChannel>] = []

    public init() { }

    public func open(_ channel: GroupChannel) {
        path.append(ChannelRoute(channel))
    }
}

/// Inside `SampleRootView`, so the navigation path goes away with the connected user.
private struct GroupChannelTabs<ChannelScreen: View>: View {
    let makeQuery: () -> GroupChannelListQuery
    let channelScreen: (GroupChannel) -> ChannelScreen
    @State private var navigation = GroupChannelNavigation()

    var body: some View {
        TabView {
            Tab("Channels", systemImage: "bubble.left.and.bubble.right") {
                NavigationStack(path: $navigation.path) {
                    GroupChannelListView(makeQuery: makeQuery)
                        .navigationDestination(for: ChannelRoute<GroupChannel>.self) { channelScreen($0.channel) }
                }
                .environment(navigation)
            }
            Tab("Settings", systemImage: "gearshape") {
                SettingsView()
            }
        }
    }
}

public extension GroupChannelSampleView where ChannelScreen == GroupChannelView {
    init(title: String, makeQuery: @escaping () -> GroupChannelListQuery = GroupChannelListModel.defaultQuery) {
        self.init(title: title, makeQuery: makeQuery) { GroupChannelView(channel: $0) }
    }
}

public struct OpenChannelSampleView<ChannelScreen: View>: View {
    let title: String
    let source: @MainActor (String) -> PageSource<OpenChannel>
    let channelScreen: (OpenChannel) -> ChannelScreen

    public init(
        title: String,
        source: @escaping @MainActor (_ searchText: String) -> PageSource<OpenChannel> = { .openChannels(named: $0) },
        @ViewBuilder channelScreen: @escaping (OpenChannel) -> ChannelScreen
    ) {
        self.title = title
        self.source = source
        self.channelScreen = channelScreen
    }

    public var body: some View {
        SampleRootView(title: title) {
            TabView {
                Tab("Channels", systemImage: "bubble.left.and.bubble.right") {
                    NavigationStack {
                        OpenChannelListView(source: source)
                            .navigationDestination(for: ChannelRoute<OpenChannel>.self) { channelScreen($0.channel) }
                    }
                }
                Tab("Settings", systemImage: "gearshape") {
                    SettingsView()
                }
            }
        }
    }
}

public extension OpenChannelSampleView where ChannelScreen == OpenChannelView {
    init(title: String, source: @escaping @MainActor (_ searchText: String) -> PageSource<OpenChannel> = { .openChannels(named: $0) }) {
        self.init(title: title, source: source) { OpenChannelView(channel: $0) }
    }
}
