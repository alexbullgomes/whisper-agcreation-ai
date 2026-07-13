import AppKit
import Foundation
import ServiceManagement
import os

// Settings-backed behaviors: login item, feedback sounds, idle model unload.
extension AppState {
    var launchAtLogin: Bool {
        get { SMAppService.mainApp.status == .enabled }
        set {
            do {
                if newValue {
                    try SMAppService.mainApp.register()
                } else {
                    try SMAppService.mainApp.unregister()
                }
            } catch {
                logger.error("Launch at login change failed: \(error.localizedDescription)")
                errorMessage = error.localizedDescription
            }
        }
    }

    func playFeedback(_ soundName: String) {
        guard soundFeedbackEnabled else { return }
        NSSound(named: soundName)?.play()
    }

    /// Frees ~1,5 GB after 5 minutes without recording (§12 Fase 5).
    func scheduleModelUnload() {
        cancelScheduledModelUnload()
        modelUnloadTask = Task {
            try? await Task.sleep(for: .seconds(300))
            guard !Task.isCancelled, mode == .idle else { return }
            await engine.unloadModel()
            isModelReadyForUse = false
            logger.info("Model unloaded after idle timeout")
        }
    }

    func cancelScheduledModelUnload() {
        modelUnloadTask?.cancel()
        modelUnloadTask = nil
    }

    /// Called when the user picks another model variant in Settings.
    func modelVariantChanged() {
        isModelReadyForUse = false
        Task { await engine.unloadModel() }
    }
}
