import SwiftUI

struct MenuBarIcon: View {
    let mode: AppState.Mode

    var body: some View {
        Image(systemName: "waveform")
            .foregroundStyle(isRecording ? AnyShapeStyle(.red.opacity(0.85)) : AnyShapeStyle(.primary))
            .symbolEffect(.pulse, isActive: mode == .processing)
    }

    private var isRecording: Bool {
        mode == .recordingMeeting || mode == .dictating
    }
}
