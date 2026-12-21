import SwiftUI
import UIKit

/// Shows the server list, and the game full screen on top of it.
final class SceneDelegate: UIResponder, UIWindowSceneDelegate {
    var window: UIWindow?
    private let store = ServerStore()

    func scene(
        _ scene: UIScene,
        willConnectTo session: UISceneSession,
        options connectionOptions: UIScene.ConnectionOptions
    ) {
        guard let windowScene = scene as? UIWindowScene else { return }
        let window = UIWindow(windowScene: windowScene)
        let list = ServerListView(store: store) { [weak self] server in
            self?.open(server, animated: true)
        }
        let root = UIHostingController(rootView: list)
        root.view.backgroundColor = .black
        window.rootViewController = root
        window.overrideUserInterfaceStyle = .dark
        window.makeKeyAndVisible()
        self.window = window

        // Go straight back into the game if that is where the player left off.
        if let server = store.autoOpenServer {
            DispatchQueue.main.async { self.open(server, animated: false) }
        }
    }

    private func open(_ server: Server, animated: Bool) {
        guard let root = window?.rootViewController, root.presentedViewController == nil else { return }
        store.autoOpenServer = server
        let game = GameViewController(server: server) { [weak self] in
            self?.store.autoOpenServer = nil
            self?.window?.rootViewController?.dismiss(animated: true)
        }
        game.modalPresentationStyle = .fullScreen
        root.present(game, animated: animated)
    }
}
