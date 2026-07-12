import SwiftUI

@main
struct WhisperAgcreationAIApp: App {
    @State private var appState = AppState()

    var body: some Scene {
        MenuBarExtra {
            ControlPanelView()
                .environment(appState)
        } label: {
            MenuBarIcon(mode: appState.mode)
        }
        .menuBarExtraStyle(.window)
    }
}
