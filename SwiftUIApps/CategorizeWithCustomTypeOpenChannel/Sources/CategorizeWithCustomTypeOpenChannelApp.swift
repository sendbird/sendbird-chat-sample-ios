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

enum ChannelCategory: String, CaseIterable, Identifiable {
    case school = "School"
    case music = "Music"
    case contacts = "Contacts"
    case people = "People"

    var id: String { rawValue }
}

struct CategorizedChannelListView: View {
    @State private var category: ChannelCategory?
    @State private var searchText = ""
    /// Created in `.task(id:)`: an initial model would load the first page from the progress row, then again when the task replaces it.
    @State private var channels: PagedListModel<OpenChannel>?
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

            if let channels {
                ForEach(channels.items, id: \.channelURL) { channel in
                    NavigationLink(value: channel) {
                        CategorizedChannelRow(channel: channel, revision: channels.revision)
                    }
                    .accessibilityIdentifier("openChannel.\(channel.displayName)")
                }
            }
            if channels?.hasNext ?? true {
                ProgressView()
                    .frame(maxWidth: .infinity)
                    .task { await channels?.loadNextPage() }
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
            if searchText.isEmpty == false { try? await Task.sleep(for: .milliseconds(300)) }
            guard Task.isCancelled == false else { return }
            let (category, name) = (category, searchText)
            let model = PagedListModel<OpenChannel> { .channels(in: category, named: name) }
            channels = model
            await model.reload()
        }
        .refreshable { await channels?.reload() }
        .sheet(isPresented: $isCreatingChannel, onDismiss: { Task { await channels?.reload() } }) {
            CreateCategorizedChannelView()
        }
        .errorAlert(Binding(get: { channels?.error }, set: { channels?.error = $0 }))
    }
}

@MainActor
extension PageSource where Item == OpenChannel {
    static func channels(in category: ChannelCategory?, named name: String) -> PageSource<OpenChannel> {
        let query = OpenChannel.createOpenChannelListQuery {
            $0.limit = 20
            $0.customTypeFilter = category?.rawValue
            if name.isEmpty == false { $0.channelNameFilter = name }
        }
        return PageSource(hasNext: { query.hasNext }, loadNext: { try await query.loadNextPage() })
    }
}

/// `revision` redraws the row when the SDK updates the channel in place, without recreating the row.
struct CategorizedChannelRow: View {
    let channel: OpenChannel
    let revision: Int

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(channel.displayName).font(.headline).lineLimit(1)
            CategoryBadge(customType: channel.customType)
        }
    }
}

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
