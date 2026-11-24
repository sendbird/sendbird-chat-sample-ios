//
//  ScheduledMessageCell.swift
//  ScheduledMessagesGroupChannel
//
//  Created by Mihai Moisanu on 21.12.2022.
//  Copyright © 2022 Sendbird. All rights reserved.
//

import Foundation
import CommonModule
import SendbirdChatSDK

class ScheduledMessageCell : BasicMessageCell{
    override func configure(with message: BaseMessage) {
        super.configure(with: message)
        messageLabel.text = "\(message.scheduledDescription)\n\(message.message)"
    }
}

class ScheduledFileMessageCell: BasicFileCell{
    override func configure(with message: FileMessage) {
        super.configure(with: message)
        messageLabel.text = "\(message.scheduledDescription)\n\(message.name)"
    }
}

extension BaseMessage {
    /// When the scheduled message will be sent. `scheduledInfo.scheduledAt` is a Unix timestamp in milliseconds.
    var scheduledDescription: String {
        guard let scheduledAt = scheduledInfo?.scheduledAt else { return "Scheduled" }
        return "Scheduled for \(Date.sbu_from(scheduledAt).sbu_toString(format:.yyyyMMddhhmm))"
    }
}
