import AppKit
import os

/// Pastes transcribed text into the frontmost app: saves the clipboard,
/// injects the text, synthesizes ⌘V and restores the clipboard (~300 ms).
/// Requires the Accessibility permission to post the key event.
@MainActor
enum TextInjector {
    private static let logger = Logger(subsystem: "com.agcreation.whisperai", category: "TextInjector")
    private static let vKeyCode: CGKeyCode = 9

    static var hasAccessibilityPermission: Bool {
        AXIsProcessTrusted()
    }

    static func requestAccessibilityPermission() {
        // kAXTrustedCheckOptionPrompt ("AXTrustedCheckOptionPrompt") is a C global the
        // Swift 6 checker rejects; the literal key is ABI-stable.
        let options = ["AXTrustedCheckOptionPrompt": true] as CFDictionary
        AXIsProcessTrustedWithOptions(options)
    }

    /// Returns false when the paste could not be posted (no Accessibility permission);
    /// the text stays in the clipboard in that case so the user can ⌘V manually.
    @discardableResult
    static func inject(_ text: String) -> Bool {
        let pasteboard = NSPasteboard.general
        let savedString = pasteboard.string(forType: .string)

        pasteboard.clearContents()
        pasteboard.setString(text, forType: .string)

        guard hasAccessibilityPermission else {
            logger.error("Accessibility permission missing; text left in clipboard")
            return false
        }

        guard
            let source = CGEventSource(stateID: .combinedSessionState),
            let keyDown = CGEvent(keyboardEventSource: source, virtualKey: vKeyCode, keyDown: true),
            let keyUp = CGEvent(keyboardEventSource: source, virtualKey: vKeyCode, keyDown: false)
        else {
            logger.error("Failed to create ⌘V key events; text left in clipboard")
            return false
        }
        keyDown.flags = .maskCommand
        keyUp.flags = .maskCommand
        keyDown.post(tap: .cghidEventTap)
        keyUp.post(tap: .cghidEventTap)

        Task {
            try? await Task.sleep(for: .milliseconds(300))
            pasteboard.clearContents()
            if let savedString {
                pasteboard.setString(savedString, forType: .string)
            }
        }
        return true
    }
}
