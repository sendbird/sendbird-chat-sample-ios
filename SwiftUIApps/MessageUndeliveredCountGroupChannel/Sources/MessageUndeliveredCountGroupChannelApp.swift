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
                .messageAccessory { message in
                    DeliveryStatusLabel(message: message)
                }
        }
    }
}

/// The delivery status of one of the current user's messages.
///
/// A message is delivered to a member once it reaches their device: the SDK of a connected member acknowledges it
/// automatically, and an offline member's app marks it with `SendbirdChat.markAsDelivered(remoteNotificationPayload:)`
/// when the push notification arrives. Until then the member counts as undelivered.
///
/// The SDK keeps the delivery status of every member in the channel object. The message collection of the channel
/// screen reports delivery updates as channel updates, and the screen redraws its rows, so the status stays up to date.
/// Supergroup channels don't track delivery, so the label is hidden there.
struct DeliveryStatusLabel: View {
    let message: BaseMessage
    @Environment(GroupChannelModel.self) private var model

    var body: some View {
        if message.isMine, message.sendingStatus == .succeeded, model.channel.isSuper == false {
            Text(statusText)
                .font(.caption)
                .foregroundStyle(isDelivered ? Color.accentColor : Color.secondary)
                .accessibilityIdentifier("delivery.\(message.message)")
        }
    }

    /// Whether the channel has delivery data for any member. Without it, for example when delivery receipts are off
    /// for the application in the Sendbird Dashboard, `getUndeliveredMemberCount(_:)` returns 0 for every message.
    private var hasDeliveryData: Bool {
        model.channel.getDeliveryStatus(with: true).values.contains { $0.timestamp > 0 }
    }

    private var isDelivered: Bool {
        hasDeliveryData && model.channel.getUndeliveredMemberCount(message) == 0
    }

    private var statusText: String {
        guard hasDeliveryData else { return "✓ Sent, delivery unknown" }
        let undeliveredCount = model.channel.getUndeliveredMemberCount(message)
        return undeliveredCount > 0 ? "✓ Sent, \(undeliveredCount) not delivered" : "✓✓ Delivered"
    }
}
