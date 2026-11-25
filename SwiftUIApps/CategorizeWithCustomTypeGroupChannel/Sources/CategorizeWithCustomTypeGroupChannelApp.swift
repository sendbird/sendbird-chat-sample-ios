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
            CategorizedChannelSampleView()
        }
    }
}

/// `GroupChannelSampleView` keeps the query it's created with, and this sample changes the query with the filter,
/// so it builds the same tabs around its own channel list.
struct CategorizedChannelSampleView: View {
    var body: some View {
        SampleRootView(title: "Categorize Channels") {
            CategorizedChannelTabs()
        }
    }
}

/// Inside `SampleRootView`, so the navigation path goes away with the connected user.
struct CategorizedChannelTabs: View {
    @State private var path: [ChannelRoute<GroupChannel>] = []

    var body: some View {
        TabView {
            Tab("Channels", systemImage: "bubble.left.and.bubble.right") {
                NavigationStack(path: $path) {
                    CategorizedChannelListView()
                        .navigationDestination(for: ChannelRoute<GroupChannel>.self) { GroupChannelView(channel: $0.channel) }
                }
                .environment(\.openGroupChannel) { path.append(ChannelRoute($0)) }
            }
            Tab("Settings", systemImage: "gearshape") {
                SettingsView()
            }
        }
    }
}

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
                    $0.customTypesFilter = [filter.rawValue]
                }
            }
        }
        // A new identity creates a new channel collection with the new query.
        .id(filter)
        .groupChannelRowAccessory { item in
            if let customType = item.channel.customType, customType.isEmpty == false {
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
                    Label("Filter", systemImage: filter == nil ? "line.3.horizontal.decrease.circle" : "line.3.horizontal.decrease.circle.fill")
                }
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
