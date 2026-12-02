//
//  MessageUndeliveredCountGroupChannelApp.swift
//  MessageUndeliveredCountGroupChannelSwiftUI
//
//  Show whether your messages reached the devices of the other members with
//  `GroupChannel.getUndeliveredMemberCount(_:)`: one check mark while some members have not received
//  a message, two check marks once every member received it.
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

/// A member counts as undelivered until the message reaches their device: a connected member's SDK acknowledges it
/// automatically, and an offline member's app marks it with `SendbirdChat.markAsDelivered(remoteNotificationPayload:)`
/// when the push notification arrives. The message collection reports delivery updates as channel updates, so the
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

    /// Without delivery data, for example when the delivery receipt feature is not enabled for the application,
    /// `getUndeliveredMemberCount(_:)` returns 0 for every message.
    private var hasDeliveryData: Bool {
        model.channel.getDeliveryStatus(with: true).values.contains { $0.timestamp > 0 }
    }

    private var isDelivered: Bool {
        hasDeliveryData && model.channel.getUndeliveredMemberCount(item.message) == 0
    }

    private var statusText: String {
        guard hasDeliveryData else { return "✓ Sent, delivery unknown" }
        let undeliveredCount = model.channel.getUndeliveredMemberCount(item.message)
        return undeliveredCount > 0 ? "✓ Sent, \(undeliveredCount) not delivered" : "✓✓ Delivered"
    }
}
