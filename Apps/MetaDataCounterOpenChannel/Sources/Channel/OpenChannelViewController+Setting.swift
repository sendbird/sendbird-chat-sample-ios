//
//  OpenChannelViewController+Setting.swift
//  BasicOpenChannel
//
//  Created by Ernest Hong on 2022/03/04.
//

import UIKit
import SendbirdChatSDK
import CommonModule

extension OpenChannelViewController {
    
    @objc func didTouchSettingButton() {
        let actionSheet = UIAlertController(title: "Choose action for channel", message: nil, preferredStyle: .actionSheet)
        
        actionSheet.addAction(
            UIAlertAction(title: "Participant List", style: .default) { [weak self] _ in
                self?.pushMemberList()
            }
        )
        
        actionSheet.addAction(
            UIAlertAction(title: "Like Channel", style: .default) { [weak self] _ in
                self?.likeChannel()
            }
        )
        
        actionSheet.addAction(
            UIAlertAction(title: "Set background color", style: .default) { [weak self] _ in
                self?.addBackground()
            }
        )
        
        actionSheet.addAction(
            UIAlertAction(title: "Leave Channel", style: .destructive) { [weak self] _ in
                self?.presentLeaveChannelAlert()
            }
        )
        
        if settingUseCase.isCurrentOperator {
            actionSheet.addAction(
                UIAlertAction(title: "Update Channel Name", style: .default) { [weak self] _ in
                    self?.presentChangeChannelNameAlert()
                }
            )
            
            actionSheet.addAction(
                UIAlertAction(title: "Delete Channel", style: .destructive) { [weak self] _ in
                    self?.presentDeleteChannelAlert()
                }
            )
        }
        
        actionSheet.addAction(
            UIAlertAction(title: "Cancel", style: .cancel)
        )
        
        present(actionSheet, animated: true)
    }
    
    /// Increases the "likes" meta counter, creating it the first time.
    private func likeChannel() {
        metaDataCounterUseCase.getMetaDataCounter { [weak self] result in
            switch result {
            case .success(let counters):
                let completion: (Result<[String: Int], SBError>) -> Void = { result in
                    switch result {
                    case .success(let counters):
                        self?.presentAlert(title: "Success", message: "Like added. Likes: \(counters["likes"] ?? 0)", closeHandler: nil)
                    case .failure(let error):
                        self?.presentAlert(error: error)
                    }
                }
                if counters["likes"] == nil {
                    self?.metaDataCounterUseCase.addMetaDataCounter(completion: completion)
                } else {
                    self?.metaDataCounterUseCase.increaseMetaDataCounter(completion: completion)
                }
            case .failure(let error):
                self?.presentAlert(error: error)
            }
        }
    }
     
    /// Sets the "color" meta data to blue the first time, then switches it between blue and gray.
    private func addBackground() {
        metaDataCounterUseCase.getMetaData { [weak self] result in
            switch result {
            case .success(let metaData):
                let completion: (Result<[String: String], SBError>) -> Void = { result in
                    switch result {
                    case .success(let data):
                        if let hexString = data["color"] {
                            self?.view.backgroundColor = UIColor(hexString: hexString)
                        }
                    case .failure(let error):
                        self?.presentAlert(error: error)
                    }
                }
                if let color = metaData["color"] {
                    self?.metaDataCounterUseCase.updateMetaData(color: color == "#0000FF" ? "#808080" : "#0000FF", completion: completion)
                } else {
                    self?.metaDataCounterUseCase.addMetaData(completion: completion)
                }
            case .failure(let error):
                self?.presentAlert(error: error)
            }
        }
    }
    
    private func pushMemberList() {
        let memberListViewController = OpenChannelParticipantListViewController(channel: channel)
        
        navigationController?.pushViewController(memberListViewController, animated: true)
    }
    
    private func presentChangeChannelNameAlert() {
        presentTextFieldAlert(title: "Change channel name", message: nil, defaultTextFieldMessage: channel.name) { [weak self] editedName in
            self?.settingUseCase.updateChannelName(editedName) { result in
                switch result {
                case .success:
                    self?.navigationController?.popToRootViewController(animated: true)
                case .failure(let error):
                    self?.presentAlert(error: error)
                }
            }
        }
    }
    
    private func presentLeaveChannelAlert() {
        let alert = UIAlertController(title: "Exit Channel", message: "Are you sure you want to leave this channel?", preferredStyle: .alert)
        
        alert.addAction(UIAlertAction(title: "Cancel", style: .cancel))
        
        alert.addAction(UIAlertAction(title: "Exit", style: .destructive) { [weak self] _ in
            self?.settingUseCase.exitChannel { result in
                switch result {
                case .success:
                    self?.navigationController?.popToRootViewController(animated: true)
                case .failure(let error):
                    self?.presentAlert(error: error)
                }
            }
        })
        
        present(alert, animated: true)
    }
    
    private func presentDeleteChannelAlert() {
        let alert = UIAlertController(title: "Delete Channel", message: "Are you sure you want to delete this channel?", preferredStyle: .alert)
        
        alert.addAction(UIAlertAction(title: "Cancel", style: .cancel))
        
        alert.addAction(UIAlertAction(title: "Delete", style: .destructive) { [weak self] _ in
            self?.settingUseCase.deleteChannel { result in
                switch result {
                case .success:
                    self?.navigationController?.popToRootViewController(animated: true)
                case .failure(let error):
                    self?.presentAlert(error: error)
                }
            }
        })
        
        present(alert, animated: true)
    }
    
}
