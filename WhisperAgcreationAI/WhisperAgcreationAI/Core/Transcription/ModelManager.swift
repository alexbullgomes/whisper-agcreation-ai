import Foundation
import Observation
import WhisperKit
import os

@Observable
final class ModelManager {
    enum State: Equatable {
        case notDownloaded
        case downloading(Double)
        case ready(URL)
        case failed(String)
    }

    private(set) var state: State = .notDownloaded

    // Repo folder: openai_whisper-<variant>; swap here to test smaller models (base, small).
    let variant: String
    let displayName: String
    let approximateSize = "1,5 GB"

    private let downloadBase: URL
    private let logger = Logger(subsystem: "com.agcreation.whisperai", category: "ModelManager")

    init(
        variant: String = "large-v3-v20240930_turbo",
        displayName: String = "large-v3-turbo",
        downloadBase: URL? = nil
    ) {
        self.variant = variant
        self.displayName = displayName
        self.downloadBase = downloadBase ?? FileManager.default
            .urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appending(path: "WhisperAgcreationAI/Models")
        if let cached = Self.existingModelFolder(base: self.downloadBase, variant: variant) {
            state = .ready(cached)
        }
    }

    func download() async {
        guard state != .downloading(0), !state.isDownloading else { return }
        state = .downloading(0)
        do {
            let folder = try await WhisperKit.download(
                variant: variant,
                downloadBase: downloadBase,
                progressCallback: { progress in
                    Task { @MainActor [weak self] in
                        self?.state = .downloading(progress.fractionCompleted)
                    }
                }
            )
            state = .ready(folder)
            logger.info("Model \(self.variant) ready at \(folder.path)")
        } catch {
            logger.error("Model download failed: \(error.localizedDescription)")
            state = .failed(error.localizedDescription)
        }
    }

    private static func existingModelFolder(base: URL, variant: String) -> URL? {
        let folder = base.appending(path: "models/argmaxinc/whisperkit-coreml/openai_whisper-\(variant)")
        let contents = (try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []
        return contents.isEmpty ? nil : folder
    }
}

extension ModelManager.State {
    var isDownloading: Bool {
        if case .downloading = self { return true }
        return false
    }
}
