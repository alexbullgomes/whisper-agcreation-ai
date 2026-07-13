import Foundation
import Observation
import WhisperKit
import os

nonisolated struct ModelVariant: Identifiable, Hashable {
    /// Repo folder is `openai_whisper-<folderSuffix>`.
    let folderSuffix: String
    let displayName: String
    let approximateSize: String

    var id: String { folderSuffix }
}

@Observable
final class ModelManager {
    enum State: Equatable {
        case notDownloaded
        case downloading(Double)
        case ready(URL)
        case failed(String)
    }

    static let availableVariants: [ModelVariant] = [
        ModelVariant(folderSuffix: "large-v3-v20240930_turbo", displayName: "large-v3-turbo", approximateSize: "1,5 GB"),
        ModelVariant(folderSuffix: "small", displayName: "small", approximateSize: "~500 MB"),
        ModelVariant(folderSuffix: "base", displayName: "base", approximateSize: "~150 MB"),
    ]
    private static let variantKey = "selectedModelVariant"

    private(set) var state: State = .notDownloaded

    var selectedVariant: ModelVariant {
        didSet {
            guard oldValue != selectedVariant else { return }
            UserDefaults.standard.set(selectedVariant.folderSuffix, forKey: Self.variantKey)
            refreshState()
        }
    }

    var displayName: String { selectedVariant.displayName }
    var approximateSize: String { selectedVariant.approximateSize }
    private var variant: String { selectedVariant.folderSuffix }

    private let downloadBase: URL
    private let logger = Logger(subsystem: "com.agcreation.whisperai", category: "ModelManager")

    init(variant: String? = nil, downloadBase: URL? = nil) {
        self.downloadBase = downloadBase ?? FileManager.default
            .urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appending(path: "WhisperAgcreationAI/Models")
        let suffix = variant
            ?? UserDefaults.standard.string(forKey: Self.variantKey)
            ?? Self.availableVariants[0].folderSuffix
        self.selectedVariant = Self.availableVariants.first { $0.folderSuffix == suffix }
            ?? ModelVariant(folderSuffix: suffix, displayName: suffix, approximateSize: "")
        refreshState()
    }

    func download() async {
        guard !state.isDownloading else { return }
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

    private func refreshState() {
        guard !state.isDownloading else { return }
        if let cached = Self.existingModelFolder(base: downloadBase, variant: variant) {
            state = .ready(cached)
        } else {
            state = .notDownloaded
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
