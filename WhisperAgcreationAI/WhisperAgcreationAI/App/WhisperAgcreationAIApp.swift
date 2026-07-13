import SwiftUI

@main
struct WhisperAgcreationAIApp: App {
    @State private var appState: AppState
    @State private var recordingPill: RecordingPillWindow

    init() {
        let state = AppState()
        _appState = State(initialValue: state)
        _recordingPill = State(initialValue: RecordingPillWindow(appState: state))
    }

    var body: some Scene {
        MenuBarExtra {
            ControlPanelView()
                .environment(appState)
        } label: {
            MenuBarIcon(mode: appState.mode)
        }
        .menuBarExtraStyle(.window)

        Settings {
            SettingsView()
                .environment(appState)
        }
    }
}
