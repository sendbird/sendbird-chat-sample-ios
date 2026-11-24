//
//  GroupChannelViewController+FileMessage.swift
//  BasicGruopChannel
//
//  Created by Ernest Hong on 2022/02/11.
//

import UIKit
import SendbirdChatSDK
import CommonModule

extension GroupChannelViewController: ImagePickerRouterDelegate {

    func presentAttachFileAlert() {
        imagePickerRouter.presentAlert()
    }
    
    func imagePickerRouter(_ imagePickerRouter: ImagePickerRouter, didFinishPickingMediaFile mediaFile: ImagePickerMediaFile) {
        targetMessageForScrolling = fileMessageUseCase.sendFile(.init(data: mediaFile.data, name: mediaFile.name, mimeType: mediaFile.mimeType)) { [weak self] result in
            switch result {
            case .success(let sendedMessage):
                self?.targetMessageForScrolling = sendedMessage
            case .failure(let error) where error.code == ChatError.fileUploadCanceled.rawValue:
                // The user canceled the upload. The SDK drops the canceled message from the collection,
                // so remove it from the list as well.
                guard let requestId = self?.fileMessageUseCase.currentFileMessage?.requestId else { return }
                self?.messageListUseCase.messages.removeAll { $0.requestId == requestId }
            case .failure(let error):
                self?.presentAlert(error: error)
            }
        }
    }

}

extension GroupChannelViewController: TrackAndCancelFileUploadUseCaseDelegate {
    func trackAndCancelFileUploadUseCase(_ usecase: TrackAndCancelFileUploadUseCase, willUploadMessage message: FileMessage?) {
        isUploadingFile = true
        progressView.progress = 0
        guard alertView.presentingViewController == nil else { return }

        present(alertView, animated: true, completion: {
            let margin: CGFloat = 8.0
            let rect = CGRect(x: margin, y: 72.0, width: self.alertView.view.frame.width - margin * 2.0, height: 2.0)
            self.progressView.frame = rect
            self.alertView.view.addSubview(self.progressView)
            // The upload can finish while the alert is appearing.
            if self.isUploadingFile == false {
                self.alertView.dismiss(animated: true)
            }
        })
    }
    
    func trackAndCancelFileUploadUseCase(_ usecase: TrackAndCancelFileUploadUseCase, didSuccessUploadMessage message: FileMessage) {
        finishUpload()
    }
    
    func trackAndCancelFileUploadUseCase(_ usecase: TrackAndCancelFileUploadUseCase, didFailedUploadMessage error: SBError) {
        finishUpload()
    }

    func trackAndCancelFileUploadUseCase(_ usecase: TrackAndCancelFileUploadUseCase, fileProgress progress: Float) {
        progressView.progress = progress
    }

    private func finishUpload() {
        isUploadingFile = false
        // While the alert is appearing, its presentation completion dismisses it.
        guard alertView.presentingViewController != nil, alertView.isBeingPresented == false, alertView.isBeingDismissed == false else { return }
        alertView.dismiss(animated: true)
    }
}
