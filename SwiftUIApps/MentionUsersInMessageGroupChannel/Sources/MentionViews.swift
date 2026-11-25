//
//  MentionViews.swift
//  MentionUsersInMessageGroupChannelSwiftUI
//

import SwiftUI
import SwiftUICommonModule
@preconcurrency import SendbirdChatSDK

// MARK: - Mentioning

/// This sample matches mentions by nickname to keep it simple. To render mentions reliably even after nickname changes,
/// also send `UserMessageCreateParams.mentionedMessageTemplate` (for example "@{userId}") when the template feature
/// is enabled for your application.
struct MentionInputBar: View {
    let channel: GroupChannel
    @Environment(GroupChannelModel.self) private var model
    @State private var text = ""
    @State private var mentionedUsers: [User] = []

    var body: some View {
        VStack(spacing: 0) {
            if let query = mentionQuery {
                MentionSuggestionList(members: suggestions(for: query)) { member in
                    insertMention(of: member)
                }
            }
            HStack(alignment: .bottom, spacing: 8) {
                TextField("Message, @ to mention", text: $text, axis: .vertical)
                    .lineLimit(1...5)
                    .textFieldStyle(.roundedBorder)
                    .accessibilityIdentifier("messageInput.text")

                Button("Send", systemImage: "arrow.up.circle.fill") { send() }
                    .labelStyle(.iconOnly)
                    .font(.title2)
                    .disabled(text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    .accessibilityIdentifier("messageInput.send")
            }
            .padding(.horizontal)
            .padding(.vertical, 8)
        }
        .background(.bar)
    }

    /// By default, only the first ten mentioned users of a message are kept.
    private static let maxMentionedUsers = 10

    private var mentionQuery: String? {
        guard mentionedUsers.count < Self.maxMentionedUsers,
              let lastWord = text.split(omittingEmptySubsequences: false, whereSeparator: \.isWhitespace).last,
              lastWord.hasPrefix("@") else { return nil }
        return String(lastWord.dropFirst())
    }

    /// `GroupChannel.members` has all members of a group channel, but only some of a supergroup channel:
    /// in a supergroup channel, search with `createMemberListQuery` and `nicknameStartsWithFilter` instead.
    private func suggestions(for query: String) -> [Member] {
        let currentUserId = SendbirdChat.getCurrentUser()?.userId
        return channel.members
            .filter { member in
                member.userId != currentUserId
                    && (query.isEmpty
                        || member.displayName.lowercased().hasPrefix(query.lowercased())
                        || member.userId.lowercased().hasPrefix(query.lowercased()))
            }
            .sorted { $0.displayName.localizedStandardCompare($1.displayName) == .orderedAscending }
    }

    private func insertMention(of member: Member) {
        guard let range = text.range(of: "@", options: .backwards) else { return }
        text.replaceSubrange(range.lowerBound..., with: "@\(member.displayName) ")
        if mentionedUsers.contains(where: { $0.userId == member.userId }) == false {
            mentionedUsers.append(member)
        }
    }

    private func send() {
        let message = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let params = UserMessageCreateParams(message: message)
        let mentioned = mentionedUsers.filter { message.mentionRanges(of: $0.displayName).isEmpty == false }
        if mentioned.isEmpty == false {
            params.mentionType = .users
            // Setting the users, not only their IDs, lets the pending message show its mentions before the server accepts it.
            params.mentionedUsers = mentioned
        }
        text = ""
        mentionedUsers = []
        Task { await model.sendMessage(params: params) }
    }
}

struct MentionSuggestionList: View {
    let members: [Member]
    let onSelect: (Member) -> Void

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                ForEach(members, id: \.userId) { member in
                    Button {
                        onSelect(member)
                    } label: {
                        HStack {
                            AvatarView(user: member, size: 28)
                            Text(member.displayName)
                            Spacer()
                        }
                        .padding(.horizontal)
                        .padding(.vertical, 6)
                        .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("mention.suggestion.\(member.userId)")
                }
                if members.isEmpty {
                    Text("No matching members")
                        .foregroundStyle(.secondary)
                        .padding()
                }
            }
        }
        .frame(maxHeight: 180)
        .fixedSize(horizontal: false, vertical: true)
        .overlay(alignment: .top) { Divider() }
    }
}

// MARK: - Showing mentions

struct MentionMessageBubble: View {
    let message: BaseMessage
    @Environment(\.messageRevision) private var revision

    var body: some View {
        if message is UserMessage, message.mentionedUsers.isEmpty == false {
            Text(highlightedText)
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .foregroundStyle(message.isMine ? .white : .primary)
                .background(message.isMine ? Color.accentColor : Color(.secondarySystemBackground), in: .rect(cornerRadius: 16))
                .overlay {
                    if message.mentionsCurrentUser {
                        RoundedRectangle(cornerRadius: 16).stroke(.orange, lineWidth: 2)
                    }
                }
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("message.\(message.message)")
        } else {
            MessageBubble(message: message)
        }
    }

    private var highlightedText: AttributedString {
        var text = AttributedString(message.message)
        for user in message.mentionedUsers {
            for range in message.message.mentionRanges(of: user.displayName) {
                guard let lower = AttributedString.Index(range.lowerBound, within: text),
                      let upper = AttributedString.Index(range.upperBound, within: text) else { continue }
                text[lower..<upper].font = .body.bold()
                if message.isMine == false { text[lower..<upper].foregroundColor = .accentColor }
            }
        }
        return text
    }
}

struct MentionedUsersLabel: View {
    let message: BaseMessage
    @Environment(\.messageRevision) private var revision

    var body: some View {
        if message.mentionedUsers.isEmpty == false {
            Group {
                if message.mentionsCurrentUser {
                    Label("Mentioned you", systemImage: "at")
                        .foregroundStyle(.orange)
                } else {
                    Label(message.mentionedUsers.map(\.displayName).joined(separator: ", "), systemImage: "at")
                        .foregroundStyle(.secondary)
                }
            }
            .font(.caption2)
            .accessibilityIdentifier("mentions.\(message.message)")
        }
    }
}

struct UnreadMentionCountBadge: View {
    let channel: GroupChannel
    @Environment(\.channelRevision) private var revision

    var body: some View {
        if channel.unreadMentionCount > 0 {
            Label("\(channel.unreadMentionCount)", systemImage: "at")
                .font(.caption.bold())
                .foregroundStyle(.orange)
                .accessibilityIdentifier("mentionCount.\(channel.title)")
        }
    }
}

extension String {
    /// Matches only "@nickname" followed by a whitespace or the end, so "@Jo" doesn't match in "@John".
    func mentionRanges(of nickname: String) -> [Range<String.Index>] {
        var ranges: [Range<String.Index>] = []
        var searchStart = startIndex
        while let range = self.range(of: "@\(nickname)", range: searchStart..<endIndex) {
            if range.upperBound == endIndex || self[range.upperBound].isWhitespace {
                ranges.append(range)
            }
            searchStart = range.upperBound
        }
        return ranges
    }
}

extension BaseMessage {
    var mentionsCurrentUser: Bool {
        let currentUserId = SendbirdChat.getCurrentUser()?.userId
        return mentionedUsers.contains { $0.userId == currentUserId }
    }
}
