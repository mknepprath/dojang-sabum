import Combine
import SpriteKit
import UIKit

/// Hosts the SKView and presents the scene matching the session's current screen.
final class GameViewController: UIViewController {
    private let session: GameSession
    private let skView = SKView()
    private var screenObserver: AnyCancellable?
    private var presentedScreen: GameSession.Screen?

    init(session: GameSession) {
        self.session = session
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    override func loadView() {
        skView.ignoresSiblingOrder = true
        view = skView
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        // Scenes lay themselves out from their size, so wait for a real one.
        guard screenObserver == nil, skView.bounds.width > 0 else { return }
        screenObserver = session.$screen.sink { [weak self] in self?.present($0) }
    }

    private func present(_ screen: GameSession.Screen) {
        guard screen != presentedScreen else { return }
        let isFirst = presentedScreen == nil
        presentedScreen = screen

        let size = skView.bounds.size
        let scene: SKScene
        switch screen {
        case .mainMenu:
            scene = MainMenuScene(size: size) { [weak session] in session?.startClass() }
        case .playing:
            scene = ClassScene(size: size, controller: session.controller) { [weak session] in
                session?.showResults()
            }
        case .results(let report):
            scene = ResultsScene(size: size, report: report) { [weak session] in
                session?.returnToMenu()
            }
        }
        scene.scaleMode = .resizeFill

        if isFirst {
            skView.presentScene(scene)
        } else {
            skView.presentScene(scene, transition: .fade(withDuration: 0.4))
        }
    }
}
