import AVFAudio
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

    // End-to-end: real model (skipped if not downloaded) transcribing a synthesized PT-BR fixture.
    func testTranscribesFixtureWithCachedModel() async throws {
        let modelFolder = FileManager.default
            .urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appending(path: "WhisperAgcreationAI/Models/models/argmaxinc/whisperkit-coreml/openai_whisper-large-v3-v20240930_turbo")
        guard FileManager.default.fileExists(atPath: modelFolder.path) else {
            throw XCTSkip("Model not downloaded; run the app and download it first.")
        }
        let fixtureURL = try XCTUnwrap(
            Bundle(for: Self.self).url(forResource: "transcription-fixture-ptbr", withExtension: "wav")
        )
        let file = try AVAudioFile(forReading: fixtureURL)
        let buffer = try XCTUnwrap(
            AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: AVAudioFrameCount(file.length))
        )
        try file.read(into: buffer)
        let channel = try XCTUnwrap(buffer.floatChannelData)
        let samples = Array(UnsafeBufferPointer(start: channel[0], count: Int(buffer.frameLength)))
        XCTAssertEqual(file.processingFormat.sampleRate, 16000)

        let engine = TranscriptionEngine()
        try await engine.loadModel(at: modelFolder)
        let text = try await engine.transcribe(samples, languageCode: "pt")
        let segments = try await engine.transcribeWithSegments(samples, languageCode: "pt")
        await engine.unloadModel()

        // Fixture says: "Olá, isto é um teste de transcrição local no meu Mac."
        XCTAssertTrue(text.lowercased().contains("transcri"), "Unexpected transcription: \(text)")
        XCTAssertFalse(segments.isEmpty)
        XCTAssertGreaterThanOrEqual(segments[0].start, 0)
        XCTAssertFalse(segments[0].text.contains("<|"), "Special tokens leaked: \(segments[0].text)")
    }

    func testMediaFileLoaderDecodesFixture() async throws {
        let fixtureURL = try XCTUnwrap(
            Bundle(for: Self.self).url(forResource: "transcription-fixture-ptbr", withExtension: "wav")
        )
        let samples = try await MediaFileLoader.loadSamples(from: fixtureURL)
        // ~4.7 s at 16 kHz, with real signal energy.
        XCTAssertGreaterThan(samples.count, 70_000)
        XCTAssertLessThan(samples.count, 90_000)
        XCTAssertGreaterThan(samples.map(abs).max() ?? 0, 0.01)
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
