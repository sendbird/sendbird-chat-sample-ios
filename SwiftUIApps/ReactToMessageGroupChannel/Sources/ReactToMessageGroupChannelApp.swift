//
//  ReactToMessageGroupChannelApp.swift
//  ReactToMessageGroupChannelSwiftUI
//
//  Reactions on group channel messages: long-press a message to add an emoji reaction,
//  tap a reaction to add or remove yours, and see the reactions of other members update in real time.
//

import SwiftUI
import SwiftUICommonModule

@main
struct ReactToMessageGroupChannelApp: App {
    init() {
        SampleEnvironment.initializeSendbirdChat()
    }

    var body: some Scene {
        WindowGroup {
            GroupChannelSampleView(title: "React to Message") { channel in
                // Messages carry their reactions only when the message list parameters include them.
                GroupChannelView(channel: channel, makeParams: Reactions.messageListParams)
            }
            .messageAccessory(ReactionBarAccessory())
            .messageMenuItems(ReactionPickerMessageMenu())
        }
    }
}

struct ReactionBarAccessory: ContentProvider {
    func makeBody(_ item: MessageItem) -> some View {
        ReactionBar(item: item)
    }
}

struct ReactionPickerMessageMenu: ContentProvider {
    func makeBody(_ item: MessageItem) -> some View {
        ReactionPicker(item: item)
    }
}
