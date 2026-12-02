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
    
    /// In the time zone of the device.
    /// A time window must start before it ends: split overnight windows into two windows.
    private let doNotDisturbSchedules = DayOfWeek.allCases.map { day in
        DndDayEntry(day: day, timeWindows: [DndTimeWindow(startHour: 12, startMinute: 15, endHour: 13, endMinute: 30)])
    }
    
    /// Clearing also resets the push trigger option and the push sound. Snoozing is kept.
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
    
    func getDND(completion: @escaping (Result<Bool, SBError>) -> Void) {
        SendbirdChat.getWeeklyDoNotDisturb { schedules, _, error in
            if let error = error {
                completion(.failure(error))
                return
            }
            completion(.success(schedules.contains { $0.timeWindows.isEmpty == false }))
        }
    }
    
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
    
    func getSnooze(completion: @escaping (Result<Bool, SBError>) -> Void) {
        SendbirdChat.getSnoozePeriod { enabled, _, endTimestamp, error in
            // For a user who has never snoozed, the SDK fails to read the server's response and returns
            // `unknownError` with snoozing off, so treat that error as off.
            if let error = error, error.code != ChatError.unknownError.rawValue {
                completion(.failure(error))
                return
            }
            // The server keeps `enabled` after the period ends, so the end time decides.
            let now = Int64(Date().timeIntervalSince1970 * 1000)
            completion(.success(enabled && endTimestamp > now))
        }
    }
}
