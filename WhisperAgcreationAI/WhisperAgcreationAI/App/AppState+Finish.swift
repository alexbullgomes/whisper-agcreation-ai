import AppKit
import Foundation
import os

// Delivery of the finished transcript (paste or .md note).
extension AppState {
    func finishRecording() {
        switch finishAction {
        case .showInPanel:
            break
        case .injectIntoActiveApp:
            deliverTranscriptToActiveApp()
        case .saveAsNote:
            saveTranscriptAsNote()
        }
    }

    private func deliverTranscriptToActiveApp() {
        guard !transcript.isEmpty else { return }
        if TextInjector.inject(transcript) {
            infoMessage = String(localized: "Texto colado no app ativo.")
            needsAccessibilityHelp = false
        } else {
            TextInjector.requestAccessibilityPermission()
            errorMessage = String(localized: "Sem permissão de Acessibilidade — o texto ficou no clipboard (⌘V para colar).")
            needsAccessibilityHelp = true
        }
    }

    private func saveTranscriptAsNote() {
        guard !transcript.isEmpty else {
            infoMessage = String(localized: "Nada transcrito — nota não salva.")
            return
        }
        let date = Date()
        let filename = MarkdownFormatter.filename(date: date, type: .nota)
        let document = MarkdownFormatter.document(
            type: .nota,
            date: date,
            duration: lastRecordingDuration,
            model: modelManager.displayName,
            transcript: transcript
        )
        do {
            try notesStore.save(markdown: document, filename: filename)
            infoMessage = String(localized: "Nota salva: \(filename)")
            NSSound(named: "Pop")?.play()
        } catch {
            logger.error("Note save failed: \(error.localizedDescription)")
            errorMessage = error.localizedDescription
        }
    }
}
