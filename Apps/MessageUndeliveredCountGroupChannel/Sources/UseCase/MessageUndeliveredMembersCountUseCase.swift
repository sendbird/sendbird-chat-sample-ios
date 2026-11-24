//
//  MessageUndeliveredMembersCountUseCase.swift
//  MessageUndeliveredCountGroupChannel
//
//  Created by Yogesh Veeraraj on 03.04.22.
//  Copyright © 2022 Sendbird. All rights reserved.
//

import SendbirdChatSDK
import UIKit

final class MessageUndeliveredMembersCountUseCase {
    private let channel: GroupChannel
    
    init(channel: GroupChannel) {
        self.channel = channel
    }
    
    private func getMessageUndeliveredMembersCount(for message: BaseMessage) -> Int {
        return channel.getUndeliveredMemberCount(message)
    }
    
    /// "✓" while some members have not received the message, "✓✓" once every member received it.
    /// A connected member's SDK acknowledges messages automatically. An offline member's app marks them as delivered
    /// with `SendbirdChat.markAsDelivered(remoteNotificationPayload:)` when the push notification arrives.
    /// Supergroup channels don't track delivery, and the count is always 0 there, so this returns `nil`.
    /// Without delivery data, for example when delivery receipts are off for the application, the count is always 0,
    /// so this returns "✓?" instead of claiming the message was delivered.
    func getUndeliveredMessageStatus(for message: BaseMessage) -> String? {
        guard channel.isSuper == false else { return nil }
        let hasDeliveryData = channel.getDeliveryStatus(with: true).values.contains { $0.timestamp > 0 }
        guard hasDeliveryData else { return "✓?" }
        let count = getMessageUndeliveredMembersCount(for: message)
        return count > 0 ? "✓" : "✓✓"
    }
}
