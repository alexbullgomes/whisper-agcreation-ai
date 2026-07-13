import Foundation

/// Combines microphone and system audio (both 16 kHz mono) into a single track.
nonisolated enum AudioMixer {
    /// Sums two sample arrays to the shorter length, clamped to [-1, 1].
    static func mix(_ a: [Float], _ b: [Float]) -> [Float] {
        let count = min(a.count, b.count)
        guard count > 0 else { return [] }
        var out = [Float](repeating: 0, count: count)
        for i in 0..<count {
            out[i] = min(1, max(-1, a[i] + b[i]))
        }
        return out
    }
}
