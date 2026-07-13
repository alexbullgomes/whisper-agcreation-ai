import AppKit
import Foundation
import UniformTypeIdentifiers
import os

// Fase 4 Etapa A — local audio/video file → timestamped .md note.
extension AppState {
    func transcribeMediaFile() {
        guard mode == .idle else { return }
        guard case let .ready(modelFolder) = modelManager.state else {
            errorMessage = String(localized: "Baixe o modelo antes de transcrever.")
            return
        }
        if notesStore.folderURL == nil {
            notesStore.chooseFolder()
            guard notesStore.folderURL != nil else {
                errorMessage = String(localized: "Escolha uma pasta para salvar as transcrições.")
                return
            }
        }

        NSApp.activate(ignoringOtherApps: true)
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        panel.allowedContentTypes = [.audiovisualContent]
        panel.message = String(localized: "Escolha um arquivo de áudio ou vídeo para transcrever.")
        panel.prompt = String(localized: "Transcrever")
        guard panel.runModal() == .OK, let url = panel.url else { return }

        errorMessage = nil
        transcript = ""
        cancelScheduledModelUnload()
        mode = .processing
        infoMessage = String(localized: "Transcrevendo \(url.lastPathComponent)…")

        Task {
            do {
                try await engine.loadModel(at: modelFolder)
                let samples = try await MediaFileLoader.loadSamples(from: url)
                let segments = try await engine.transcribeWithSegments(samples, languageCode: whisperLanguage)
                guard !segments.isEmpty else {
                    infoMessage = String(localized: "Nenhuma fala detectada em \(url.lastPathComponent).")
                    mode = .idle
                    return
                }
                let filename = try saveFileTranscription(segments: segments, sourceName: url.lastPathComponent, sampleCount: samples.count)
                transcript = segments.map(\.text).joined(separator: " ")
                infoMessage = String(localized: "Transcrição salva: \(filename)")
                playFeedback("Pop")
            } catch {
                logger.error("File transcription failed: \(error.localizedDescription)")
                errorMessage = error.localizedDescription
            }
            mode = .idle
            scheduleModelUnload()
        }
    }

    private func saveFileTranscription(
        segments: [TranscriptionEngine.Segment],
        sourceName: String,
        sampleCount: Int
    ) throws -> String {
        let date = Date()
        let body = """
        Arquivo: `\(sourceName)`

        ## Transcrição

        \(MarkdownFormatter.timestampBlocks(segments.map { ($0.start, $0.text) }))
        """
        let document = MarkdownFormatter.document(
            type: .arquivo,
            date: date,
            duration: .seconds(Double(sampleCount) / MicCaptureService.sampleRate),
            model: modelManager.displayName,
            transcript: body
        )
        let filename = MarkdownFormatter.filename(date: date, type: .arquivo)
        try notesStore.save(markdown: document, filename: filename)
        return filename
    }
}
