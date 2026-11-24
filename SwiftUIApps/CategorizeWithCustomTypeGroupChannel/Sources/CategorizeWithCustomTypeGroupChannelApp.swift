//
//  CategorizeWithCustomTypeGroupChannelApp.swift
//  CategorizeWithCustomTypeGroupChannelSwiftUI
//
//  Categorize group channels with their custom type.
//
//  - Create a channel in a category: set `customType` of `GroupChannelCreateParams`.
//  - List the channels of a category: set `customTypesFilter` of `GroupChannelListQueryParams`.
//  - Read the category of a channel: `GroupChannel.customType`.
//

import SwiftUI
import SwiftUICommonModule
@preconcurrency import SendbirdChatSDK

@main
struct CategorizeWithCustomTypeGroupChannelApp: App {
    init() {
        SampleEnvironment.initializeSendbirdChat()
    }

    var body: some Scene {
        WindowGroup {
            SampleRootView(title: "Categorize Channels") {
                TabView {
                    Tab("Channels", systemImage: "bubble.left.and.bubble.right") {
                        NavigationStack {
                            CategorizedChannelListView()
                                .navigationDestination(for: GroupChannel.self) { GroupChannelView(channel: $0) }
                        }
                    }
                    Tab("Settings", systemImage: "gearshape") {
                        SettingsView()
                    }
                }
            }
        }
    }
}

/// The categories of this sample. A channel stores its category in `customType`.
enum ChannelCategory: String, CaseIterable, Identifiable {
    case school = "School"
    case music = "Music"
    case contacts = "Contacts"
    case people = "People"

    var id: String { rawValue }

    var systemImage: String {
        switch self {
        case .school: "graduationcap"
        case .music: "music.note"
        case .contacts: "person.crop.rectangle.stack"
        case .people: "person.3"
        }
    }
}

/// The channel list filtered by category, with the category of each channel,
/// and a category for the channels you create.
struct CategorizedChannelListView: View {
    @State private var filter: ChannelCategory?
    @State private var newChannelCategory: ChannelCategory = .school

    var body: some View {
        GroupChannelListView { [filter] in
            GroupChannel.createMyGroupChannelListQuery {
                $0.order = .latestLastMessage
                $0.limit = 20
                $0.includeEmptyChannel = true
                if let filter {
                    // Only the channels whose custom type is one of these.
                    $0.customTypesFilter = [filter.rawValue]
                }
            }
        }
        // A new identity creates a new channel collection with the new query.
        .id(filter)
        .groupChannelRowAccessory { channel in
            if let customType = channel.customType, customType.isEmpty == false {
                Label(customType, systemImage: ChannelCategory(rawValue: customType)?.systemImage ?? "tag")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .configureGroupChannelCreateParams { [newChannelCategory] params in
            params.customType = newChannelCategory.rawValue
        }
        .toolbar {
            ToolbarItemGroup(placement: .topBarLeading) {
                Menu {
                    Picker("Show", selection: $filter) {
                        Text("All Categories").tag(ChannelCategory?.none)
                        ForEach(ChannelCategory.allCases) { category in
                            Label(category.rawValue, systemImage: category.systemImage).tag(ChannelCategory?.some(category))
                        }
                    }
                } label: {
                    Image(systemName: filter == nil ? "line.3.horizontal.decrease.circle" : "line.3.horizontal.decrease.circle.fill")
                }
                .accessibilityLabel("Filter")
                .accessibilityIdentifier("channelFilter")

                Menu {
                    Picker("Category of New Channels", selection: $newChannelCategory) {
                        ForEach(ChannelCategory.allCases) { category in
                            Label(category.rawValue, systemImage: category.systemImage).tag(category)
                        }
                    }
                } label: {
                    Label(newChannelCategory.rawValue, systemImage: "tag")
                        .labelStyle(.titleAndIcon)
                }
                .accessibilityLabel("Category of New Channels")
                .accessibilityValue(newChannelCategory.rawValue)
                .accessibilityIdentifier("newChannelCategory")
            }
        }
    }
}
