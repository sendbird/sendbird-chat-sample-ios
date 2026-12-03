//
//  MessageUndeliveredCountGroupChannelApp.swift
//  MessageUndeliveredCountGroupChannelSwiftUI
//
//  Show whether your messages reached the devices of the other members with
//  `GroupChannel.getUndeliveredMemberCount(_:)`: one check mark while some members have not received
//  a message, two check marks once every member received it or read it.
//

import SwiftUI
import SwiftUICommonModule
@preconcurrency import SendbirdChatSDK

@main
struct MessageUndeliveredCountGroupChannelApp: App {
    init() {
        SampleEnvironment.initializeSendbirdChat()
    }

    var body: some Scene {
        WindowGroup {
            GroupChannelSampleView(title: "Message Undelivered Count")
                .messageAccessory(DeliveryStatusAccessory())
        }
    }
}

struct DeliveryStatusAccessory: ContentProvider {
    func makeBody(_ item: MessageItem) -> some View {
        DeliveryStatusLabel(item: item)
    }
}

/// A member counts as undelivered until their app calls `SendbirdChat.markAsDelivered(remoteNotificationPayload:)` for
/// the push notification of the message. The SDK sends no other delivery receipt, so a member who reads the message
/// without receiving its push notification, for example with the app open, stays undelivered. The label therefore
/// checks the read receipts first. The message collection reports delivery and read updates as channel updates, so the
/// label reads `model.channel` to redraw on them. Supergroup channels don't track delivery.
struct DeliveryStatusLabel: View {
    let item: MessageItem
    @Environment(GroupChannelModel.self) private var model

    var body: some View {
        let message = item.message
        if message.isMine, message.sendingStatus == .succeeded, model.channel.isSuper == false {
            Text(statusText)
                .font(.caption)
                .foregroundStyle(isDelivered ? Color.accentColor : Color.secondary)
        }
    }

    /// Without read receipts, `getUnreadMemberCount(_:)` returns 0 for every message.
    private var isReadByEveryone: Bool {
        let hasReadData = model.channel.getReadStatus(with: true).values.contains { $0.lastSeenAt > 0 }
        return hasReadData && model.channel.getUnreadMemberCount(item.message) == 0
    }

    /// Without delivery data, for example when the delivery receipt feature is not enabled for the application,
    /// `getUndeliveredMemberCount(_:)` returns 0 for every message.
    private var hasDeliveryData: Bool {
        model.channel.getDeliveryStatus(with: true).values.contains { $0.timestamp > 0 }
    }

    private var isDelivered: Bool {
        isReadByEveryone || (hasDeliveryData && model.channel.getUndeliveredMemberCount(item.message) == 0)
    }

    private var statusText: String {
        if isReadByEveryone { return "✓✓ Read" }
        guard hasDeliveryData else { return "✓ Sent, delivery unknown" }
        let undeliveredCount = model.channel.getUndeliveredMemberCount(item.message)
        return undeliveredCount > 0 ? "✓ Sent, \(undeliveredCount) not delivered" : "✓✓ Delivered"
    }
}
