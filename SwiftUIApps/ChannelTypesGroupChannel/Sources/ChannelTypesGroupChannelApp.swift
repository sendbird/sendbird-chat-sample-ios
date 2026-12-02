//
//  ChannelTypesGroupChannelApp.swift
//  ChannelTypesGroupChannelSwiftUI
//
//  Group channels come in three types, chosen with `GroupChannelCreateParams`:
//  - private (default): only invited users can join.
//  - public (`isPublic`): anyone can find and join the channel.
//  - super (`isSuper`): for a very large number of members. Independent of `isPublic`, so a Supergroup
//    can also be public; this sample creates private ones. Supergroups must be enabled for your
//    application: the public sample application rejects them.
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

struct ChannelTypesSampleView: View {
    @State private var newChannelType = GroupChannelType.private

    var body: some View {
        GroupChannelSampleView(title: "Channel Types")
            .groupChannelListToolbarItems(NewChannelTypeMenu(selection: $newChannelType))
            .groupChannelCreateParams(configuredBy: newChannelType)
            .groupChannelRowAccessory(ChannelTypeRowAccessory())
    }
}

struct NewChannelTypeMenu: View {
    @Binding var selection: GroupChannelType

    var body: some View {
        Menu {
            Picker("New Channel Type", selection: $selection) {
                ForEach(GroupChannelType.allCases, id: \.self) { type in
                    Label(type.title, systemImage: type.systemImage)
                }
            }
        } label: {
            Label("New: \(selection.title)", systemImage: selection.systemImage)
                .labelStyle(.titleAndIcon)
        }
    }
}

struct ChannelTypeRowAccessory: ContentProvider {
    func makeBody(_ item: ChannelItem) -> some View {
        let type = GroupChannelType(item.channel)
        Label(type.title, systemImage: type.systemImage)
            .font(.caption)
            .foregroundStyle(.secondary)
    }
}

enum GroupChannelType: CaseIterable, GroupChannelCreateParamsConfiguring {
    case `private`
    case `public`
    case `super`

    init(_ channel: GroupChannel) {
        if channel.isSuper {
            self = .super
        } else if channel.isPublic {
            self = .public
        } else {
            self = .private
        }
    }

    func configure(_ params: GroupChannelCreateParams) {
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
