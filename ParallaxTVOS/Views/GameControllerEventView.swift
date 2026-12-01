//
//  GameControllerEventView.swift
//  ParallaxTVOS
//
//  Wraps the entire app in a GCEventViewController. Toggles
//  controllerUserInteractionEnabled based on game state:
//  - true for menus (focus engine active, D-pad navigates, A selects)
//  - false for gameplay (all input goes to GameControllerManager)
//
//  Uses a Coordinator to keep the hosted SwiftUI content updated
//  when the parent view's state changes.
//

import SwiftUI
import GameController
import NetrekProtocol

struct GameControllerEventView<Content: View>: UIViewControllerRepresentable {
    var gameplayActive: Bool
    var content: Content

    @EnvironmentObject var universe: Universe
    @EnvironmentObject var gameStateManager: GameStateManager
    @EnvironmentObject var connectionManager: ServerConnectionManager
    @EnvironmentObject var eligibleTeams: EligibleTeams
    @Environment(\.keymapController) var keymapController
    @Environment(\.messagesController) var messagesController
    @Environment(\.help) var help
    @Environment(\.loginInformationController) var loginInformationController

    init(gameplayActive: Bool, @ViewBuilder content: () -> Content) {
        self.gameplayActive = gameplayActive
        self.content = content()
    }

    func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    class Coordinator {
        var hostingController: UIHostingController<AnyView>?
    }

    func makeUIViewController(context: Context) -> GCEventViewController {
        let controller = GCEventViewController()
        controller.controllerUserInteractionEnabled = !gameplayActive
        GameControllerManager.shared.gameTakesInput = gameplayActive

        let wrappedContent = AnyView(wrappedContentView)

        let hostingController = UIHostingController(rootView: wrappedContent)
        hostingController.view.backgroundColor = .clear
        context.coordinator.hostingController = hostingController

        controller.addChild(hostingController)
        controller.view.addSubview(hostingController.view)
        hostingController.view.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            hostingController.view.topAnchor.constraint(equalTo: controller.view.topAnchor),
            hostingController.view.bottomAnchor.constraint(equalTo: controller.view.bottomAnchor),
            hostingController.view.leadingAnchor.constraint(equalTo: controller.view.leadingAnchor),
            hostingController.view.trailingAnchor.constraint(equalTo: controller.view.trailingAnchor),
        ])
        hostingController.didMove(toParent: controller)

        return controller
    }

    func updateUIViewController(_ uiViewController: GCEventViewController, context: Context) {
        uiViewController.controllerUserInteractionEnabled = !gameplayActive
        GameControllerManager.shared.gameTakesInput = gameplayActive
        context.coordinator.hostingController?.rootView = AnyView(wrappedContentView)
    }

    /// Content with all environment objects forwarded through the UIKit bridge
    private var wrappedContentView: some View {
        content
            .environmentObject(universe)
            .environmentObject(gameStateManager)
            .environmentObject(connectionManager)
            .environmentObject(eligibleTeams)
            .environment(\.keymapController, keymapController)
            .environment(\.messagesController, messagesController)
            .environment(\.help, help)
            .environment(\.loginInformationController, loginInformationController)
    }
}
