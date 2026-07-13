import AVFoundation
import Foundation

/// Decodes the audio track of any AVFoundation-readable media file
/// (mp3, m4a, wav, aiff, mp4, mov…) into 16 kHz mono Float32 samples —
/// the same contract produced by `MicCaptureService`.
nonisolated enum MediaFileLoader {
    enum LoaderError: LocalizedError {
        case noAudioTrack
        case readFailed(String)

        var errorDescription: String? {
            switch self {
            case .noAudioTrack:
                String(localized: "O arquivo não tem trilha de áudio.")
            case let .readFailed(detail):
                String(localized: "Falha ao ler o arquivo: \(detail)")
            }
        }
    }

    static func loadSamples(from url: URL) async throws -> [Float] {
        let asset = AVURLAsset(url: url)
        guard let track = try await asset.loadTracks(withMediaType: .audio).first else {
            throw LoaderError.noAudioTrack
        }
        let reader = try AVAssetReader(asset: asset)
        let output = AVAssetReaderTrackOutput(track: track, outputSettings: [
            AVFormatIDKey: kAudioFormatLinearPCM,
            AVSampleRateKey: 16000,
            AVNumberOfChannelsKey: 1,
            AVLinearPCMBitDepthKey: 32,
            AVLinearPCMIsFloatKey: true,
            AVLinearPCMIsNonInterleaved: false,
        ])
        output.alwaysCopiesSampleData = false
        reader.add(output)
        guard reader.startReading() else {
            throw LoaderError.readFailed(reader.error?.localizedDescription ?? "startReading")
        }

        var samples: [Float] = []
        while let sampleBuffer = output.copyNextSampleBuffer() {
            guard let blockBuffer = CMSampleBufferGetDataBuffer(sampleBuffer) else { continue }
            let byteCount = CMBlockBufferGetDataLength(blockBuffer)
            guard byteCount > 0 else { continue }
            var chunk = [Float](repeating: 0, count: byteCount / MemoryLayout<Float>.size)
            let status = chunk.withUnsafeMutableBytes { buffer in
                CMBlockBufferCopyDataBytes(blockBuffer, atOffset: 0, dataLength: byteCount, destination: buffer.baseAddress!)
            }
            guard status == kCMBlockBufferNoErr else {
                throw LoaderError.readFailed("CMBlockBufferCopyDataBytes \(status)")
            }
            samples.append(contentsOf: chunk)
        }
        if reader.status == .failed {
            throw LoaderError.readFailed(reader.error?.localizedDescription ?? "unknown")
        }
        return samples
    }
}
