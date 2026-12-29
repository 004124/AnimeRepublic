import SwiftUI
import UIKit

final class AnimeAppDelegate: NSObject, UIApplicationDelegate {
    /// 全局方向锁：平时只竖屏，播放器里允许横竖屏
    static var orientationLock: UIInterfaceOrientationMask = .portrait

    func application(_ application: UIApplication,
                     supportedInterfaceOrientationsFor window: UIWindow?) -> UIInterfaceOrientationMask {
        AnimeAppDelegate.orientationLock
    }
}

enum AnimeOrientation {
    static func force(_ mask: UIInterfaceOrientationMask) {
        AnimeAppDelegate.orientationLock = mask
        guard let scene = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).first else { return }
        scene.windows.forEach { $0.rootViewController?.setNeedsUpdateOfSupportedInterfaceOrientations() }
        let apply = {
            scene.requestGeometryUpdate(.iOS(interfaceOrientations: mask)) { _ in }
        }
        let retryIfNeeded = {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.18) {
                let o = scene.interfaceOrientation
                let satisfied: Bool
                if mask.contains(.portrait) && (o == .portrait || o == .portraitUpsideDown) {
                    satisfied = true
                } else if mask.contains(.landscape) && (o == .landscapeLeft || o == .landscapeRight) {
                    satisfied = true
                } else {
                    satisfied = false
                }
                if !satisfied {
                    scene.windows.forEach { $0.rootViewController?.setNeedsUpdateOfSupportedInterfaceOrientations() }
                    apply()
                }
            }
        }
        if Thread.isMainThread {
            // 先让根控制器刷新 supportedInterfaceOrientations，再请求方向更新，避免偶发请求失效
            DispatchQueue.main.async {
                apply()
                retryIfNeeded()
            }
        } else {
            DispatchQueue.main.async {
                apply()
                retryIfNeeded()
            }
        }
    }
}

@main
struct AnimeRepublicApp: App {
    @UIApplicationDelegateAdaptor(AnimeAppDelegate.self) private var appDelegate

    init() {
        AnimeFont.registerFonts()
    }

    var body: some Scene {
        WindowGroup {
            AnimeLaunchContainer()
                .tint(AnimeColor.blue)
        }
    }
}
