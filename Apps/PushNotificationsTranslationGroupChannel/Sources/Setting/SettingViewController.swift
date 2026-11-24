//
//  SettingViewController.swift
//  BasicGruopChannel
//
//  Created by Ernest Hong on 2022/02/09.
//

import UIKit
import CommonModule

public final class SettingViewController: UIViewController {
    
    private lazy var stackView: UIStackView = {
        let stackView = UIStackView()
        stackView.axis = .vertical
        stackView.spacing = 16.0
        return stackView
    }()
    
    private lazy var editUserProfileButton: UIButton = {
        let editUserProfileButton = UIButton(frame: .zero)
        editUserProfileButton.addTarget(self, action: #selector(didTouchEditUserProfileButton(_:)), for: .touchUpInside)
        editUserProfileButton.setTitle("Edit User Profile", for: .normal)
        editUserProfileButton.setTitleColor(.systemBlue, for: .normal)
        return editUserProfileButton
    }()
    
    private lazy var pushSwitchView: UIView = {
        let stackView = UIStackView()
        stackView.axis = .horizontal
        stackView.spacing = 16.0
        
        let switchButton = UISwitch()
        switchButton.translatesAutoresizingMaskIntoConstraints = false
        switchButton.accessibilityLabel = "Push Notifications"
        switchButton.isOn = PushNotificationUseCase.isPushEnabled
        switchButton.addTarget(self, action: #selector(switchControlValueChanged(_:)), for: .valueChanged)
        
        let switchLabel = UILabel()
        switchLabel.translatesAutoresizingMaskIntoConstraints = false
        switchLabel.text = "Push Notifications"
        
        stackView.addArrangedSubview(switchLabel)
        stackView.addArrangedSubview(switchButton)
        return stackView
    }()
    
    /// The languages into which Sendbird translates the push notifications of the current user.
    private lazy var preferredLanguagesLabel: UILabel = {
        let label = UILabel()
        label.numberOfLines = 0
        label.font = .preferredFont(forTextStyle: .footnote)
        label.textColor = .secondaryLabel
        return label
    }()
    
    private lazy var translationUseCase = PushNotificationTranslationUseCase()
    
    private lazy var logoutButton: UIButton = {
        let logoutButton = UIButton(frame: .zero)
        logoutButton.addTarget(self, action: #selector(didTouchLogoutButton(_:)), for: .touchUpInside)
        logoutButton.setTitle("Logout", for: .normal)
        logoutButton.setTitleColor(.systemRed, for: .normal)
        return logoutButton
    }()
    
    private let usecase = PushNotificationUseCase()
    
    public init() {
        super.init(nibName: nil, bundle: nil)
        title = "Setting"
    }
    
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
    
    public override func viewDidLoad() {
        super.viewDidLoad()
        
        view.backgroundColor = .systemBackground
        
        view.addSubview(stackView)
        stackView.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            stackView.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            stackView.leadingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.leadingAnchor, constant: 16),
            stackView.trailingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.trailingAnchor, constant: -16),
        ])
        
        stackView.addArrangedSubview(editUserProfileButton)
        stackView.addArrangedSubview(logoutButton)
        stackView.addArrangedSubview(pushSwitchView)
        stackView.addArrangedSubview(preferredLanguagesLabel)
    }
    
    public override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        
        let languages = translationUseCase.currentPreferredLanguages
        preferredLanguagesLabel.text = "Push translation languages: \(languages.isEmpty ? "none" : languages.joined(separator: ", "))"
    }
    
    @objc private func switchControlValueChanged(_ sender: UISwitch) {
        usecase.setPushNotification(enable: sender.isOn) { [weak self] result in
            switch result {
            case .success:
                self?.presentAlert(title: "Success", message: sender.isOn ? "Push notifications turned on" : "Push notifications turned off")
            case .failure(let error):
                sender.setOn(!sender.isOn, animated: true)
                self?.presentAlert(error: error)
            }
        }
    }
    
    @objc private func didTouchEditUserProfileButton(_ sender: Any) {
        let profileEditViewController = ProfileEditViewController()
        let navigation = UINavigationController(rootViewController: profileEditViewController)
        
        present(navigation, animated: true)
    }
    
    @objc private func didTouchLogoutButton(_ sender: UIButton) {
        usecase.unregisterBeforeLogout {
            UserConnectionUseCase.shared.logout { [weak self] in
                self?.dismiss(animated: true)
            }
        }
    }
    
}
