//
//  SampleCustomization.swift
//  SwiftUICommonModule
//
//  Feature samples add their feature to the shared screens with these modifiers,
//  for example `.messageAccessory { item in ReactionsView(item: item) }`.
//  The message and channel-row builders receive the object with its version, so the views they return redraw
//  when it changes. The other channel builders receive the channel object, which the SDK updates in place:
//  a view that shows what changes in the channel reads `channel` of the model in the environment instead.
//

import SwiftUI
@preconcurrency import SendbirdChatSDK

public typealias MessageViewBuilder = @MainActor (MessageItem) -> AnyView
public typealias ChannelViewBuilder<Channel> = @MainActor (Channel) -> AnyView
public typealias SectionBuilder = @MainActor () -> AnyView

extension EnvironmentValues {
    /// `nil` shows `MessageBubble`.
    @Entry var messageContent: MessageViewBuilder?
    @Entry var messageAccessory: MessageViewBuilder?
    @Entry var messageMenuItems: MessageViewBuilder?
    @Entry var replacesDefaultMessageMenuItems = false
    @Entry var groupChannelMenuItems: ChannelViewBuilder<GroupChannel>?
    @Entry var openChannelMenuItems: ChannelViewBuilder<OpenChannel>?
    @Entry var groupChannelHeader: ChannelViewBuilder<GroupChannel>?
    @Entry var openChannelHeader: ChannelViewBuilder<OpenChannel>?
    @Entry var groupChannelInput: ChannelViewBuilder<GroupChannel>?
    @Entry var openChannelInput: ChannelViewBuilder<OpenChannel>?
    @Entry var groupChannelRowAccessory: ChannelViewBuilder<ChannelItem>?
    @Entry var groupChannelSwipeActions: ChannelViewBuilder<GroupChannel>?
    @Entry var groupChannelListToolbarItems: SectionBuilder?
    @Entry var openChannelListToolbarItems: SectionBuilder?
    @Entry var configureGroupChannelCreateParams: (@MainActor (GroupChannelCreateParams) -> Void)?
    @Entry var settingsSections: SectionBuilder?
    @Entry var willDisconnect: (@MainActor () async -> Void)?
    @Entry public var openGroupChannel: (@MainActor (GroupChannel) -> Void)?
}

public extension View {

    func messageContent(@ViewBuilder _ content: @escaping @MainActor (MessageItem) -> some View) -> some View {
        environment(\.messageContent) { AnyView(content($0)) }
    }

    func messageAccessory(@ViewBuilder _ accessory: @escaping @MainActor (MessageItem) -> some View) -> some View {
        environment(\.messageAccessory) { AnyView(accessory($0)) }
    }

    /// - Parameter replacingDefaults: Whether the items replace the default Copy, Resend, Edit and Delete items.
    func messageMenuItems(replacingDefaults: Bool = false, @ViewBuilder _ items: @escaping @MainActor (MessageItem) -> some View) -> some View {
        environment(\.messageMenuItems) { AnyView(items($0)) }
            .environment(\.replacesDefaultMessageMenuItems, replacingDefaults)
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

    func groupChannelRowAccessory(@ViewBuilder _ accessory: @escaping @MainActor (ChannelItem) -> some View) -> some View {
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

    /// Runs when the user disconnects in Settings, before the connection closes.
    func onWillDisconnect(_ action: @escaping @MainActor () async -> Void) -> some View {
        environment(\.willDisconnect, action)
    }
}
