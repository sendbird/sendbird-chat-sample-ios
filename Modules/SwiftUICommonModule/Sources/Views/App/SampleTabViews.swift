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

    @State private var path: [GroupChannel] = []

    public var body: some View {
        SampleRootView(title: title) {
            TabView {
                Tab("Channels", systemImage: "bubble.left.and.bubble.right") {
                    NavigationStack(path: $path) {
                        GroupChannelListView(makeQuery: makeQuery)
                            .navigationDestination(for: GroupChannel.self, destination: channelScreen)
                    }
                    .environment(\.openGroupChannel) { path.append($0) }
                }
                Tab("Settings", systemImage: "gearshape") {
                    SettingsView()
                }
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
                            .navigationDestination(for: OpenChannel.self, destination: channelScreen)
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
