//
//  SampleCustomization.swift
//  SwiftUICommonModule
//
//  Feature samples add their feature to the shared screens with these modifiers,
//  for example `.messageAccessory(ReactionBarAccessory())` with
//
//      struct ReactionBarAccessory: ContentProvider {
//          func makeBody(_ item: MessageItem) -> some View { ReactionBar(item: item) }
//      }
//
//  or `.groupChannelHeader(TypingIndicatorView())`.
//  Providers are `Equatable` values: they store only plain values such as enums and strings, and the views they
//  return read state and actions from `@Observable` models in the environment. They don't store SDK objects, which the
//  SDK updates in place: a provider that keeps one compares equal to itself after a change, so the change doesn't redraw
//  its views. The message and channel-row providers receive the object with its version, so the views they return
//  redraw when it changes. Views in a channel screen that show what changes in the channel read `channel` of the model
//  in the environment, `@Environment(GroupChannelModel.self)` or `@Environment(OpenChannelModel.self)`.
//

import SwiftUI
@preconcurrency import SendbirdChatSDK

/// Makes the view that a shared screen shows for each message, channel or channel row.
///
/// It is `Equatable` because SwiftUI skips redrawing the rows only when the provider compares equal.
public protocol ContentProvider<Value>: Equatable {
    associatedtype Value
    associatedtype Body: View
    @MainActor @ViewBuilder func makeBody(_ value: Value) -> Body
}

extension ContentProvider {
    func isEqual(to other: any ContentProvider<Value>) -> Bool {
        (other as? Self) == self
    }
}

/// SwiftUI never treats an `any ContentProvider` in the environment as equal, so the environment stores this box.
struct AnyContentProvider<Value>: Equatable {
    let base: any ContentProvider<Value>

    static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.base.isEqual(to: rhs.base)
    }

    @MainActor func body(_ value: Value) -> AnyView {
        AnyView(base.makeBody(value))
    }
}

extension EnvironmentValues {
    /// `nil` shows `MessageBubble`.
    @Entry var messageContent: AnyContentProvider<MessageItem>?
    @Entry var messageAccessory: AnyContentProvider<MessageItem>?
    @Entry var messageMenuItems: AnyContentProvider<MessageItem>?
    @Entry var replacesDefaultMessageMenuItems = false
    @Entry var groupChannelMenuItems: AnyContentProvider<GroupChannel>?
    @Entry var openChannelMenuItems: AnyContentProvider<OpenChannel>?
    @Entry var groupChannelHeader: (any View)?
    @Entry var openChannelHeader: (any View)?
    @Entry var groupChannelInput: (any View)?
    @Entry var openChannelInput: (any View)?
    @Entry var groupChannelRowAccessory: AnyContentProvider<ChannelItem>?
    @Entry var groupChannelSwipeActions: AnyContentProvider<GroupChannel>?
    @Entry var groupChannelListToolbarItems: (any View)?
    @Entry var openChannelListToolbarItems: (any View)?
    @Entry var groupChannelCreateParamsConfiguration: (any GroupChannelCreateParamsConfiguring)?
    @Entry var settingsSections: (any View)?
    @Entry var disconnectPreparation: (any DisconnectPreparing)?
}

/// Sets up the parameters of the group channels that the user creates in the channel list.
public protocol GroupChannelCreateParamsConfiguring {
    @MainActor func configure(_ params: GroupChannelCreateParams)
}

/// Does the work that needs the connection, such as unregistering the push token, when the user disconnects in Settings.
public protocol DisconnectPreparing: AnyObject {
    /// If it throws, the user stays connected and sees the error.
    @MainActor func prepareToDisconnect() async throws
}

public extension View {

    func messageContent(_ provider: some ContentProvider<MessageItem>) -> some View {
        environment(\.messageContent, AnyContentProvider(base: provider))
    }

    func messageAccessory(_ provider: some ContentProvider<MessageItem>) -> some View {
        environment(\.messageAccessory, AnyContentProvider(base: provider))
    }

    /// Removes the message accessory set by an outer view.
    func messageAccessoryHidden() -> some View {
        environment(\.messageAccessory, nil)
    }

    /// - Parameter replacingDefaults: Whether the items replace the default Copy, Resend, Edit and Delete items.
    func messageMenuItems(replacingDefaults: Bool = false, _ provider: some ContentProvider<MessageItem>) -> some View {
        environment(\.messageMenuItems, AnyContentProvider(base: provider))
            .environment(\.replacesDefaultMessageMenuItems, replacingDefaults)
    }

    func groupChannelMenuItems(_ provider: some ContentProvider<GroupChannel>) -> some View {
        environment(\.groupChannelMenuItems, AnyContentProvider(base: provider))
    }

    func openChannelMenuItems(_ provider: some ContentProvider<OpenChannel>) -> some View {
        environment(\.openChannelMenuItems, AnyContentProvider(base: provider))
    }

    func groupChannelHeader(_ header: some View) -> some View {
        environment(\.groupChannelHeader, header)
    }

    func openChannelHeader(_ header: some View) -> some View {
        environment(\.openChannelHeader, header)
    }

    /// Use `@Environment(GroupChannelModel.self)` in the view to send messages.
    func groupChannelInput(_ input: some View) -> some View {
        environment(\.groupChannelInput, input)
    }

    /// Use `@Environment(OpenChannelModel.self)` in the view to send messages.
    func openChannelInput(_ input: some View) -> some View {
        environment(\.openChannelInput, input)
    }

    func groupChannelRowAccessory(_ provider: some ContentProvider<ChannelItem>) -> some View {
        environment(\.groupChannelRowAccessory, AnyContentProvider(base: provider))
    }

    func groupChannelSwipeActions(_ provider: some ContentProvider<GroupChannel>) -> some View {
        environment(\.groupChannelSwipeActions, AnyContentProvider(base: provider))
    }

    func groupChannelListToolbarItems(_ items: some View) -> some View {
        environment(\.groupChannelListToolbarItems, items)
    }

    func openChannelListToolbarItems(_ items: some View) -> some View {
        environment(\.openChannelListToolbarItems, items)
    }

    func groupChannelCreateParams(configuredBy configuration: some GroupChannelCreateParamsConfiguring) -> some View {
        environment(\.groupChannelCreateParamsConfiguration, configuration)
    }

    func settingsSections(_ sections: some View) -> some View {
        environment(\.settingsSections, sections)
    }

    func disconnectPreparation(_ preparation: some DisconnectPreparing) -> some View {
        environment(\.disconnectPreparation, preparation)
    }
}
