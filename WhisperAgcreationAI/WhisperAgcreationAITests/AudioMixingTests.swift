import AVFAudio
import XCTest
@testable import WhisperAgcreationAI

final class AudioMixingTests: XCTestCase {
    func testMixSumsAndClamps() {
        XCTAssertEqual(AudioMixer.mix([0.5, -0.5, 0.9], [0.4, -0.4, 0.9]), [0.9, -0.9, 1.0])
    }

    func testMixTruncatesToShorter() {
        XCTAssertEqual(AudioMixer.mix([0.1, 0.2, 0.3], [0.1, 0.1]), [0.2, 0.3])
    }

    func testMixEmpty() {
        XCTAssertEqual(AudioMixer.mix([], [0.1]), [])
    }

    func testDownsampler48kToMono16k() throws {
        // 0.5 s of 440 Hz sine at 48 kHz stereo → expect ~1/3 the frames at 16 kHz.
        let sourceFormat = AVAudioFormat(standardFormatWithSampleRate: 48000, channels: 2)!
        let frames = AVAudioFrameCount(24000)
        let buffer = try XCTUnwrap(AVAudioPCMBuffer(pcmFormat: sourceFormat, frameCapacity: frames))
        buffer.frameLength = frames
        for channel in 0..<2 {
            let data = buffer.floatChannelData![channel]
            for i in 0..<Int(frames) {
                data[i] = 0.5 * sin(2 * .pi * 440 * Float(i) / 48000)
            }
        }

        let chunk = try XCTUnwrap(AudioDownsampler().downsample(buffer))
        // 48 kHz → 16 kHz is a 3:1 decimation, so well under the source frame count.
        XCTAssertGreaterThan(chunk.samples.count, 4000)
        XCTAssertLessThan(chunk.samples.count, 12000)
        XCTAssertGreaterThan(chunk.level, 0)
        XCTAssertLessThanOrEqual(chunk.level, 1)
    }

    func testLevelIsZeroForSilence() {
        XCTAssertEqual(AudioDownsampler.level(of: [Float](repeating: 0, count: 1000)), 0)
    }
}
