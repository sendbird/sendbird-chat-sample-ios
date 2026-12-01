//
//  ScheduledMessageViews.swift
//  ScheduledMessagesGroupChannelSwiftUI
//

import SwiftUI
import SwiftUICommonModule
@preconcurrency import SendbirdChatSDK

// MARK: - Model

/// A scheduled message is a `UserMessage` or a `FileMessage` with `scheduledInfo`.
/// The server sends it at `scheduledInfo.scheduledAt`, then every member receives it like any other message.
@MainActor
@Observable
final class ScheduledMessagesModel {
    let channel: GroupChannel
    /// The pending scheduled messages of the channel, earliest first.
    let list: PagedListModel<BaseMessage>
    /// The number of pending scheduled messages. The list holds only the pages loaded so far.
    private(set) var totalCount: UInt?
    private(set) var totalCountError: (any Error)?

    var items: [ScheduledMessageItem] {
        list.items.compactMap(ScheduledMessageItem.init)
    }

    init(channel: GroupChannel) {
        self.channel = channel
        list = PagedListModel {
            let query = SendbirdChat.createScheduledMessageListQuery(channelURL: channel.channelURL) {
                $0.scheduledStatusOptions = .pending
                $0.order = .scheduledAt
                $0.limit = 50
            }
            return PageSource(hasNext: { query.hasNext }, loadNext: { try await query.loadNextPage() })
        }
    }

    func reload() async {
        await list.reload()
        let params = TotalScheduledMessageCountParams(channelURL: channel.channelURL)
        params.scheduledStatusOptions = .pending
        do {
            totalCount = try await SendbirdChat.getTotalScheduledMessageCount(params: params)
            totalCountError = nil
        } catch {
            totalCountError = error
        }
    }

    func schedule(_ text: String, at date: Date) async throws {
        let params = ScheduledUserMessageCreateParams(scheduledAt: date.millisecondsSince1970, message: text)
        _ = try await channel.createScheduledUserMessage(params: params)
        await reload()
    }

    func update(_ item: ScheduledMessageItem, text: String, at date: Date) async throws {
        let params = ScheduledUserMessageUpdateParams()
        params.message = text
        params.scheduledAt = date.millisecondsSince1970
        _ = try await channel.updateScheduledUserMessage(scheduledMessageId: item.id, params: params)
        await reload()
    }

    func sendNow(_ item: ScheduledMessageItem) async throws {
        try await channel.sendScheduledMessageNow(scheduledMessageId: item.id)
        await reload()
    }

    func cancel(_ item: ScheduledMessageItem) async throws {
        try await channel.cancelScheduledMessage(scheduledMessageId: item.id)
        await reload()
    }
}

/// A message of the scheduled message list, identified by its scheduled message ID.
struct ScheduledMessageItem: Identifiable {
    let message: BaseMessage
    let id: Int64
    let scheduledDate: Date

    /// `nil` for a message without `scheduledInfo`.
    init?(message: BaseMessage) {
        guard let scheduledInfo = message.scheduledInfo else { return nil }
        self.message = message
        id = scheduledInfo.scheduledMessageId
        scheduledDate = Date(millisecondsSince1970: scheduledInfo.scheduledAt)
    }
}

// MARK: - Channel screen

struct ScheduledMessagesChannelView: View {
    @State private var scheduled: ScheduledMessagesModel

    init(channel: GroupChannel) {
        _scheduled = State(initialValue: ScheduledMessagesModel(channel: channel))
    }

    var body: some View {
        GroupChannelView(channel: scheduled.channel)
            .environment(scheduled)
            .errorAlert(Bindable(scheduled.list).error)
    }
}

struct ScheduledMessagesBar: View {
    @Environment(ScheduledMessagesModel.self) private var scheduled
    @Environment(GroupChannelModel.self) private var model
    @State private var isShowingList = false

    var body: some View {
        // The sheet stays open when the last scheduled message leaves the list, so it is outside the `if`.
        VStack(spacing: 0) {
            if let title {
                Button {
                    isShowingList = true
                } label: {
                    Label(title, systemImage: "clock")
                        .font(.footnote)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal)
                        .padding(.vertical, 6)
                        .background(.bar)
                }
                .accessibilityIdentifier("scheduled.bar")
            }
        }
        .sheet(isPresented: $isShowingList) {
            ScheduledMessageListView()
        }
        // A scheduled message leaves the pending list when the server sends it as a message of the current user,
        // so reload when one arrives. No channel event reports changes of scheduled messages.
        .task(id: lastMessageIdOfCurrentUser) {
            await scheduled.reload()
        }
    }

    private var title: String? {
        // The bar is the only way to the list, so it stays when the count fails to load. Pulling to refresh the list loads it again.
        if scheduled.totalCountError != nil { return "Scheduled messages" }
        switch scheduled.totalCount {
        case nil, 0?: return nil
        case 1?: return "1 scheduled message"
        case let count?: return "\(count) scheduled messages"
        }
    }

    private var lastMessageIdOfCurrentUser: Int64? {
        let currentUserId = SendbirdChat.getCurrentUser()?.userId
        return model.messages.last { $0.sender?.userId == currentUserId }?.messageId
    }
}

struct ScheduledMessageInputBar: View {
    @Environment(GroupChannelModel.self) private var model
    @Environment(ScheduledMessagesModel.self) private var scheduled
    @State private var text = ""
    @State private var isScheduling = false

    var body: some View {
        MessageInputBar(text: $text, onSendText: model.sendMessage) {
            Button("Schedule", systemImage: "clock") { isScheduling = true }
                .labelStyle(.iconOnly)
                .font(.title2)
                .disabled(trimmedText.isEmpty)
                .accessibilityIdentifier("messageInput.schedule")
        }
        .sheet(isPresented: $isScheduling) {
            ScheduleMessageView(initialText: trimmedText) { text, date in
                try await scheduled.schedule(text, at: date)
                self.text = ""
            }
        }
    }

    private var trimmedText: String {
        text.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

// MARK: - Scheduling

struct ScheduleMessageView: View {
    let title: String
    let confirmTitle: String
    let onConfirm: (String, Date) async throws -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var text: String
    @State private var date: Date
    @State private var isSaving = false
    @State private var error: (any Error)?

    /// The server accepts a time from 5 minutes to 30 days later, with the default settings of the application.
    /// The picker starts at 6 minutes, so the time is still valid a minute later when the user confirms.
    private static let earliestDelay: TimeInterval = 6 * 60
    private static let latestDelay: TimeInterval = 30 * 24 * 60 * 60

    init(
        title: String = "Schedule Message",
        confirmTitle: String = "Schedule",
        initialText: String,
        initialDate: Date = .now.addingTimeInterval(60 * 60),
        onConfirm: @escaping (String, Date) async throws -> Void
    ) {
        self.title = title
        self.confirmTitle = confirmTitle
        self.onConfirm = onConfirm
        _text = State(initialValue: initialText)
        _date = State(initialValue: initialDate)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Message") {
                    TextField("Message", text: $text, axis: .vertical)
                        .accessibilityIdentifier("schedule.text")
                }
                Section {
                    DatePicker(
                        "Send at",
                        selection: $date,
                        in: Date.now.addingTimeInterval(Self.earliestDelay)...Date.now.addingTimeInterval(Self.latestDelay)
                    )
                    .accessibilityIdentifier("schedule.date")
                } footer: {
                    Text("Scheduled messages can be sent from 5 minutes to 30 days later.")
                }
            }
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(confirmTitle) { Task { await confirm() } }
                        .disabled(text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || isSaving)
                        .accessibilityIdentifier("schedule.confirm")
                }
            }
            .errorAlert($error)
        }
    }

    private func confirm() async {
        guard date.timeIntervalSinceNow >= 5 * 60 else {
            error = TooSoonError()
            return
        }
        isSaving = true
        defer { isSaving = false }
        do {
            try await onConfirm(text.trimmingCharacters(in: .whitespacesAndNewlines), date)
            dismiss()
        } catch {
            self.error = error
        }
    }

    private struct TooSoonError: LocalizedError {
        var errorDescription: String? { "Choose a time at least 5 minutes from now." }
    }
}

// MARK: - Scheduled message list

/// The server rejects editing, sending now and canceling a message due within the minimum interval
/// of the application, 5 minutes by default, so the actions are disabled then.
struct ScheduledMessageListView: View {
    @Environment(ScheduledMessagesModel.self) private var scheduled
    @Environment(\.dismiss) private var dismiss
    @State private var editingItem: ScheduledMessageItem?
    @State private var error: (any Error)?

    var body: some View {
        let list = scheduled.list
        NavigationStack {
            List {
                ForEach(scheduled.items) { item in
                    let message = item.message
                    VStack(alignment: .leading, spacing: 4) {
                        Text((message as? FileMessage)?.name ?? message.message)
                        Label(item.scheduledDate.formatted(date: .abbreviated, time: .shortened), systemImage: "clock")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier("scheduled.\(message.message)")
                    .contextMenu {
                        let canChange = isChangeable(item)
                        if message is UserMessage {
                            Button("Edit", systemImage: "pencil") { editingItem = item }
                                .disabled(canChange == false)
                        }
                        Button("Send Now", systemImage: "paperplane") { run { try await scheduled.sendNow(item) } }
                            .disabled(canChange == false)
                        Button("Cancel Message", systemImage: "trash", role: .destructive) { run { try await scheduled.cancel(item) } }
                            .disabled(canChange == false)
                    }
                }
                if list.hasNext, list.items.isEmpty == false {
                    NextPageRow(id: list.items.count, hasFailed: list.hasFailedNextPage, load: list.loadNextPage)
                }
            }
            .overlay {
                if list.hasLoaded, list.items.isEmpty {
                    ContentUnavailableView("No Scheduled Messages", systemImage: "clock")
                }
            }
            .refreshable { await scheduled.reload() }
            .navigationTitle("Scheduled Messages")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                        .accessibilityIdentifier("sheet.done")
                }
            }
            .sheet(item: $editingItem) { item in
                ScheduleMessageView(
                    title: "Edit Scheduled Message",
                    confirmTitle: "Save",
                    initialText: item.message.message,
                    initialDate: item.scheduledDate
                ) { text, date in
                    try await scheduled.update(item, text: text, at: date)
                }
            }
            .errorAlert($error)
        }
    }

    private func isChangeable(_ item: ScheduledMessageItem) -> Bool {
        item.scheduledDate.timeIntervalSinceNow >= 5 * 60
    }

    private func run(_ action: @escaping @MainActor () async throws -> Void) {
        Task {
            do { try await action() } catch { self.error = error }
        }
    }
}

extension Date {
    /// Scheduled times are Unix timestamps in milliseconds.
    var millisecondsSince1970: Int64 { Int64(timeIntervalSince1970 * 1000) }

    init(millisecondsSince1970: Int64) {
        self.init(timeIntervalSince1970: TimeInterval(millisecondsSince1970) / 1000)
    }
}

// MARK: - Async wrappers
// Async wrappers of the SDK's completion handler methods, written for this sample. The SDK doesn't have these methods.

@MainActor
extension SendbirdChat {
    static func getTotalScheduledMessageCount(params: TotalScheduledMessageCountParams) async throws -> UInt {
        try await withSendbirdResult { completion in
            getTotalScheduledMessageCount(params: params) { count, error in completion(count, error) }
        }
    }
}

@MainActor
extension GroupChannel {
    func createScheduledUserMessage(params: ScheduledUserMessageCreateParams) async throws -> UserMessage {
        try await withSendbirdResult { completion in
            _ = createScheduledUserMessage(params: params, completionHandler: completion)
        }
    }

    func updateScheduledUserMessage(scheduledMessageId: Int64, params: ScheduledUserMessageUpdateParams) async throws -> UserMessage {
        try await withSendbirdResult { completion in
            updateScheduledUserMessage(scheduledMessageId: scheduledMessageId, params: params, completionHandler: completion)
        }
    }

    func sendScheduledMessageNow(scheduledMessageId: Int64) async throws {
        try await withSendbirdCompletion { completion in
            sendScheduledMessageNow(scheduledMessageId: scheduledMessageId, completionHandler: completion)
        }
    }

    func cancelScheduledMessage(scheduledMessageId: Int64) async throws {
        try await withSendbirdCompletion { completion in
            cancelScheduledMessage(scheduledMessageId: scheduledMessageId, completionHandler: completion)
        }
    }
}

@MainActor
extension ScheduledMessageListQuery {
    func loadNextPage() async throws -> [BaseMessage] {
        try await withSendbirdResult { completion in loadNextPage(completionHandler: completion) }
    }
}
