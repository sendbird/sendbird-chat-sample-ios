//
//  MentionUsersInMessageGroupChannelApp.swift
//  MentionUsersInMessageGroupChannelSwiftUI
//
//  Mentions in group channels: type @ in the message input to pick a member to mention.
//  Mentions are highlighted in messages, mentioned users see "Mentioned you",
//  and the channel list shows the number of unread mentions.
//

import SwiftUI
import SwiftUICommonModule

@main
struct MentionUsersInMessageGroupChannelApp: App {
    init() {
        SampleEnvironment.initializeSendbirdChat()
    }

    var body: some Scene {
        WindowGroup {
            GroupChannelSampleView(title: "Mention Users")
                .groupChannelInput(MentionInputBar())
                .messageContent(MentionContent())
                .messageAccessory(MentionedUsersAccessory())
                .groupChannelRowAccessory(UnreadMentionCountRowAccessory())
        }
    }
}

struct MentionContent: ContentProvider {
    func makeBody(_ item: MessageItem) -> some View {
        MentionMessageBubble(item: item)
    }
}

struct MentionedUsersAccessory: ContentProvider {
    func makeBody(_ item: MessageItem) -> some View {
        MentionedUsersLabel(item: item)
    }
}

struct UnreadMentionCountRowAccessory: ContentProvider {
    func makeBody(_ item: ChannelItem) -> some View {
        UnreadMentionCountBadge(item: item)
    }
}
