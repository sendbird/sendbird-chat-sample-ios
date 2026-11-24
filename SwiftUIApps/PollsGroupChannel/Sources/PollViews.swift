//
//  PollViews.swift
//  PollsGroupChannelSwiftUI
//

import SwiftUI
import SwiftUICommonModule
@preconcurrency import SendbirdChatSDK

// MARK: - Showing a poll

/// The poll of a user message, or the usual bubble for other messages.
struct PollMessageContent: View {
    let message: BaseMessage

    var body: some View {
        if let userMessage = message as? UserMessage, let poll = userMessage.poll {
            PollView(message: userMessage, poll: poll)
        } else {
            MessageBubble(message: message)
        }
    }
}

/// A poll: its title, status and options with their vote counts.
/// Tapping an option votes for it, or removes your vote.
struct PollView: View {
    let message: UserMessage
    let poll: Poll
    @Environment(GroupChannelModel.self) private var model
    @State private var isAddingOption = false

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
                    option: option,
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
                        Button("Add Option", systemImage: "plus") { isAddingOption = true }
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
        .textPrompt("Add Option", isPresented: $isAddingOption) { text in
            Task { await model.addOption(text, to: poll, in: message) }
        }
    }

    private var isCreator: Bool {
        poll.createdBy == SendbirdChat.getCurrentUser()?.userId
    }

    /// When the poll closes. `closeAt` is a Unix timestamp in seconds, or -1 when the poll never closes.
    private var closeDate: Date? {
        poll.closeAt > 0 ? Date(timeIntervalSince1970: TimeInterval(poll.closeAt)) : nil
    }

    /// Closed by its creator, or past its close time. The status can stay `.open` after `closeAt` until the poll is loaded again.
    private var isClosed: Bool {
        poll.status != .open || closeDate.map { $0 <= .now } ?? false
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

/// An option with its vote count and a bar showing its share of the voters.
struct PollOptionRow: View {
    let option: PollOption
    let isVoted: Bool
    let voterCount: Int64
    let onTap: () -> Void

    var body: some View {
        Button(action: onTap) {
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Image(systemName: isVoted ? "checkmark.circle.fill" : "circle")
                        .foregroundStyle(isVoted ? Color.accentColor : .secondary)
                    Text(option.text)
                    Spacer()
                    Text("\(option.voteCount)")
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
        .accessibilityLabel(option.text)
        .accessibilityValue("\(option.voteCount)")
        .accessibilityAddTraits(isVoted ? [.isButton, .isSelected] : .isButton)
        .accessibilityIdentifier("poll.option.\(option.text)")
    }

    private var share: Double {
        voterCount > 0 ? Double(option.voteCount) / Double(voterCount) : 0
    }
}

// MARK: - Creating a poll

/// The default message input, with a button that opens the poll editor.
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
                .environment(model)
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
    @State private var error: Error?

    var body: some View {
        NavigationStack {
            Form {
                Section("Question") {
                    TextField("Ask a question", text: $title)
                        .accessibilityIdentifier("createPoll.title")
                }
                Section("Options") {
                    // Identifiable options keep each text field bound to its own option when one is deleted.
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
    /// Votes for an option, or removes the vote when the current user already voted for it.
    /// With multiple votes allowed, the other votes stay; otherwise the vote replaces them.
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
            // The message collection already applied the vote to the message in place and redrew the list.
            // Applying the event again is harmless, and the poll stays right even without a collection.
            _ = message.apply(pollVoteEvent: event)
            refresh()
        } catch {
            self.error = error
        }
    }

    /// Adds an option to a poll that allows user suggestions.
    func addOption(_ text: String, to poll: Poll, in message: UserMessage) async {
        do {
            let updatedPoll = try await channel.addPollOption(pollId: poll.pollId, optionText: text)
            _ = message.apply(poll: updatedPoll)
            refresh()
        } catch {
            self.error = error
        }
    }

    /// Closes a poll. Members can no longer vote.
    func close(_ poll: Poll, in message: UserMessage) async {
        do {
            let closedPoll = try await channel.closePoll(pollId: poll.pollId)
            _ = message.apply(poll: closedPoll)
            refresh()
        } catch {
            self.error = error
        }
    }
}

// MARK: - Async wrappers

@MainActor
extension Poll {
    /// Creates a poll. Send it in a message with `UserMessageCreateParams.pollId`.
    static func create(params: PollCreateParams) async throws -> Poll {
        try await withSendbirdResult { completion in
            create(params: params, completionHandler: completion)
        }
    }
}

@MainActor
extension BaseChannel {
    /// Replaces the current user's votes in a poll.
    func votePoll(pollId: Int64, pollOptionIds: [Int64]) async throws -> PollVoteEvent {
        try await withSendbirdResult { completion in
            votePoll(pollId: pollId, pollOptionIds: pollOptionIds, completionHandler: completion)
        }
    }

    /// Adds an option to a poll.
    func addPollOption(pollId: Int64, optionText: String) async throws -> Poll {
        try await withSendbirdResult { completion in
            addPollOption(pollId: pollId, optionText: optionText, completionHandler: completion)
        }
    }

    /// Closes a poll.
    func closePoll(pollId: Int64) async throws -> Poll {
        try await withSendbirdResult { completion in
            closePoll(pollId: pollId, completionHandler: completion)
        }
    }
}

/// An option being written in the poll creation form.
private struct DraftOption: Identifiable {
    let id = UUID()
    var text = ""
}
