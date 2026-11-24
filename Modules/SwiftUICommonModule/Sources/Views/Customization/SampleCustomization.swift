//
//  SampleCustomization.swift
//  SwiftUICommonModule
//
//  Feature samples add their feature to the shared screens with these modifiers,
//  for example `.messageAccessory { message in ReactionsView(message: message) }`.
//

import SwiftUI
@preconcurrency import SendbirdChatSDK

public typealias MessageViewBuilder = @MainActor (BaseMessage) -> AnyView
public typealias ChannelViewBuilder<Channel> = @MainActor (Channel) -> AnyView
public typealias SectionBuilder = @MainActor () -> AnyView

extension EnvironmentValues {
    /// `nil` shows `MessageBubble`.
    @Entry var messageContent: MessageViewBuilder?
    @Entry var messageAccessory: MessageViewBuilder?
    @Entry var messageMenuItems: MessageViewBuilder?
    @Entry var groupChannelMenuItems: ChannelViewBuilder<GroupChannel>?
    @Entry var openChannelMenuItems: ChannelViewBuilder<OpenChannel>?
    @Entry var groupChannelHeader: ChannelViewBuilder<GroupChannel>?
    @Entry var openChannelHeader: ChannelViewBuilder<OpenChannel>?
    @Entry var groupChannelInput: ChannelViewBuilder<GroupChannel>?
    @Entry var openChannelInput: ChannelViewBuilder<OpenChannel>?
    @Entry var groupChannelRowAccessory: ChannelViewBuilder<GroupChannel>?
    @Entry var groupChannelSwipeActions: ChannelViewBuilder<GroupChannel>?
    @Entry var groupChannelListToolbarItems: SectionBuilder?
    @Entry var openChannelListToolbarItems: SectionBuilder?
    @Entry var configureGroupChannelCreateParams: (@MainActor (GroupChannelCreateParams) -> Void)?
    @Entry var settingsSections: SectionBuilder?
    @Entry var willDisconnect: (@MainActor () async -> Void)?
    @Entry public var openGroupChannel: (@MainActor (GroupChannel) -> Void)?

    /// The `revision` of the model behind the message list. The SDK updates messages and channels in place, so a view
    /// that keeps one doesn't redraw by itself. Declare this with `@Environment` in a view that shows a message to redraw it
    /// on changes. Unlike `.id(_:)`, this keeps the view's state, such as loaded images and open menus.
    @Entry public var messageRevision = 0
    /// The `revision` of the model behind the channel list. Declare it in a view that shows a channel of the list, like `messageRevision`.
    @Entry public var channelRevision = 0
}

public extension View {

    func messageContent(@ViewBuilder _ content: @escaping @MainActor (BaseMessage) -> some View) -> some View {
        environment(\.messageContent) { AnyView(content($0)) }
    }

    func messageAccessory(@ViewBuilder _ accessory: @escaping @MainActor (BaseMessage) -> some View) -> some View {
        environment(\.messageAccessory) { AnyView(accessory($0)) }
    }

    func messageMenuItems(@ViewBuilder _ items: @escaping @MainActor (BaseMessage) -> some View) -> some View {
        environment(\.messageMenuItems) { AnyView(items($0)) }
    }

    func groupChannelMenuItems(@ViewBuilder _ items: @escaping @MainActor (GroupChannel) -> some View) -> some View {
        environment(\.groupChannelMenuItems) { AnyView(items($0)) }
    }

    func openChannelMenuItems(@ViewBuilder _ items: @escaping @MainActor (OpenChannel) -> some View) -> some View {
        environment(\.openChannelMenuItems) { AnyView(items($0)) }
    }

    func groupChannelHeader(@ViewBuilder _ header: @escaping @MainActor (GroupChannel) -> some View) -> some View {
        environment(\.groupChannelHeader) { AnyView(header($0)) }
    }

    func openChannelHeader(@ViewBuilder _ header: @escaping @MainActor (OpenChannel) -> some View) -> some View {
        environment(\.openChannelHeader) { AnyView(header($0)) }
    }

    /// Use `@Environment(GroupChannelModel.self)` in the view to send messages.
    func groupChannelInput(@ViewBuilder _ input: @escaping @MainActor (GroupChannel) -> some View) -> some View {
        environment(\.groupChannelInput) { AnyView(input($0)) }
    }

    /// Use `@Environment(OpenChannelModel.self)` in the view to send messages.
    func openChannelInput(@ViewBuilder _ input: @escaping @MainActor (OpenChannel) -> some View) -> some View {
        environment(\.openChannelInput) { AnyView(input($0)) }
    }

    func groupChannelRowAccessory(@ViewBuilder _ accessory: @escaping @MainActor (GroupChannel) -> some View) -> some View {
        environment(\.groupChannelRowAccessory) { AnyView(accessory($0)) }
    }

    func groupChannelSwipeActions(@ViewBuilder _ actions: @escaping @MainActor (GroupChannel) -> some View) -> some View {
        environment(\.groupChannelSwipeActions) { AnyView(actions($0)) }
    }

    func groupChannelListToolbarItems(@ViewBuilder _ items: @escaping @MainActor () -> some View) -> some View {
        environment(\.groupChannelListToolbarItems) { AnyView(items()) }
    }

    func openChannelListToolbarItems(@ViewBuilder _ items: @escaping @MainActor () -> some View) -> some View {
        environment(\.openChannelListToolbarItems) { AnyView(items()) }
    }

    func configureGroupChannelCreateParams(_ configure: @escaping @MainActor (GroupChannelCreateParams) -> Void) -> some View {
        environment(\.configureGroupChannelCreateParams, configure)
    }

    func settingsSections(@ViewBuilder _ sections: @escaping @MainActor () -> some View) -> some View {
        environment(\.settingsSections) { AnyView(sections()) }
    }

    /// Sets `ChatSession.willDisconnect` of the sample screens.
    func onWillDisconnect(_ action: @escaping @MainActor () async -> Void) -> some View {
        environment(\.willDisconnect, action)
    }
}
