//
//  SampleCustomization.swift
//  SwiftUICommonModule
//
//  Each feature sample adds its feature to the shared screens with these modifiers,
//  for example `.messageAccessory { message in ReactionsView(message: message) }`.
//  The screens read them from the environment, so a modifier applied at the root of the app
//  reaches every screen pushed on the navigation stack.
//

import SwiftUI
@preconcurrency import SendbirdChatSDK

public typealias MessageViewBuilder = @MainActor (BaseMessage) -> AnyView
public typealias ChannelViewBuilder<Channel> = @MainActor (Channel) -> AnyView
public typealias SectionBuilder = @MainActor () -> AnyView

extension EnvironmentValues {
    /// Replaces the content of a message row. `nil` shows `MessageBubble`.
    @Entry var messageContent: MessageViewBuilder?
    /// A view shown under a message, for example reactions or a read receipt.
    @Entry var messageAccessory: MessageViewBuilder?
    /// Extra items of the context menu of a message.
    @Entry var messageMenuItems: MessageViewBuilder?
    /// Extra items of the channel menu in the channel screen's toolbar.
    @Entry var groupChannelMenuItems: ChannelViewBuilder<GroupChannel>?
    @Entry var openChannelMenuItems: ChannelViewBuilder<OpenChannel>?
    /// A view shown above the message input, for example a typing indicator.
    @Entry var groupChannelHeader: ChannelViewBuilder<GroupChannel>?
    @Entry var openChannelHeader: ChannelViewBuilder<OpenChannel>?
    /// Replaces the message input of the channel screen.
    @Entry var groupChannelInput: ChannelViewBuilder<GroupChannel>?
    @Entry var openChannelInput: ChannelViewBuilder<OpenChannel>?
    /// A view shown in a channel row, under the last message.
    @Entry var groupChannelRowAccessory: ChannelViewBuilder<GroupChannel>?
    /// Swipe actions of a channel row, in addition to Leave.
    @Entry var groupChannelSwipeActions: ChannelViewBuilder<GroupChannel>?
    /// Extra toolbar items of the channel list.
    @Entry var groupChannelListToolbarItems: SectionBuilder?
    @Entry var openChannelListToolbarItems: SectionBuilder?
    /// Customizes the parameters used to create a group channel.
    @Entry var configureGroupChannelCreateParams: (@MainActor (GroupChannelCreateParams) -> Void)?
    /// Extra sections of the Settings screen.
    @Entry var settingsSections: SectionBuilder?
    /// Pushes the screen of a group channel, for example right after creating it.
    @Entry public var openGroupChannel: (@MainActor (GroupChannel) -> Void)?
}

public extension View {

    /// Replaces the content of each message row.
    func messageContent(@ViewBuilder _ content: @escaping @MainActor (BaseMessage) -> some View) -> some View {
        environment(\.messageContent) { AnyView(content($0)) }
    }

    /// Shows a view under each message, for example reactions or a read receipt.
    func messageAccessory(@ViewBuilder _ accessory: @escaping @MainActor (BaseMessage) -> some View) -> some View {
        environment(\.messageAccessory) { AnyView(accessory($0)) }
    }

    /// Adds items to the context menu of each message.
    func messageMenuItems(@ViewBuilder _ items: @escaping @MainActor (BaseMessage) -> some View) -> some View {
        environment(\.messageMenuItems) { AnyView(items($0)) }
    }

    /// Adds items to the menu of the group channel screen.
    func groupChannelMenuItems(@ViewBuilder _ items: @escaping @MainActor (GroupChannel) -> some View) -> some View {
        environment(\.groupChannelMenuItems) { AnyView(items($0)) }
    }

    /// Adds items to the menu of the open channel screen.
    func openChannelMenuItems(@ViewBuilder _ items: @escaping @MainActor (OpenChannel) -> some View) -> some View {
        environment(\.openChannelMenuItems) { AnyView(items($0)) }
    }

    /// Shows a view above the message input of the group channel screen.
    func groupChannelHeader(@ViewBuilder _ header: @escaping @MainActor (GroupChannel) -> some View) -> some View {
        environment(\.groupChannelHeader) { AnyView(header($0)) }
    }

    /// Shows a view above the message input of the open channel screen.
    func openChannelHeader(@ViewBuilder _ header: @escaping @MainActor (OpenChannel) -> some View) -> some View {
        environment(\.openChannelHeader) { AnyView(header($0)) }
    }

    /// Replaces the message input of the group channel screen.
    /// Use `@Environment(GroupChannelModel.self)` in the view to send messages.
    func groupChannelInput(@ViewBuilder _ input: @escaping @MainActor (GroupChannel) -> some View) -> some View {
        environment(\.groupChannelInput) { AnyView(input($0)) }
    }

    /// Replaces the message input of the open channel screen.
    /// Use `@Environment(OpenChannelModel.self)` in the view to send messages.
    func openChannelInput(@ViewBuilder _ input: @escaping @MainActor (OpenChannel) -> some View) -> some View {
        environment(\.openChannelInput) { AnyView(input($0)) }
    }

    /// Shows a view in each group channel row.
    func groupChannelRowAccessory(@ViewBuilder _ accessory: @escaping @MainActor (GroupChannel) -> some View) -> some View {
        environment(\.groupChannelRowAccessory) { AnyView(accessory($0)) }
    }

    /// Adds swipe actions to each group channel row.
    func groupChannelSwipeActions(@ViewBuilder _ actions: @escaping @MainActor (GroupChannel) -> some View) -> some View {
        environment(\.groupChannelSwipeActions) { AnyView(actions($0)) }
    }

    /// Adds toolbar items to the group channel list.
    func groupChannelListToolbarItems(@ViewBuilder _ items: @escaping @MainActor () -> some View) -> some View {
        environment(\.groupChannelListToolbarItems) { AnyView(items()) }
    }

    /// Adds toolbar items to the open channel list.
    func openChannelListToolbarItems(@ViewBuilder _ items: @escaping @MainActor () -> some View) -> some View {
        environment(\.openChannelListToolbarItems) { AnyView(items()) }
    }

    /// Customizes the parameters used to create a group channel, for example to make it public or super.
    func configureGroupChannelCreateParams(_ configure: @escaping @MainActor (GroupChannelCreateParams) -> Void) -> some View {
        environment(\.configureGroupChannelCreateParams, configure)
    }

    /// Adds sections to the Settings screen.
    func settingsSections(@ViewBuilder _ sections: @escaping @MainActor () -> some View) -> some View {
        environment(\.settingsSections) { AnyView(sections()) }
    }
}
