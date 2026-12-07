import SwiftUI

struct MetadataPill: View {
    var icon: String?
    let text: String
    var tint: Color = .secondary
    var tintedForeground = false
    var tintedBackground = false
    var isInteractive = false

    var body: some View {
        HStack(spacing: 4) {
            if let icon {
                Image(systemName: icon)
                    .font(.caption2)
                    .foregroundStyle(tint)
            }
            Text(text)
                .font(.caption.weight(.medium))
                .foregroundStyle(tintedForeground ? tint : .primary)
                .lineLimit(1)
        }
        .padding(.horizontal, 7)
        .padding(.vertical, 3)
        .background(
            tintedBackground ? tint.opacity(0.14) : Color.secondary.opacity(0.12),
            in: Capsule()
        )
        .overlay {
            if isInteractive {
                Capsule()
                    .strokeBorder(tint.opacity(0.28), lineWidth: 0.75)
            }
        }
    }
}
