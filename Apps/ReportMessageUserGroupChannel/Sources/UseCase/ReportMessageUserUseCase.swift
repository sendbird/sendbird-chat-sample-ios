//
//  ReportMessageUserUseCase.swift
//  ReportMessageUserGroupChannel
//
//  Created by Yogesh Veeraraj on 28.04.22.
//  Copyright © 2022 Sendbird. All rights reserved.
//

import Foundation
import SendbirdChatSDK

protocol ReportMessageUserUseCaseDelegate: AnyObject {
    func reportMessageUserUseCase(
        _ useCase: ReportMessageUserUseCase,
        didSuccessReporting message: BaseMessage
    )
    
    func reportMessageUserUseCase(
        _ useCase: ReportMessageUserUseCase,
        didFailedReporting error: SBError
    )
    
    func reportMessageUserUseCase(
        _ useCase: ReportMessageUserUseCase,
        didSuccessReporting user: User
    )
    
    func reportMessageUserUseCase(
        _ useCase: ReportMessageUserUseCase,
        didSuccessReporting channel: GroupChannel
    )
}


final class ReportMessageUserUseCase {
    
    private let channel: GroupChannel
    
    weak var delegate: ReportMessageUserUseCaseDelegate?
    
    init(channel: GroupChannel) {
        self.channel = channel
    }
    
    func reportMessage(_ message: BaseMessage) {
        withReportCategory(named: "spam") { [weak self] category in
            self?.channel.reportMessage(message, reportCategoryInfo: category, reportDescription: "Message contains spamming information") { error in
                guard let self = self else {
                    return
                }
                if let error = error {
                    self.delegate?.reportMessageUserUseCase(self, didFailedReporting: error)
                } else {
                    self.delegate?.reportMessageUserUseCase(self, didSuccessReporting: message)
                }
            }
        }
    }
    
    func reportUser(_ user: User) {
        withReportCategory(named: "harassing") { [weak self] category in
            self?.channel.reportUser(user, reportCategoryInfo: category, reportDescription: "User is abusive") { error in
                guard let self = self else {
                    return
                }
                if let error = error {
                    self.delegate?.reportMessageUserUseCase(self, didFailedReporting: error)
                } else {
                    self.delegate?.reportMessageUserUseCase(self, didSuccessReporting: user)
                }
            }
        }
    }
    
    func reportChannel() {
        withReportCategory(named: "suspicious") { [weak self] category in
            self?.channel.report(reportCategoryInfo: category, reportDescription: "Suspicious") { error in
                guard let self = self else {
                    return
                }
                if let error = error {
                    self.delegate?.reportMessageUserUseCase(self, didFailedReporting: error)
                } else {
                    self.delegate?.reportMessageUserUseCase(self, didSuccessReporting: self.channel)
                }
            }
        }
    }
    
    /// Loads the report categories of the application with `SendbirdChat.getReportCategoryInfoList`
    /// and calls `completion` with the one named `name`, or with the first category when the application
    /// has no category with that name. The SDK keeps the list after the first request.
    private func withReportCategory(named name: String, completion: @escaping (ReportCategoryInfo) -> Void) {
        SendbirdChat.getReportCategoryInfoList { [weak self] categories, error in
            guard let self = self else {
                return
            }
            if let error = error {
                self.delegate?.reportMessageUserUseCase(self, didFailedReporting: error)
                return
            }
            guard let categories = categories, let category = self.category(named: name, in: categories) else {
                let error = SBError(
                    domain: "ReportMessageUserUseCase",
                    code: 0,
                    userInfo: [NSLocalizedDescriptionKey: "The application has no report category."]
                )
                self.delegate?.reportMessageUserUseCase(self, didFailedReporting: error)
                return
            }
            completion(category)
        }
    }
    
    private func category(named name: String, in categories: [ReportCategoryInfo]) -> ReportCategoryInfo? {
        categories.first { $0.name.caseInsensitiveCompare(name) == .orderedSame } ?? categories.first
    }

}
