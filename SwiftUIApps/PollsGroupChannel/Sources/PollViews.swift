//
//  PollViews.swift
//  PollsGroupChannelSwiftUI
//

import SwiftUI
import SwiftUICommonModule
@preconcurrency import SendbirdChatSDK

// MARK: - Showing a poll

struct PollMessageContent: View {
    let item: MessageItem

    var body: some View {
        if let pollView = PollView(item: item) {
            pollView
        } else {
            MessageBubble(item: item)
        }
    }
}

/// The SDK applies votes and poll updates to the message's poll in place. The view takes the message item
/// to redraw when its version changes.
struct PollView: View {
    let item: MessageItem
    let message: UserMessage
    let poll: Poll
    @Environment(GroupChannelModel.self) private var model
    @Environment(PollOptionPrompt.self) private var optionPrompt
    /// Set again when `closeDate` passes, so the poll shows as closed without being loaded again.
    @State private var now = Date.now

    /// `nil` when the message has no poll.
    init?(item: MessageItem) {
        guard let message = item.message as? UserMessage, let poll = message.poll else { return nil }
        self.item = item
        self.message = message
        self.poll = poll
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label(poll.title, systemImage: "chart.bar.fill")
                .font(.headline)
            Text(statusText)
                .font(.caption)
                .foregroundStyle(.secondary)
                .accessibilityIdentifier("poll.status")

            ForEach(poll.options, id: \.pollOptionId) { option in
                PollOptionRow(
                    text: option.text,
                    voteCount: option.voteCount,
                    isVoted: poll.votedPollOptionIds.contains(option.pollOptionId),
                    voterCount: poll.voterCount
                ) {
                    Task { await model.vote(for: option, in: message) }
                }
                .disabled(isClosed)
            }

            if isClosed == false {
                HStack {
                    // Members can add options when the poll allows suggestions. Its creator always can.
                    if poll.allowUserSuggestion || isCreator {
                        Button("Add Option", systemImage: "plus") {
                            optionPrompt.target = PollOptionTarget(poll: poll, message: message, model: model)
                        }
                        .accessibilityIdentifier("poll.addOption")
                    }
                    Spacer()
                    if isCreator {
                        Button("Close Poll", role: .destructive) {
                            Task { await model.close(poll, in: message) }
                        }
                        .accessibilityIdentifier("poll.close")
                    }
                }
                .font(.footnote)
                .buttonStyle(.borderless)
            }
        }
        .padding(12)
        .frame(width: 260, alignment: .leading)
        .background(Color(.secondarySystemBackground), in: .rect(cornerRadius: 16))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("poll.\(poll.title)")
        .task(id: closeDate) {
            guard let closeDate, closeDate > now else { return }
            do {
                try await Task.sleep(for: .seconds(closeDate.timeIntervalSinceNow))
                now = max(.now, closeDate)
            } catch {
                // The view disappeared or the close date changed.
            }
        }
    }

    private var isCreator: Bool {
        poll.createdBy == SendbirdChat.getCurrentUser()?.userId
    }

    /// When the poll closes. `closeAt` is a Unix timestamp in seconds, or -1 when the poll never closes.
    private var closeDate: Date? {
        poll.closeAt > 0 ? Date(timeIntervalSince1970: TimeInterval(poll.closeAt)) : nil
    }

    /// The status can stay `.open` after `closeAt` until the poll is loaded again.
    private var isClosed: Bool {
        poll.status != .open || closeDate.map { $0 <= now } ?? false
    }

    private var statusText: String {
        let voters = poll.voterCount == 1 ? "1 voter" : "\(poll.voterCount) voters"
        if isClosed {
            return "Closed · \(voters)"
        } else if let closeDate {
            return "Closes \(closeDate.formatted(date: .abbreviated, time: .shortened)) · \(voters)"
        } else {
            return voters
        }
    }
}

/// The poll that the user adds an option to. The app shows the prompt above the channel screen, because a message
/// row goes away when it scrolls out of view, with a prompt attached to it.
@MainActor
@Observable
final class PollOptionPrompt {
    var target: PollOptionTarget?
}

struct PollOptionTarget {
    let poll: Poll
    let message: UserMessage
    let model: GroupChannelModel
}

struct PollOptionRow: View {
    let text: String
    let voteCount: Int64
    let isVoted: Bool
    let voterCount: Int64
    let onTap: () -> Void

    var body: some View {
        Button(action: onTap) {
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Image(systemName: isVoted ? "checkmark.circle.fill" : "circle")
                        .foregroundStyle(isVoted ? Color.accentColor : .secondary)
                    Text(text)
                    Spacer()
                    Text("\(voteCount)")
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                }
                ProgressView(value: share)
                    .tint(isVoted ? Color.accentColor : .gray)
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(text)
        .accessibilityValue("\(voteCount)")
        .accessibilityAddTraits(isVoted ? [.isButton, .isSelected] : .isButton)
        .accessibilityIdentifier("poll.option.\(text)")
    }

    private var share: Double {
        voterCount > 0 ? Double(voteCount) / Double(voterCount) : 0
    }
}

// MARK: - Creating a poll

struct PollMessageInputBar: View {
    @Environment(GroupChannelModel.self) private var model
    @State private var isCreatingPoll = false

    var body: some View {
        HStack(spacing: 0) {
            Button("Create Poll", systemImage: "chart.bar.doc.horizontal") { isCreatingPoll = true }
                .labelStyle(.iconOnly)
                .font(.title2)
                .padding(.leading)
                .accessibilityIdentifier("poll.create")
            MessageInputBar(onSendText: model.sendMessage, onSendFile: model.sendFile)
        }
        .background(.bar)
        .sheet(isPresented: $isCreatingPoll) {
            CreatePollView()
        }
    }
}

/// Creates a poll with `Poll.create(params:)`, then sends it in a user message with `UserMessageCreateParams.pollId`.
struct CreatePollView: View {
    @Environment(GroupChannelModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var title = ""
    @State private var options = [DraftOption(), DraftOption()]
    @State private var allowMultipleVotes = false
    @State private var allowUserSuggestion = false
    @State private var closesAutomatically = false
    @State private var closeDate = Date.now.addingTimeInterval(24 * 60 * 60)
    @State private var isCreating = false
    @State private var error: (any Error)?

    var body: some View {
        NavigationStack {
            Form {
                Section("Question") {
                    TextField("Ask a question", text: $title)
                        .accessibilityIdentifier("createPoll.title")
                }
                Section("Options") {
                    ForEach($options) { $option in
                        let index = options.firstIndex { $0.id == option.id } ?? 0
                        TextField("Option \(index + 1)", text: $option.text)
                            .accessibilityIdentifier("createPoll.option.\(index)")
                    }
                    .onDelete { options.remove(atOffsets: $0) }
                    Button("Add Option", systemImage: "plus") { options.append(DraftOption()) }
                        .accessibilityIdentifier("createPoll.addOption")
                }
                Section("Settings") {
                    Toggle("Allow multiple votes", isOn: $allowMultipleVotes)
                        .accessibilityIdentifier("createPoll.multipleVotes")
                    Toggle("Allow members to add options", isOn: $allowUserSuggestion)
                        .accessibilityIdentifier("createPoll.userSuggestion")
                    Toggle("Close automatically", isOn: $closesAutomatically)
                        .accessibilityIdentifier("createPoll.closesAutomatically")
                    if closesAutomatically {
                        DatePicker("Closes at", selection: $closeDate, in: Date.now...)
                    }
                }
            }
            .navigationTitle("New Poll")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Create") { Task { await create() } }
                        .disabled(canCreate == false || isCreating)
                        .accessibilityIdentifier("createPoll.create")
                }
            }
            .errorAlert($error)
        }
    }

    private var optionTexts: [String] {
        options.map { $0.text.trimmingCharacters(in: .whitespaces) }.filter { $0.isEmpty == false }
    }

    private var canCreate: Bool {
        title.trimmingCharacters(in: .whitespaces).isEmpty == false && optionTexts.count >= 2
    }

    private func create() async {
        isCreating = true
        defer { isCreating = false }
        let params = PollCreateParams()
        params.title = title
        params.optionTexts = optionTexts
        params.allowMultipleVotes = allowMultipleVotes
        params.allowUserSuggestion = allowUserSuggestion
        if closesAutomatically {
            // A Unix timestamp in seconds. The poll stays open when `closeAt` is not set.
            params.closeAt = Int64(closeDate.timeIntervalSince1970)
        }
        do {
            let poll = try await Poll.create(params: params)
            let messageParams = UserMessageCreateParams(message: poll.title)
            messageParams.pollId = poll.pollId
            await model.sendMessage(params: messageParams)
            dismiss()
        } catch {
            self.error = error
        }
    }
}

// MARK: - Voting

extension GroupChannelModel {
    func vote(for option: PollOption, in message: UserMessage) async {
        guard let poll = message.poll else { return }
        var optionIds = poll.votedPollOptionIds
        if optionIds.contains(option.pollOptionId) {
            optionIds.removeAll { $0 == option.pollOptionId }
        } else if poll.allowMultipleVotes {
            optionIds.append(option.pollOptionId)
        } else {
            optionIds = [option.pollOptionId]
        }
        do {
            // `votePoll` replaces all the votes of the current user with `pollOptionIds`.
            let event = try await channel.votePoll(pollId: poll.pollId, pollOptionIds: optionIds)
            // The message collection may already have applied the vote to the message in place.
            // Applying the event again is ignored, and the poll stays right even without a collection.
            _ = message.apply(pollVoteEvent: event)
            refresh(message)
        } catch {
            self.error = error
        }
    }

    func addOption(_ text: String, to poll: Poll, in message: UserMessage) async {
        do {
            let updatedPoll = try await channel.addPollOption(pollId: poll.pollId, optionText: text)
            _ = message.apply(poll: updatedPoll)
            refresh(message)
        } catch {
            self.error = error
        }
    }

    func close(_ poll: Poll, in message: UserMessage) async {
        do {
            let closedPoll = try await channel.closePoll(pollId: poll.pollId)
            _ = message.apply(poll: closedPoll)
            refresh(message)
        } catch {
            self.error = error
        }
    }
}

// MARK: - Async wrappers

@MainActor
extension Poll {
    static func create(params: PollCreateParams) async throws -> Poll {
        try await withSendbirdResult { completion in
            create(params: params, completionHandler: completion)
        }
    }
}

@MainActor
extension BaseChannel {
    func votePoll(pollId: Int64, pollOptionIds: [Int64]) async throws -> PollVoteEvent {
        try await withSendbirdResult { completion in
            votePoll(pollId: pollId, pollOptionIds: pollOptionIds, completionHandler: completion)
        }
    }

    func addPollOption(pollId: Int64, optionText: String) async throws -> Poll {
        try await withSendbirdResult { completion in
            addPollOption(pollId: pollId, optionText: optionText, completionHandler: completion)
        }
    }

    func closePoll(pollId: Int64) async throws -> Poll {
        try await withSendbirdResult { completion in
            closePoll(pollId: pollId, completionHandler: completion)
        }
    }
}

private struct DraftOption: Identifiable {
    let id = UUID()
    var text = ""
}
