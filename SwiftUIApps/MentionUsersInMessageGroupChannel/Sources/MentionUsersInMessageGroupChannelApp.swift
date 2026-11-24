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
                // The message input with the mention picker.
                .groupChannelInput { channel in
                    MentionInputBar(channel: channel)
                }
                // Messages with the mentions highlighted.
                .messageContent { message in
                    MentionMessageBubble(message: message)
                }
                // Who a message mentions.
                .messageAccessory { message in
                    MentionedUsersLabel(message: message)
                }
                // The number of unread mentions in each channel row.
                .groupChannelRowAccessory { channel in
                    UnreadMentionCountBadge(channel: channel)
                }
        }
    }
}
