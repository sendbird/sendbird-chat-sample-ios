//
//  ChannelTypesGroupChannelApp.swift
//  ChannelTypesGroupChannelSwiftUI
//
//  Group channels come in three types, chosen with `GroupChannelCreateParams`:
//  - private (default): only invited users can join.
//  - public (`isPublic`): anyone can find and join the channel.
//  - super (`isSuper`): a channel for a very large number of members. `isSuper` is separate from `isPublic`,
//    so a Supergroup can also be public; this sample creates private Supergroups.
//    Supergroups must be enabled for your application: the public sample application rejects them.
//  Pick the type of new channels in the channel list toolbar; each channel row shows its type.
//

import SwiftUI
import SwiftUICommonModule
@preconcurrency import SendbirdChatSDK

@main
struct ChannelTypesGroupChannelApp: App {
    init() {
        SampleEnvironment.initializeSendbirdChat()
    }

    var body: some Scene {
        WindowGroup {
            ChannelTypesSampleView()
        }
    }
}

/// The group channel sample, creating channels of the type picked in the toolbar.
struct ChannelTypesSampleView: View {
    @State private var newChannelType = GroupChannelType.private

    var body: some View {
        GroupChannelSampleView(title: "Channel Types")
            .groupChannelListToolbarItems {
                Menu {
                    Picker("New Channel Type", selection: $newChannelType) {
                        ForEach(GroupChannelType.allCases, id: \.self) { type in
                            Label(type.title, systemImage: type.systemImage)
                        }
                    }
                } label: {
                    Label("New: \(newChannelType.title)", systemImage: newChannelType.systemImage)
                        .labelStyle(.titleAndIcon)
                }
                .accessibilityIdentifier("channelType.menu")
            }
            .configureGroupChannelCreateParams { params in
                newChannelType.apply(to: params)
            }
            .groupChannelRowAccessory { channel in
                let type = GroupChannelType(channel)
                Label(type.title, systemImage: type.systemImage)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
    }
}

/// The types of group channels.
enum GroupChannelType: CaseIterable {
    case `private`
    case `public`
    case `super`

    /// The type of an existing channel.
    init(_ channel: GroupChannel) {
        if channel.isSuper {
            self = .super
        } else if channel.isPublic {
            self = .public
        } else {
            self = .private
        }
    }

    /// Sets the type of the channel to create.
    func apply(to params: GroupChannelCreateParams) {
        switch self {
        case .private:
            params.isPublic = false
        case .public:
            params.isPublic = true
        case .super:
            params.isSuper = true
        }
    }

    var title: String {
        switch self {
        case .private: "Private"
        case .public: "Public"
        case .super: "Super"
        }
    }

    var systemImage: String {
        switch self {
        case .private: "lock"
        case .public: "globe"
        case .super: "person.3"
        }
    }
}
