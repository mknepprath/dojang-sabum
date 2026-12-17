import SwiftUI

@main
struct DojangSabumApp: App {
    @StateObject private var session = GameSession()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(session)
                .preferredColorScheme(.dark)
                .statusBarHidden()
        }
    }
}

/// Decides which scene is on screen and owns the class being played.
@MainActor
final class GameSession: ObservableObject {
    enum Screen: Equatable {
        case mainMenu
        case playing
        case results(ClassReport)
    }

    @Published private(set) var screen: Screen = .mainMenu
    private(set) var controller = ClassController.sample()

    init() {
        #if DEBUG
        // `-screen class` or `-screen results` opens a scene directly, for screenshots.
        switch UserDefaults.standard.string(forKey: "screen") {
        case "class": startClass()
        case "results": screen = .results(controller.makeReport())
        default: break
        }
        #endif
    }

    func startClass() {
        // A second tap during the transition must not swap the class out from under the scene.
        guard screen != .playing else { return }
        controller = ClassController.sample()
        controller.start()
        screen = .playing
    }

    func showResults() {
        guard screen == .playing else { return }
        screen = .results(controller.makeReport())
    }

    func returnToMenu() {
        screen = .mainMenu
    }
}

/// Space the SwiftUI overlay takes from the floor. The scene reads the same values so
/// nothing is drawn underneath a panel.
enum OverlayLayout {
    static let topHeight: CGFloat = 116
    static func bottomHeight(in height: CGFloat) -> CGFloat { max(height * 0.29, 220) }
}

struct RootView: View {
    @EnvironmentObject private var session: GameSession

    var body: some View {
        GeometryReader { proxy in
            ZStack {
                GameContainerView(session: session)
                    .ignoresSafeArea()
                if session.screen == .playing {
                    VStack(spacing: 0) {
                        VStack(spacing: 6) {
                            StatusBarView(controller: session.controller)
                            KyosanimStatusView(controller: session.controller)
                        }
                        .frame(height: OverlayLayout.topHeight)
                        Spacer(minLength: 0)
                        CommandPanelView(controller: session.controller)
                            .frame(height: OverlayLayout.bottomHeight(in: proxy.size.height))
                    }
                    .dynamicTypeSize(...DynamicTypeSize.xLarge)
                }
            }
        }
        .background(Color.black.ignoresSafeArea())
    }
}

struct GameContainerView: UIViewControllerRepresentable {
    let session: GameSession

    func makeUIViewController(context: Context) -> GameViewController {
        GameViewController(session: session)
    }

    func updateUIViewController(_ controller: GameViewController, context: Context) {}
}
