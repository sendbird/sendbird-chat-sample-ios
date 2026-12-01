//
//  SampleCustomization.swift
//  SwiftUICommonModule
//
//  Feature samples add their feature to the shared screens with these modifiers,
//  for example `.messageAccessory { item in ReactionsView(item: item) }`.
//  The message and channel-row builders receive the object with its version, so the views they return redraw
//  when it changes. Views in a channel screen that show what changes in the channel read `channel` of the model
//  in the environment, `@Environment(GroupChannelModel.self)` or `@Environment(OpenChannelModel.self)`.
//

import SwiftUI
@preconcurrency import SendbirdChatSDK

public typealias MessageViewBuilder = @MainActor (MessageItem) -> AnyView
public typealias ChannelViewBuilder<Channel> = @MainActor (Channel) -> AnyView
public typealias ContentViewBuilder = @MainActor () -> AnyView

extension EnvironmentValues {
    /// `nil` shows `MessageBubble`.
    @Entry var messageContent: MessageViewBuilder?
    @Entry var messageAccessory: MessageViewBuilder?
    @Entry var messageMenuItems: MessageViewBuilder?
    @Entry var replacesDefaultMessageMenuItems = false
    @Entry var groupChannelMenuItems: ChannelViewBuilder<GroupChannel>?
    @Entry var openChannelMenuItems: ChannelViewBuilder<OpenChannel>?
    @Entry var groupChannelHeader: ContentViewBuilder?
    @Entry var openChannelHeader: ContentViewBuilder?
    @Entry var groupChannelInput: ContentViewBuilder?
    @Entry var openChannelInput: ContentViewBuilder?
    @Entry var groupChannelRowAccessory: ChannelViewBuilder<ChannelItem>?
    @Entry var groupChannelSwipeActions: ChannelViewBuilder<GroupChannel>?
    @Entry var groupChannelListToolbarItems: ContentViewBuilder?
    @Entry var openChannelListToolbarItems: ContentViewBuilder?
    @Entry var configureGroupChannelCreateParams: (@MainActor (GroupChannelCreateParams) -> Void)?
    @Entry var settingsSections: ContentViewBuilder?
    @Entry var willDisconnect: (@MainActor () async throws -> Void)?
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

    func groupChannelHeader(@ViewBuilder _ header: @escaping @MainActor () -> some View) -> some View {
        environment(\.groupChannelHeader) { AnyView(header()) }
    }

    func openChannelHeader(@ViewBuilder _ header: @escaping @MainActor () -> some View) -> some View {
        environment(\.openChannelHeader) { AnyView(header()) }
    }

    /// Use `@Environment(GroupChannelModel.self)` in the view to send messages.
    func groupChannelInput(@ViewBuilder _ input: @escaping @MainActor () -> some View) -> some View {
        environment(\.groupChannelInput) { AnyView(input()) }
    }

    /// Use `@Environment(OpenChannelModel.self)` in the view to send messages.
    func openChannelInput(@ViewBuilder _ input: @escaping @MainActor () -> some View) -> some View {
        environment(\.openChannelInput) { AnyView(input()) }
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
    /// If it throws, the user stays connected and sees the error.
    func onWillDisconnect(_ action: @escaping @MainActor () async throws -> Void) -> some View {
        environment(\.willDisconnect, action)
    }
}
