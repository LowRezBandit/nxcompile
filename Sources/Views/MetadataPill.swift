import SwiftUI

enum CapsuleBadgeSize {
    case compact
    case small
    case regular

    var horizontalPadding: CGFloat {
        switch self {
        case .compact, .small: 6
        case .regular: DesignSpacing.sm
        }
    }

    var verticalPadding: CGFloat {
        switch self {
        case .compact: 1.5
        case .small: 2
        case .regular: 3
        }
    }

    var font: Font {
        switch self {
        case .compact: .caption2.weight(.medium)
        case .small: .caption2.weight(.semibold)
        case .regular: .caption.weight(.medium)
        }
    }
}

extension View {
    func capsuleBadge(
        tint: Color = .secondary,
        size: CapsuleBadgeSize = .small,
        tintedForeground: Bool = true,
        backgroundOpacity: Double? = nil,
        isSelected: Bool = false,
        isInteractive: Bool = false
    ) -> some View {
        let resolvedOpacity = backgroundOpacity ?? (tint == .secondary ? 0.12 : 0.14)
        return font(size.font)
            .foregroundStyle(isSelected ? Color.white : (tintedForeground ? tint : .primary))
            .padding(.horizontal, size.horizontalPadding)
            .padding(.vertical, size.verticalPadding)
            .background(
                isSelected ? Color.white.opacity(0.22) : tint.opacity(resolvedOpacity),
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
                .lineLimit(1)
        }
        .capsuleBadge(
            tint: tintedBackground || isInteractive ? tint : .secondary,
            size: .regular,
            tintedForeground: tintedForeground,
            backgroundOpacity: tintedBackground ? 0.14 : 0.12,
            isInteractive: isInteractive
        )
    }
}
