//
//  SceneDelegate.swift
//  BasicGruopChannel
//
//  Created by Ernest Hong on 2022/02/08.
//

import UIKit
import CommonModule

class SceneDelegate: UIResponder, UIWindowSceneDelegate {

    var window: UIWindow?

    func scene(_ scene: UIScene, willConnectTo session: UISceneSession, options connectionOptions: UIScene.ConnectionOptions) {
        guard let windowScene = scene as? UIWindowScene else { return }

        let window = UIWindow(windowScene: windowScene)
        window.backgroundColor = .systemBackground
        window.rootViewController = createLoginViewController()
        window.makeKeyAndVisible()
        self.window = window
    }

    private func createLoginViewController() -> UserLoginViewController {
        return UserLoginViewController(didConnectUser: { [weak self] _ in
            self?.presentMainViewController()
        })
    }

    private func presentMainViewController() {
        let tabBarController = UITabBarController()
        tabBarController.setViewControllers([
            UINavigationController(rootViewController: GroupChannelListViewController()),
            UINavigationController(rootViewController: SettingViewController())
        ], animated: false)
        tabBarController.modalPresentationStyle = .fullScreen
        window?.rootViewController?.present(tabBarController, animated: true)
    }

}
