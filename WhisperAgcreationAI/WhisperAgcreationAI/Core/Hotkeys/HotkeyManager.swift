import AppKit
import Foundation
import KeyboardShortcuts

extension KeyboardShortcuts.Name {
    static let toggleDictation = Self("toggleDictation", default: .init(.m, modifiers: [.command]))
    // Enabled only while dictating, so Esc keeps working normally otherwise.
    static let cancelDictation = Self("cancelDictation", default: .init(.escape))
}

@MainActor
final class HotkeyManager {
    init(onToggleDictation: @escaping @MainActor () -> Void, onCancelDictation: @escaping @MainActor () -> Void) {
        KeyboardShortcuts.onKeyUp(for: .toggleDictation, action: onToggleDictation)
        KeyboardShortcuts.onKeyUp(for: .cancelDictation, action: onCancelDictation)
        KeyboardShortcuts.disable(.cancelDictation)
    }

    func setDictationActive(_ active: Bool) {
        if active {
            KeyboardShortcuts.enable(.cancelDictation)
        } else {
            KeyboardShortcuts.disable(.cancelDictation)
        }
    }
}
