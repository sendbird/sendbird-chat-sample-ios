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
                .groupChannelInput { channel in
                    MentionInputBar(channel: channel)
                }
                .messageContent { message in
                    MentionMessageBubble(message: message)
                }
                .messageAccessory { message in
                    MentionedUsersLabel(message: message)
                }
                .groupChannelRowAccessory { channel in
                    UnreadMentionCountBadge(channel: channel)
                }
        }
    }
}
