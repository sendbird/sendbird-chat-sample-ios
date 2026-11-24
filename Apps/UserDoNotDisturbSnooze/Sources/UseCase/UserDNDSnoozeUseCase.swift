//
//  UserDNDSnoozeUseCase.swift
//  UserDoNotDisturbSnooze
//
//  Created by Yogesh Veeraraj on 02.05.22.
//  Copyright © 2022 Sendbird. All rights reserved.
//

import Foundation
import SendbirdChatSDK
import CommonModule

class UserDNDSnoozeUseCase {
    
    /// Do not disturb from 12:15 to 13:30 on every day of the week, in the time zone of the device.
    /// A time window must start before it ends: split overnight windows into two windows.
    private let doNotDisturbSchedules = DayOfWeek.allCases.map { day in
        DndDayEntry(day: day, timeWindows: [DndTimeWindow(startHour: 12, startMinute: 15, endHour: 13, endMinute: 30)])
    }
    
    /// Sets or clears the weekly Do Not Disturb schedule of the current user.
    /// Clearing resets all push preferences of the user, including the push trigger option, except snoozing.
    func setDND(enable: Bool, completion: @escaping (Result<Void, SBError>) -> Void) {
        let completionHandler: SBErrorHandler = { error in
            guard let error = error else {
                completion(.success(()))
                return
            }
            completion(.failure(error))
        }
        if enable {
            SendbirdChat.setWeeklyDoNotDisturb(schedules: doNotDisturbSchedules, timezone: .current, completionHandler: completionHandler)
        } else {
            SendbirdChat.clearWeeklyDoNotDisturb(completionHandler: completionHandler)
        }
    }
    
    /// Whether the current user has a weekly Do Not Disturb schedule.
    func getDND(completion: @escaping (Result<Bool, SBError>) -> Void) {
        SendbirdChat.getWeeklyDoNotDisturb { schedules, _, error in
            if let error = error {
                completion(.failure(error))
                return
            }
            completion(.success(schedules.contains { $0.timeWindows.isEmpty == false }))
        }
    }
    
    /// Snoozes push notifications from now until the same time tomorrow, or stops snoozing.
    func setSnooze(enable: Bool, completion: @escaping (Result<Void, SBError>) -> Void) {
        let startTimeStamp = Date().timeIntervalSince1970 * 1000
        guard let endTimeStamp = Date().nextDay()?.timeIntervalSince1970 else {
            completion(.failure(SBError(domain: "UserDNDSnoozeUseCase", code: 0, userInfo: [NSLocalizedDescriptionKey: "Cannot compute the end of the snooze period."])))
            return
        }
        SendbirdChat.setSnoozePeriod(enabled: enable, startTimestamp: Int64(startTimeStamp), endTimestamp: Int64(endTimeStamp*1000)) { error in
            guard let error = error else {
                completion(.success(()))
                return
            }
            completion(.failure(error))
        }
    }
    
    /// Whether push notifications of the current user are snoozed now.
    func getSnooze(completion: @escaping (Result<Bool, SBError>) -> Void) {
        SendbirdChat.getSnoozePeriod { enabled, _, endTimestamp, error in
            if let error = error {
                completion(.failure(error))
                return
            }
            // The server keeps `enabled` after the period ends, so the end time decides.
            let now = Int64(Date().timeIntervalSince1970 * 1000)
            completion(.success(enabled && endTimestamp > now))
        }
    }
}
