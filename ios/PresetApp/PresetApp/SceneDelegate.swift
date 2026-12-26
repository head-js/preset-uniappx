//
//  SceneDelegate.swift
//  PresetApp
//

import UIKit
import DCloudUniappRuntime

class SceneDelegate: UIResponder, UIWindowSceneDelegate {

    var window: UIWindow?
    private let sdkSceneDelegate = UniAppRootSceneDelegate()
    private var didStartUniAppX = false

    func scene(_ scene: UIScene, willConnectTo session: UISceneSession, options connectionOptions: UIScene.ConnectionOptions) {
        guard let windowScene = scene as? UIWindowScene else { return }

        let window = UIWindow(windowScene: windowScene)
        window.rootViewController = UIStoryboard(name: "Main", bundle: nil).instantiateInitialViewController()
        self.window = window
        window.makeKeyAndVisible()
    }

    func sceneDidBecomeActive(_ scene: UIScene) {
        if !didStartUniAppX {
            didStartUniAppX = true
            let options = UniAppXSDKStartOptions()
            options.openType = .present
            options.animationType = .none
            options.viewController = window?.rootViewController
            UniAppXSDK.start(options: options)
        }
        sdkSceneDelegate.sceneDidBecomeActive(scene)
    }

    func sceneWillResignActive(_ scene: UIScene) {
        sdkSceneDelegate.sceneWillResignActive(scene)
    }

    func sceneWillEnterForeground(_ scene: UIScene) {
        sdkSceneDelegate.sceneWillEnterForeground(scene)
    }

    func sceneDidEnterBackground(_ scene: UIScene) {
        sdkSceneDelegate.sceneDidEnterBackground(scene)
    }

    func scene(_ scene: UIScene, openURLContexts URLContexts: Set<UIOpenURLContext>) {
        sdkSceneDelegate.scene(scene, openURLContexts: URLContexts)
    }

    func scene(_ scene: UIScene, continue userActivity: NSUserActivity) {
        sdkSceneDelegate.scene(scene, continue: userActivity)
    }
}
