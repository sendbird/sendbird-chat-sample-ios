//
//  ScheduledMessageViews.swift
//  ScheduledMessagesGroupChannelSwiftUI
//

import SwiftUI
import SwiftUICommonModule
@preconcurrency import SendbirdChatSDK

// MARK: - Model

/// The pending scheduled messages of a group channel, and the actions on them.
///
/// A scheduled message is a `UserMessage` or a `FileMessage` with `scheduledInfo`.
/// The server sends it at `scheduledInfo.scheduledAt`, then every member receives it like any other message.
@MainActor
@Observable
final class ScheduledMessagesModel {
    let channel: GroupChannel
    private(set) var messages: [BaseMessage] = []
    private(set) var isLoading = false
    var error: Error?

    init(channel: GroupChannel) {
        self.channel = channel
    }

    /// Loads the pending scheduled messages, the next one to be sent first.
    func reload() async {
        isLoading = true
        defer { isLoading = false }
        let query = SendbirdChat.createScheduledMessageListQuery(channelURL: channel.channelURL) {
            $0.scheduledStatusOptions = .pending
            $0.order = .scheduledAt
            $0.limit = 50
        }
        do {
            messages = try await query.loadNextPage()
        } catch {
            self.error = error
        }
    }

    /// Schedules a text message.
    func schedule(_ text: String, at date: Date) async -> Bool {
        let params = ScheduledUserMessageCreateParams(scheduledAt: date.millisecondsSince1970, message: text)
        return await run { _ = try await self.channel.createScheduledUserMessage(params: params) }
    }

    /// Changes the text and the time of a scheduled text message.
    func update(_ message: BaseMessage, text: String, at date: Date) async -> Bool {
        guard let scheduledMessageId = message.scheduledInfo?.scheduledMessageId else { return false }
        let params = ScheduledUserMessageUpdateParams()
        params.message = text
        params.scheduledAt = date.millisecondsSince1970
        return await run { _ = try await self.channel.updateScheduledUserMessage(scheduledMessageId: scheduledMessageId, params: params) }
    }

    /// Sends a scheduled message right away.
    func sendNow(_ message: BaseMessage) async {
        guard let scheduledMessageId = message.scheduledInfo?.scheduledMessageId else { return }
        _ = await run { try await self.channel.sendScheduledMessageNow(scheduledMessageId: scheduledMessageId) }
    }

    /// Cancels a scheduled message. The server never sends it.
    func cancel(_ message: BaseMessage) async {
        guard let scheduledMessageId = message.scheduledInfo?.scheduledMessageId else { return }
        _ = await run { try await self.channel.cancelScheduledMessage(scheduledMessageId: scheduledMessageId) }
    }

    /// Runs an action, then reloads the list. Returns whether the action succeeded.
    private func run(_ action: () async throws -> Void) async -> Bool {
        do {
            try await action()
            await reload()
            return true
        } catch {
            self.error = error
            return false
        }
    }
}

// MARK: - Channel screen

/// The channel screen. It shares a `ScheduledMessagesModel` with the input and the bar above it.
struct ScheduledMessagesChannelView: View {
    @State private var scheduled: ScheduledMessagesModel

    init(channel: GroupChannel) {
        _scheduled = State(initialValue: ScheduledMessagesModel(channel: channel))
    }

    var body: some View {
        GroupChannelView(channel: scheduled.channel)
            .environment(scheduled)
            .task { await scheduled.reload() }
            .errorAlert($scheduled.error)
    }
}

/// The number of pending scheduled messages. Tapping it opens the list.
struct ScheduledMessagesBar: View {
    @Environment(ScheduledMessagesModel.self) private var scheduled
    @Environment(GroupChannelModel.self) private var model
    @State private var isShowingList = false

    var body: some View {
        // The sheet stays open when the last scheduled message leaves the list, so it is outside the `if`.
        VStack(spacing: 0) {
            if scheduled.messages.isEmpty == false {
                Button {
                    isShowingList = true
                } label: {
                    Label(
                        scheduled.messages.count == 1 ? "1 scheduled message" : "\(scheduled.messages.count) scheduled messages",
                        systemImage: "clock"
                    )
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
                .environment(scheduled)
        }
        // A scheduled message leaves the pending list when the server sends it, so reload when messages arrive.
        // No channel event reports changes of scheduled messages.
        .onChange(of: model.messages.count) { _, _ in
            Task { await scheduled.reload() }
        }
    }
}

/// A text field with a button to schedule the text and a button to send it now.
struct ScheduledMessageInputBar: View {
    @Environment(GroupChannelModel.self) private var model
    @Environment(ScheduledMessagesModel.self) private var scheduled
    @State private var text = ""
    @State private var isScheduling = false

    var body: some View {
        HStack(alignment: .bottom, spacing: 8) {
            TextField("Message", text: $text, axis: .vertical)
                .lineLimit(1...5)
                .textFieldStyle(.roundedBorder)
                .accessibilityIdentifier("messageInput.text")

            Button("Schedule", systemImage: "clock") { isScheduling = true }
                .labelStyle(.iconOnly)
                .font(.title2)
                .disabled(trimmedText.isEmpty)
                .accessibilityIdentifier("messageInput.schedule")

            Button("Send", systemImage: "arrow.up.circle.fill") {
                let message = trimmedText
                text = ""
                Task { await model.sendMessage(message) }
            }
            .labelStyle(.iconOnly)
            .font(.title2)
            .disabled(trimmedText.isEmpty)
            .accessibilityIdentifier("messageInput.send")
        }
        .padding(.horizontal)
        .padding(.vertical, 8)
        .background(.bar)
        .sheet(isPresented: $isScheduling) {
            ScheduleMessageView(initialText: trimmedText) { text, date in
                let didSchedule = await scheduled.schedule(text, at: date)
                if didSchedule { self.text = "" }
                return didSchedule
            }
            .environment(scheduled)
        }
    }

    private var trimmedText: String {
        text.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

// MARK: - Scheduling

/// Picks the text and the time of a scheduled message, for a new message or to edit one.
struct ScheduleMessageView: View {
    let title: String
    let confirmTitle: String
    let onConfirm: (String, Date) async -> Bool
    @Environment(\.dismiss) private var dismiss
    @Environment(ScheduledMessagesModel.self) private var scheduled
    @State private var text: String
    @State private var date: Date
    @State private var isSaving = false
    @State private var validationError: Error?

    /// The server accepts a time from 5 minutes to 30 days later, with the default settings of the application.
    /// The picker starts at 6 minutes, so the time is still valid a minute later when the user confirms.
    private static let earliestDelay: TimeInterval = 6 * 60
    private static let latestDelay: TimeInterval = 30 * 24 * 60 * 60

    /// - Parameters:
    ///   - initialText: The text of the message.
    ///   - initialDate: The time to send the message. By default in one hour.
    ///   - onConfirm: Schedules the message. Returns whether it succeeded, to close the sheet.
    init(
        title: String = "Schedule Message",
        confirmTitle: String = "Schedule",
        initialText: String,
        initialDate: Date = .now.addingTimeInterval(60 * 60),
        onConfirm: @escaping (String, Date) async -> Bool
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
                    Button(confirmTitle) {
                        guard date.timeIntervalSinceNow >= 5 * 60 else {
                            validationError = TooSoonError()
                            return
                        }
                        Task {
                            isSaving = true
                            if await onConfirm(text.trimmingCharacters(in: .whitespacesAndNewlines), date) { dismiss() }
                            isSaving = false
                        }
                    }
                    .disabled(text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || isSaving)
                    .accessibilityIdentifier("schedule.confirm")
                }
            }
            .errorAlert($validationError)
        }
        // Errors show here while the sheet covers the channel screen.
        .errorAlert(Bindable(scheduled).error)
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
    @State private var editingMessage: ScheduledMessageItem?

    var body: some View {
        NavigationStack {
            List(scheduled.messages, id: \.scheduledInfo?.scheduledMessageId) { message in
                VStack(alignment: .leading, spacing: 4) {
                    Text((message as? FileMessage)?.name ?? message.message)
                    if let scheduledAt = message.scheduledInfo?.scheduledAt {
                        Label(Date(millisecondsSince1970: scheduledAt).formatted(date: .abbreviated, time: .shortened), systemImage: "clock")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("scheduled.\(message.message)")
                .contextMenu {
                    let isChangeable = isChangeable(message)
                    if message is UserMessage {
                        Button("Edit", systemImage: "pencil") { editingMessage = ScheduledMessageItem(message: message) }
                            .disabled(isChangeable == false)
                    }
                    Button("Send Now", systemImage: "paperplane") { Task { await scheduled.sendNow(message) } }
                        .disabled(isChangeable == false)
                    Button("Cancel Message", systemImage: "trash", role: .destructive) { Task { await scheduled.cancel(message) } }
                        .disabled(isChangeable == false)
                }
            }
            .overlay {
                if scheduled.messages.isEmpty, scheduled.isLoading == false {
                    EmptyStateView("No Scheduled Messages", systemImage: "clock")
                }
            }
            .refreshable { await scheduled.reload() }
            // The server may have sent some messages since the last load.
            .task { await scheduled.reload() }
            // Errors show here while the list covers the channel screen.
            .errorAlert(Bindable(scheduled).error)
            .navigationTitle("Scheduled Messages")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                        .accessibilityIdentifier("sheet.done")
                }
            }
            .sheet(item: $editingMessage) { item in
                ScheduleMessageView(
                    title: "Edit Scheduled Message",
                    confirmTitle: "Save",
                    initialText: item.message.message,
                    initialDate: item.scheduledDate
                ) { text, date in
                    await scheduled.update(item.message, text: text, at: date)
                }
            }
        }
    }

    private func isChangeable(_ message: BaseMessage) -> Bool {
        guard let scheduledAt = message.scheduledInfo?.scheduledAt else { return false }
        return Date(millisecondsSince1970: scheduledAt).timeIntervalSinceNow >= 5 * 60
    }
}

/// A scheduled message to edit, identified by its scheduled message ID.
struct ScheduledMessageItem: Identifiable {
    let message: BaseMessage
    var id: Int64 { message.scheduledInfo?.scheduledMessageId ?? 0 }
    var scheduledDate: Date {
        message.scheduledInfo.map { Date(millisecondsSince1970: $0.scheduledAt) } ?? .now.addingTimeInterval(60 * 60)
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

@MainActor
extension GroupChannel {
    /// Schedules a text message.
    func createScheduledUserMessage(params: ScheduledUserMessageCreateParams) async throws -> UserMessage {
        try await withSendbirdResult { completion in
            _ = createScheduledUserMessage(params: params, completionHandler: completion)
        }
    }

    /// Updates a scheduled text message.
    func updateScheduledUserMessage(scheduledMessageId: Int64, params: ScheduledUserMessageUpdateParams) async throws -> UserMessage {
        try await withSendbirdResult { completion in
            updateScheduledUserMessage(scheduledMessageId: scheduledMessageId, params: params, completionHandler: completion)
        }
    }

    /// Sends a scheduled message right away.
    func sendScheduledMessageNow(scheduledMessageId: Int64) async throws {
        try await withSendbirdCompletion { completion in
            sendScheduledMessageNow(scheduledMessageId: scheduledMessageId, completionHandler: completion)
        }
    }

    /// Cancels a scheduled message.
    func cancelScheduledMessage(scheduledMessageId: Int64) async throws {
        try await withSendbirdCompletion { completion in
            cancelScheduledMessage(scheduledMessageId: scheduledMessageId, completionHandler: completion)
        }
    }
}

@MainActor
extension ScheduledMessageListQuery {
    /// Loads the next page of scheduled messages.
    func loadNextPage() async throws -> [BaseMessage] {
        try await withSendbirdResult { completion in loadNextPage(completionHandler: completion) }
    }
}
