import XCTest
@testable import WhisperAgcreationAI

final class TranscriptionEngineTests: XCTestCase {
    func testTranscribeWithoutModelThrows() async {
        let engine = TranscriptionEngine()
        let samples = [Float](repeating: 0, count: 32000)
        do {
            _ = try await engine.transcribe(samples, languageCode: nil)
            XCTFail("Expected EngineError.modelNotLoaded")
        } catch let error as TranscriptionEngine.EngineError {
            XCTAssertEqual(error, .modelNotLoaded)
        } catch {
            XCTFail("Unexpected error: \(error)")
        }
    }

    func testTranscribeShortAudioReturnsEmptyBeforeThrowingCheck() async {
        // Less than 1 s of audio is ignored, but a missing model must still throw first.
        let engine = TranscriptionEngine()
        do {
            _ = try await engine.transcribe([0.0, 0.0], languageCode: nil)
            XCTFail("Expected EngineError.modelNotLoaded")
        } catch let error as TranscriptionEngine.EngineError {
            XCTAssertEqual(error, .modelNotLoaded)
        } catch {
            XCTFail("Unexpected error: \(error)")
        }
    }

    @MainActor
    func testModelManagerStartsNotDownloadedInEmptyBase() {
        let base = FileManager.default.temporaryDirectory
            .appending(path: "ModelManagerTests-\(UUID().uuidString)")
        let manager = ModelManager(downloadBase: base)
        XCTAssertEqual(manager.state, .notDownloaded)
    }

    @MainActor
    func testModelManagerDetectsCachedModel() throws {
        let base = FileManager.default.temporaryDirectory
            .appending(path: "ModelManagerTests-\(UUID().uuidString)")
        let variant = "large-v3-v20240930_turbo"
        let folder = base.appending(path: "models/argmaxinc/whisperkit-coreml/openai_whisper-\(variant)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try Data("stub".utf8).write(to: folder.appending(path: "MelSpectrogram.mlmodelc"))
        defer { try? FileManager.default.removeItem(at: base) }

        let manager = ModelManager(variant: variant, downloadBase: base)
        XCTAssertEqual(manager.state, .ready(folder))
    }
}
