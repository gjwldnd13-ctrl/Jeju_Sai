//
//  SceneDelegate.swift
//  TravelGuide
//
//  Created by 장주진 on 12/11/26.
//

import UIKit

class SceneDelegate: UIResponder, UIWindowSceneDelegate {

    var window: UIWindow?


    func scene(_ scene: UIScene, willConnectTo session: UISceneSession, options connectionOptions: UIScene.ConnectionOptions) {
        // Use this method to optionally configure and attach the UIWindow `window` to the provided UIWindowScene `scene`.
        // If using a storyboard, the `window` property will automatically be initialized and attached to the scene.
        // This delegate does not imply the connecting scene or session are new (see `application:configurationForConnectingSceneSession` instead).
        guard let _ = (scene as? UIWindowScene) else { return }
        // 앱은 항상 라이트로 시작한다. 마이에서 다크로 바꿨다면 그 설정만 따른다.
        window?.overrideUserInterfaceStyle = AppAppearance.style
        // 온보딩을 마친 지 24시간이 지나지 않았으면 온보딩 없이 바로 지도(메인 탭)로 간다.
        if OnboardingStore.isFresh {
            window?.rootViewController = UIStoryboard(name: "Main", bundle: nil).instantiateInitialViewController()
        }
    }

    func sceneDidDisconnect(_ scene: UIScene) {
        // Called as the scene is being released by the system.
        // This occurs shortly after the scene enters the background, or when its session is discarded.
        // Release any resources associated with this scene that can be re-created the next time the scene connects.
        // The scene may re-connect later, as its session was not necessarily discarded (see `application:didDiscardSceneSessions` instead).
    }

    func sceneDidBecomeActive(_ scene: UIScene) {
        // Called when the scene has moved from an inactive state to an active state.
        // iPad가 세로 창으로 복원되면 지도와 온보딩 모두 가로 방향을 요청한다.
        if let windowScene = scene as? UIWindowScene,
           windowScene.traitCollection.userInterfaceIdiom == .pad,
           !windowScene.effectiveGeometry.interfaceOrientation.isLandscape {
            windowScene.requestGeometryUpdate(.iOS(interfaceOrientations: .landscape))
        }
        Task { await PlaceCatalog.refresh() }
    }

    func sceneWillResignActive(_ scene: UIScene) {
        // Called when the scene will move from an active state to an inactive state.
        // This may occur due to temporary interruptions (ex. an incoming phone call).
    }

    /// 앱을 켠 채로 24시간이 지났다면, 지도(홈)에 있을 때 다시 앞으로 오는 순간 온보딩으로 보낸다.
    private func renewSetupIfNeeded() {
        guard !OnboardingStore.isFresh, let tabs = window?.rootViewController as? UITabBarController,
              tabs.selectedIndex == 0, tabs.presentedViewController == nil,
              let navigation = tabs.selectedViewController as? UINavigationController,
              navigation.viewControllers.count == 1, navigation.topViewController?.presentedViewController == nil,
              let onboarding = UIStoryboard(name: "Onboarding", bundle: nil).instantiateInitialViewController(), let window else { return }
        UIView.transition(with: window, duration: 0.3, options: .transitionCrossDissolve) { window.rootViewController = onboarding }
    }

    func sceneWillEnterForeground(_ scene: UIScene) {
        renewSetupIfNeeded()
        // Called as the scene transitions from the background to the foreground.
        // Use this method to undo the changes made on entering the background.
    }

    func sceneDidEnterBackground(_ scene: UIScene) {
        // Called as the scene transitions from the foreground to the background.
        // Use this method to save data, release shared resources, and store enough scene-specific state information
        // to restore the scene back to its current state.
    }


}
