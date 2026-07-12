import Observation

@Observable
final class AppState {
    enum Mode {
        case idle
        case recordingMeeting
        case dictating
        case processing
    }

    var mode: Mode = .idle

    // Mock values for Phase 1 — replaced by real services in Phase 2+.
    var audioLevel: Double = 0.35
    var meetingElapsed: Duration = .zero
    var modelName: String = "large-v3-turbo"
    var languageCode: String = "auto"

    var isRecording: Bool {
        mode == .recordingMeeting || mode == .dictating
    }
}
