//
//  SceneDelegate.swift
//  PVOGame
//

import UIKit

class SceneDelegate: UIResponder, UIWindowSceneDelegate {
    var window: UIWindow?

    static func makeRootViewController() -> UINavigationController {
        let navigationController = UINavigationController(rootViewController: GameViewController())
        navigationController.isNavigationBarHidden = true
        return navigationController
    }

    func scene(
        _ scene: UIScene,
        willConnectTo session: UISceneSession,
        options connectionOptions: UIScene.ConnectionOptions
    ) {
        guard let windowScene = scene as? UIWindowScene else { return }

        let window = UIWindow(windowScene: windowScene)
        window.rootViewController = Self.makeRootViewController()
        window.makeKeyAndVisible()
        self.window = window
    }
}
