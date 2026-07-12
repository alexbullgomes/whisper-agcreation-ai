import SwiftUI

struct GlassButton: View {
    enum Shape {
        case circle
        case pill
    }

    let shape: Shape
    let systemImage: String
    var title: String?
    var tint: Color?
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            label
        }
        .buttonStyle(.plain)
        .contentShape(.rect)
    }

    @ViewBuilder
    private var label: some View {
        switch shape {
        case .circle:
            Image(systemName: systemImage)
                .font(.system(size: 18, weight: .medium))
                .foregroundStyle(tint.map(AnyShapeStyle.init) ?? AnyShapeStyle(.primary))
                .frame(width: 48, height: 48)
                .glassEffect(.regular.interactive(), in: .circle)
        case .pill:
            HStack(spacing: 6) {
                Image(systemName: systemImage)
                if let title {
                    Text(title)
                }
            }
            .font(.callout.weight(.medium))
            .foregroundStyle(tint.map(AnyShapeStyle.init) ?? AnyShapeStyle(.primary))
            .padding(.horizontal, 14)
            .padding(.vertical, 7)
            .glassEffect(.regular.interactive(), in: .capsule)
        }
    }
}

#Preview {
    HStack(spacing: 16) {
        GlassButton(shape: .circle, systemImage: "mic.fill") {}
        GlassButton(shape: .pill, systemImage: "gearshape.fill", title: "Configurações") {}
    }
    .padding()
}
