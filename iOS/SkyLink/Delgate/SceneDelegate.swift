//
//  SceneDelegate.swift
//  VPNServer
//
//  Created by Developer on 10/6/25.
//


import UIKit
import SimplifiedAuthKit

class SceneDelegate: UIResponder, UIWindowSceneDelegate
{
    var window: UIWindow?

    func scene(_ scene: UIScene, openURLContexts URLContexts: Set<UIOpenURLContext>) {
        for context in URLContexts { GIDSignIn.sharedInstance.handle(context.url) }
    }
    
    func scene(_ scene: UIScene,willConnectTo session: UISceneSession,options connectionOptions: UIScene.ConnectionOptions)
    {
        guard let windowScene = scene as? UIWindowScene else { return }
        let window = UIWindow(windowScene: windowScene)
        let root = SplashViewController()
        let nav = UINavigationController(rootViewController: root)
        nav.view.backgroundColor = SkyLinkAssets.Colors.Themes.primary
        window.backgroundColor = SkyLinkAssets.Colors.Themes.primary
        window.rootViewController = nav

        self.window = window
        window.makeKeyAndVisible()
        for context in connectionOptions.urlContexts { GIDSignIn.sharedInstance.handle(context.url) }
        
    }
}
