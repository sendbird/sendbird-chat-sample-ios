//
//  SampleTabViews.swift
//  SwiftUICommonModule
//

import SwiftUI
@preconcurrency import SendbirdChatSDK

/// The main screen of a group channel sample: the login screen, then the channel list and Settings tabs.
///
/// ```swift
/// @main
/// struct BasicGroupChannelApp: App {
///     init() { SampleEnvironment.initializeSendbirdChat() }
///
///     var body: some Scene {
///         WindowGroup {
///             GroupChannelSampleView(title: "Basic Group Channel")
///         }
///     }
/// }
/// ```
public struct GroupChannelSampleView<ChannelScreen: View>: View {
    let title: String
    let makeQuery: () -> GroupChannelListQuery
    let channelScreen: (GroupChannel) -> ChannelScreen

    /// - Parameters:
    ///   - title: The name of the sample.
    ///   - makeQuery: Builds the query of the channel list.
    ///   - channelScreen: The screen pushed when a channel is selected.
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
    /// A group channel sample with the default channel screen.
    init(title: String, makeQuery: @escaping () -> GroupChannelListQuery = GroupChannelListModel.defaultQuery) {
        self.init(title: title, makeQuery: makeQuery) { GroupChannelView(channel: $0) }
    }
}

/// The main screen of an open channel sample: the login screen, then the channel list and Settings tabs.
public struct OpenChannelSampleView<ChannelScreen: View>: View {
    let title: String
    let source: @MainActor (String) -> PageSource<OpenChannel>
    let channelScreen: (OpenChannel) -> ChannelScreen

    /// - Parameters:
    ///   - title: The name of the sample.
    ///   - source: The channels to list for a search text.
    ///   - channelScreen: The screen pushed when a channel is selected.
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
    /// An open channel sample with the default channel screen.
    init(title: String, source: @escaping @MainActor (_ searchText: String) -> PageSource<OpenChannel> = { .openChannels(named: $0) }) {
        self.init(title: title, source: source) { OpenChannelView(channel: $0) }
    }
}
