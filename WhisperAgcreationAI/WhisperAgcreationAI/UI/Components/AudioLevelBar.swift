import SwiftUI

struct AudioLevelBar: View {
    var level: Double

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "mic")
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(.secondary)
            GeometryReader { proxy in
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(.quaternary)
                    Capsule()
                        .fill(.tertiary)
                        .frame(width: proxy.size.width * clampedLevel)
                }
            }
            .frame(height: 8)
            .animation(.easeOut(duration: 0.15), value: level)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .glassEffect(.regular, in: .rect(cornerRadius: 16))
    }

    private var clampedLevel: Double {
        min(max(level, 0), 1)
    }
}

#Preview {
    AudioLevelBar(level: 0.35)
        .padding()
}
