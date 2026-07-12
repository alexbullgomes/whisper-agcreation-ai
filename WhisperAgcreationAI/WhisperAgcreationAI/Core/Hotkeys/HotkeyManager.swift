import AppKit
import Foundation
import KeyboardShortcuts

extension KeyboardShortcuts.Name {
    static let toggleDictation = Self("toggleDictation", default: .init(.m, modifiers: [.command]))
    static let toggleQuickNote = Self("toggleQuickNote", default: .init(.n, modifiers: [.option, .shift]))
    // Enabled only while recording, so Esc keeps working normally otherwise.
    static let cancelRecording = Self("cancelRecording", default: .init(.escape))
}

@MainActor
final class HotkeyManager {
    init(
        onToggleDictation: @escaping @MainActor () -> Void,
        onToggleQuickNote: @escaping @MainActor () -> Void,
        onCancelRecording: @escaping @MainActor () -> Void
    ) {
        KeyboardShortcuts.onKeyUp(for: .toggleDictation, action: onToggleDictation)
        KeyboardShortcuts.onKeyUp(for: .toggleQuickNote, action: onToggleQuickNote)
        KeyboardShortcuts.onKeyUp(for: .cancelRecording, action: onCancelRecording)
        KeyboardShortcuts.disable(.cancelRecording)
    }

    func setRecordingActive(_ active: Bool) {
        if active {
            KeyboardShortcuts.enable(.cancelRecording)
        } else {
            KeyboardShortcuts.disable(.cancelRecording)
        }
    }
}
