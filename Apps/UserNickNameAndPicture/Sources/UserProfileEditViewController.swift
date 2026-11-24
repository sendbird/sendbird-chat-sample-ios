//
//  ProfileEditViewController.swift
//  CommonModule
//
//  Created by Ernest Hong on 2022/02/14.
//

import UIKit
import PhotosUI
import CommonModule

public class UserProfileEditViewController: UIViewController {
    
    public typealias CompletionHandler = () -> Void
    
    private lazy var profileEditView: ProfileEditView = {
        let profileEditView = ProfileEditView { [weak self] in
            self?.imagePickerRouter.presentAlert()
        }
        profileEditView.placeholder = "Please write your nickname"
        
        if let currentUser = UserConnectionUseCase.shared.currentUser {
            profileEditView.setUsers([currentUser])
            profileEditView.text = currentUser.nickname
        }
        
        return profileEditView
    }()
    
    private let completion: CompletionHandler?
    
    private var selectedImageData: Data?
    
    private lazy var userUpdateUseCase = UserNicknameAndPictureUseCase()
    
    private lazy var cancelButtonItem = UIBarButtonItem(
        title: "Cancel",
        style: .plain,
        target: self,
        action: #selector(didTouchCancelButton)
    )
    
    private lazy var doneButtonItem = UIBarButtonItem(
        title: "Done",
        style: .done,
        target: self,
        action: #selector(didTouchUpdateButton)
    )
    
    private lazy var imagePickerRouter: ImagePickerRouter = {
        let imagePickerRouter = ImagePickerRouter(target: self, sourceTypes: [.photoLibrary])
        imagePickerRouter.delegate = self
        return imagePickerRouter
    }()
    
    public init(completion: CompletionHandler? = nil) {
        self.completion = completion
        super.init(nibName: nil, bundle: nil)
    }
    
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
    
    public override func viewDidLoad() {
        super.viewDidLoad()
        
        view.backgroundColor = .systemBackground
        setupNavigation()
        setupProfileEditView()
    }
    
    private func setupNavigation() {
        title = "Profile Image & Name"
        navigationItem.leftBarButtonItem = cancelButtonItem
        navigationItem.rightBarButtonItem = doneButtonItem
    }
    
    private func setupProfileEditView() {
        view.addSubview(profileEditView)
        profileEditView.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            profileEditView.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            profileEditView.leadingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.leadingAnchor),
            profileEditView.trailingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.trailingAnchor),
            profileEditView.heightAnchor.constraint(equalToConstant: 120)
        ])
    }
    
    @objc private func didTouchCancelButton() {
        dismiss(animated: true) { [weak self] in
            self?.completion?()
        }
    }
    
    @objc private func didTouchUpdateButton() {
        // An empty nickname would be saved as is, so the user must type one.
        let nickname = profileEditView.text?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        guard nickname.isEmpty == false else {
            presentAlert(title: "Nickname Required", message: "Please write your nickname.")
            return
        }
        doneButtonItem.isEnabled = false
        userUpdateUseCase.updateUserInfo(nickname: nickname, profileImage: selectedImageData) { [weak self] result in
            self?.doneButtonItem.isEnabled = true
            switch result {
            case .success:
                self?.dismiss(animated: true, completion: {
                    self?.completion?()
                })
            case .failure(let error):
                self?.presentAlert(error: error)
            }
        }
    }
    
}

// MARK: - ImagePickerRouterDelegate

extension UserProfileEditViewController: ImagePickerRouterDelegate {

    public func imagePickerRouter(_ imagePickerRouter: ImagePickerRouter, didFinishPickingMediaFile mediaFile: ImagePickerMediaFile) {
        guard let image = UIImage(data: mediaFile.data) else { return }
        
        profileEditView.setImage(image)
        // The picker can return HEIC. Uploads a JPEG of avatar size, which every client can show.
        selectedImageData = image.resizedForProfile().jpegData(compressionQuality: 0.8)
    }

}

private extension UIImage {
    /// The image scaled down so that its longer side is at most `maxLength` points.
    func resizedForProfile(maxLength: CGFloat = 512) -> UIImage {
        let scale = min(1, maxLength / max(size.width, size.height))
        guard scale < 1 else { return self }
        let newSize = CGSize(width: size.width * scale, height: size.height * scale)
        return UIGraphicsImageRenderer(size: newSize).image { _ in draw(in: CGRect(origin: .zero, size: newSize)) }
    }
}
