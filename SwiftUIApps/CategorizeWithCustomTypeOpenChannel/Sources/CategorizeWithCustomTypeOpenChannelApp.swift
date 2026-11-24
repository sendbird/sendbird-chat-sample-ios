//
//  CategorizeWithCustomTypeOpenChannelApp.swift
//  CategorizeWithCustomTypeOpenChannelSwiftUI
//
//  Categorizes open channels with their custom type: the user picks a category when creating
//  a channel, and the channel list filters channels by category with `customTypeFilter`.
//

import SwiftUI
import SwiftUICommonModule
@preconcurrency import SendbirdChatSDK

@main
struct CategorizeWithCustomTypeOpenChannelApp: App {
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
                                .navigationDestination(for: OpenChannel.self) { OpenChannelView(channel: $0) }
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

/// The categories of the sample, stored as the custom type of a channel.
enum ChannelCategory: String, CaseIterable, Identifiable {
    case school = "School"
    case music = "Music"
    case contacts = "Contacts"
    case people = "People"

    var id: String { rawValue }
}

/// The open channels of one category, or of all categories.
struct CategorizedChannelListView: View {
    /// The category to list, or `nil` for all channels.
    @State private var category: ChannelCategory?
    @State private var searchText = ""
    @State private var channels = PagedListModel<OpenChannel> { .channels(in: nil, named: "") }
    @State private var isCreatingChannel = false

    var body: some View {
        List {
            Picker("Category", selection: $category) {
                Text("All").tag(ChannelCategory?.none)
                ForEach(ChannelCategory.allCases) { category in
                    Text(category.rawValue).tag(Optional(category))
                }
            }
            .pickerStyle(.segmented)
            .listRowSeparator(.hidden)
            .accessibilityIdentifier("channelList.category")

            ForEach(channels.items, id: \.channelURL) { channel in
                NavigationLink(value: channel) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(channel.displayName).font(.headline).lineLimit(1)
                        CategoryBadge(customType: channel.customType)
                    }
                }
                .id(channels.revision)
                .accessibilityIdentifier("openChannel.\(channel.displayName)")
            }
            if channels.hasNext {
                ProgressView()
                    .frame(maxWidth: .infinity)
                    .task { await channels.loadNextPage() }
            }
        }
        .listStyle(.plain)
        .navigationTitle("Open Channels")
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button("Create Channel", systemImage: "plus") { isCreatingChannel = true }
                    .accessibilityIdentifier("openChannelList.create")
            }
        }
        .searchable(text: $searchText, prompt: "Search by channel name")
        .task(id: "\(category?.rawValue ?? "all")/\(searchText)") {
            // Waits for the user to stop typing before querying the server.
            if searchText.isEmpty == false { try? await Task.sleep(for: .milliseconds(300)) }
            guard Task.isCancelled == false else { return }
            let (category, name) = (category, searchText)
            channels = PagedListModel { .channels(in: category, named: name) }
            await channels.reload()
        }
        .refreshable { await channels.reload() }
        .sheet(isPresented: $isCreatingChannel, onDismiss: { Task { await channels.reload() } }) {
            CreateCategorizedChannelView()
        }
        .errorAlert($channels.error)
    }
}

@MainActor
extension PageSource where Item == OpenChannel {
    /// The open channels of a category, whose name contains `name`.
    static func channels(in category: ChannelCategory?, named name: String) -> PageSource<OpenChannel> {
        let query = OpenChannel.createOpenChannelListQuery {
            $0.limit = 20
            $0.customTypeFilter = category?.rawValue
            if name.isEmpty == false { $0.channelNameFilter = name }
        }
        return PageSource(hasNext: { query.hasNext }, loadNext: { try await query.loadNextPage() })
    }
}

/// The custom type of a channel, or "No category".
struct CategoryBadge: View {
    let customType: String?

    var body: some View {
        let category = (customType?.isEmpty == false) ? customType ?? "" : "No category"
        Label(category, systemImage: "folder")
            .font(.caption)
            .foregroundStyle(.secondary)
            .accessibilityIdentifier("channelCategory.\(category)")
    }
}

/// Creates an open channel in a category. The current user becomes its operator.
struct CreateCategorizedChannelView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var category = ChannelCategory.school
    @State private var isCreating = false
    @State private var error: Error?

    var body: some View {
        NavigationStack {
            Form {
                TextField("Channel Name", text: $name)
                    .accessibilityIdentifier("createOpenChannel.name")
                Picker("Category", selection: $category) {
                    ForEach(ChannelCategory.allCases) { Text($0.rawValue).tag($0) }
                }
                .accessibilityIdentifier("createOpenChannel.category")
            }
            .navigationTitle("New Open Channel")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Create") { Task { await create() } }
                        .disabled(name.isEmpty || isCreating)
                        .accessibilityIdentifier("createOpenChannel.create")
                }
            }
            .errorAlert($error)
        }
    }

    /// Creates the channel with the category as its custom type.
    private func create() async {
        isCreating = true
        defer { isCreating = false }
        let params = OpenChannelCreateParams()
        params.name = name
        params.customType = category.rawValue
        params.operatorUserIds = [SendbirdChat.getCurrentUser()?.userId].compactMap { $0 }
        do {
            _ = try await OpenChannel.createChannel(params: params)
            dismiss()
        } catch {
            self.error = error
        }
    }
}
