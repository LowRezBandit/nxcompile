import AppKit
import SwiftUI

enum DesignSpacing {
    static let xs: CGFloat = 4
    static let sm: CGFloat = 8
    static let md: CGFloat = 12
    static let lg: CGFloat = 16
}

enum DesignLayout {
    static let gameCardHeight: CGFloat = 252
}

enum DesignSurface {
    static let panelContent = Color(nsColor: .textBackgroundColor)
    static let panelChrome = Color(nsColor: .controlBackgroundColor)
}

struct PanelHeader<LeadingAccessory: View, Trailing: View>: View {
    let title: String
    let systemImage: String
    var badgeCount: Int?
    @ViewBuilder var leadingAccessory: () -> LeadingAccessory
    @ViewBuilder var trailing: () -> Trailing

    init(
        title: String,
        systemImage: String,
        badgeCount: Int? = nil,
        @ViewBuilder leadingAccessory: @escaping () -> LeadingAccessory,
        @ViewBuilder trailing: @escaping () -> Trailing = { EmptyView() }
    ) {
        self.title = title
        self.systemImage = systemImage
        self.badgeCount = badgeCount
        self.leadingAccessory = leadingAccessory
        self.trailing = trailing
    }

    var body: some View {
        HStack(spacing: DesignSpacing.sm) {
            HStack(spacing: 6) {
                Image(systemName: systemImage)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .accessibilityHidden(true)

                Text(title)
                    .font(.caption.weight(.semibold))

                if let badgeCount, badgeCount > 0 {
                    Text("\(badgeCount)")
                        .capsuleBadge(tint: .secondary, size: .compact, backgroundOpacity: 0.14)
                        .font(.caption2.weight(.semibold).monospacedDigit())
                }

                leadingAccessory()
            }
            .accessibilityElement(children: .combine)

            Spacer(minLength: DesignSpacing.sm)

            trailing()
        }
        .padding(.horizontal, DesignSpacing.md)
        .padding(.vertical, 6)
        .frame(minHeight: 36)
        .background(DesignSurface.panelChrome)
    }
}

extension PanelHeader where LeadingAccessory == EmptyView {
    init(
        title: String,
        systemImage: String,
        badgeCount: Int? = nil,
        @ViewBuilder trailing: @escaping () -> Trailing = { EmptyView() }
    ) {
        self.init(
            title: title,
            systemImage: systemImage,
            badgeCount: badgeCount,
            leadingAccessory: { EmptyView() },
            trailing: trailing
        )
    }
}

extension View {
    func panelToolbarStyle(hasBackground: Bool = false) -> some View {
        padding(.horizontal, DesignSpacing.md)
            .padding(.vertical, 5)
            .frame(minHeight: 34)
            .background(hasBackground ? DesignSurface.panelChrome : Color.clear)
    }
}

struct FlowLayout: Layout {
    var spacing: CGFloat = 6
    var rowSpacing: CGFloat = 6

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let rows = computeRows(maxWidth: proposal.width ?? .infinity, subviews: subviews)
        let height = rows.reduce(CGFloat(0)) { partial, row in
            partial + row.height + (partial > 0 ? rowSpacing : 0)
        }
        let width = proposal.width ?? rows.map(\.width).max() ?? 0
        return CGSize(width: width, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let rows = computeRows(maxWidth: bounds.width, subviews: subviews)
        var y = bounds.minY
        for row in rows {
            var x = bounds.minX
            for item in row.items {
                let itemY = y + (row.height - item.size.height) / 2
                item.subview.place(
                    at: CGPoint(x: x, y: itemY),
                    proposal: ProposedViewSize(width: item.size.width, height: item.size.height)
                )
                x += item.size.width + spacing
            }
            y += row.height + rowSpacing
        }
    }

    private struct RowItem {
        let subview: LayoutSubview
        let size: CGSize
    }

    private struct Row {
        var items: [RowItem] = []
        var width: CGFloat = 0
        var height: CGFloat = 0
    }

    private func computeRows(maxWidth: CGFloat, subviews: Subviews) -> [Row] {
        var rows: [Row] = []
        var current = Row()

        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            let neededWidth = current.items.isEmpty ? size.width : current.width + spacing + size.width
            if !current.items.isEmpty, neededWidth > maxWidth {
                rows.append(current)
                current = Row(items: [RowItem(subview: subview, size: size)], width: size.width, height: size.height)
            } else {
                current.items.append(RowItem(subview: subview, size: size))
                current.width = neededWidth
                current.height = max(current.height, size.height)
            }
        }
        if !current.items.isEmpty {
            rows.append(current)
        }
        return rows
    }
}

extension Notification.Name {
    static let resetLayout = Notification.Name("nxCompileResetLayout")
}

struct PersistentSplitView<First: View, Second: View>: NSViewControllerRepresentable {
    let isVertical: Bool
    let autosaveName: String
    let defaultPosition: (CGSize) -> CGFloat
    let minFirstThickness: CGFloat
    let minSecondThickness: CGFloat
    @ViewBuilder let first: () -> First
    @ViewBuilder let second: () -> Second

    func makeNSViewController(context: Context) -> SplitController {
        SplitController(
            isVertical: isVertical,
            autosaveName: autosaveName,
            defaultPosition: defaultPosition,
            minFirstThickness: minFirstThickness,
            minSecondThickness: minSecondThickness,
            firstView: first(),
            secondView: second()
        )
    }

    func updateNSViewController(_ controller: SplitController, context: Context) {
        controller.firstHosting.rootView = first()
        controller.secondHosting.rootView = second()
    }

    final class SplitController: NSSplitViewController {
        let isVertical: Bool
        let autosaveName: String
        let defaultPosition: (CGSize) -> CGFloat
        let minFirstThickness: CGFloat
        let minSecondThickness: CGFloat
        let firstHosting: NSHostingController<First>
        let secondHosting: NSHostingController<Second>
        private var hasAppliedInitialPosition = false

        init(
            isVertical: Bool,
            autosaveName: String,
            defaultPosition: @escaping (CGSize) -> CGFloat,
            minFirstThickness: CGFloat,
            minSecondThickness: CGFloat,
            firstView: First,
            secondView: Second
        ) {
            self.isVertical = isVertical
            self.autosaveName = autosaveName
            self.defaultPosition = defaultPosition
            self.minFirstThickness = minFirstThickness
            self.minSecondThickness = minSecondThickness
            firstHosting = NSHostingController(rootView: firstView)
            secondHosting = NSHostingController(rootView: secondView)
            firstHosting.sizingOptions = []
            secondHosting.sizingOptions = []
            super.init(nibName: nil, bundle: nil)

            let firstItem = NSSplitViewItem(viewController: firstHosting)
            firstItem.minimumThickness = minFirstThickness
            firstItem.canCollapse = false
            let secondItem = NSSplitViewItem(viewController: secondHosting)
            secondItem.minimumThickness = minSecondThickness
            secondItem.canCollapse = false

            addSplitViewItem(firstItem)
            addSplitViewItem(secondItem)
        }

        @available(*, unavailable)
        required init?(coder: NSCoder) {
            fatalError("init(coder:) has not been implemented")
        }

        override func viewDidLoad() {
            splitView.isVertical = isVertical
            splitView.dividerStyle = .thin
            super.viewDidLoad()
            splitView.autosaveName = autosaveName
            NotificationCenter.default.addObserver(
                self,
                selector: #selector(handleResetLayout),
                name: .resetLayout,
                object: nil
            )
        }

        private func clampedPosition(_ proposed: CGFloat) -> CGFloat {
            let total = isVertical ? splitView.bounds.width : splitView.bounds.height
            let maxAllowed = total - minSecondThickness - splitView.dividerThickness
            guard maxAllowed >= minFirstThickness else {
                return proposed
            }
            return min(max(proposed, minFirstThickness), maxAllowed)
        }

        @objc private func handleResetLayout() {
            let defaultsKey = "NSSplitView Subview Frames \(autosaveName)"
            UserDefaults.standard.removeObject(forKey: defaultsKey)
            splitView.layoutSubtreeIfNeeded()
            splitView.setPosition(clampedPosition(defaultPosition(splitView.bounds.size)), ofDividerAt: 0)
        }

        override func viewDidAppear() {
            super.viewDidAppear()
            guard !hasAppliedInitialPosition else { return }
            hasAppliedInitialPosition = true
            let defaultsKey = "NSSplitView Subview Frames \(autosaveName)"
            splitView.layoutSubtreeIfNeeded()
            if UserDefaults.standard.array(forKey: defaultsKey) == nil {
                splitView.setPosition(clampedPosition(defaultPosition(splitView.bounds.size)), ofDividerAt: 0)
            } else {
                let currentThickness = isVertical ? firstHosting.view.frame.width : firstHosting.view.frame.height
                let clamped = clampedPosition(currentThickness)
                if abs(clamped - currentThickness) > 1 {
                    splitView.setPosition(clamped, ofDividerAt: 0)
                }
            }
        }
    }
}

struct DiskUsageBarView: View {
    static let builtColor: Color = .blue
    static let sourceColor: Color = .purple
    static let workColor: Color = .orange

    let usage: GameDiskUsage
    let formatBytes: (Int64) -> String
    var showLegend: Bool = true
    var barHeight: CGFloat = 10

    private struct Segment: Identifiable {
        let id: String
        let label: String
        let bytes: Int64
        let color: Color
    }

    private var segments: [Segment] {
        [
            Segment(id: "built", label: "Built Games", bytes: usage.builtBytes, color: Self.builtColor),
            Segment(id: "sources", label: "Source Files", bytes: usage.sourceBytes, color: Self.sourceColor),
            Segment(id: "work", label: "Build Folders", bytes: usage.workBytes, color: Self.workColor),
        ]
    }

    private var nonZeroSegments: [Segment] {
        segments.filter { $0.bytes > 0 }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: DesignSpacing.sm) {
            if usage.totalBytes > 0 {
                GeometryReader { geo in
                    let spacing: CGFloat = 2
                    let active = nonZeroSegments
                    let totalSpacing = CGFloat(max(0, active.count - 1)) * spacing
                    let availableWidth = max(0, geo.size.width - totalSpacing)
                    let total = Double(usage.totalBytes)

                    HStack(spacing: spacing) {
                        ForEach(active) { segment in
                            let fraction = Double(segment.bytes) / total
                            let rawWidth = availableWidth * fraction
                            RoundedRectangle(cornerRadius: barHeight / 2)
                                .fill(segment.color)
                                .frame(width: max(4, rawWidth), height: barHeight)
                        }
                    }
                }
                .frame(height: barHeight)
                .clipShape(Capsule())
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(accessibilitySummary)
            } else {
                RoundedRectangle(cornerRadius: barHeight / 2)
                    .fill(Color.secondary.opacity(0.18))
                    .frame(height: barHeight)
                    .accessibilityLabel("No disk usage recorded")
            }

            if showLegend {
                VStack(alignment: .leading, spacing: DesignSpacing.xs) {
                    ForEach(segments) { segment in
                        HStack(spacing: DesignSpacing.sm) {
                            Circle()
                                .fill(segment.color)
                                .frame(width: 8, height: 8)
                                .accessibilityHidden(true)

                            Text(segment.label)
                                .font(.caption)
                                .foregroundStyle(.secondary)

                            Spacer()

                            if usage.totalBytes > 0, segment.bytes > 0 {
                                let pct = Int((Double(segment.bytes) / Double(usage.totalBytes) * 100).rounded())
                                Text("\(formatBytes(segment.bytes)) (\(pct)%)")
                                    .font(.caption.monospacedDigit())
                                    .foregroundStyle(.primary)
                            } else {
                                Text(formatBytes(segment.bytes))
                                    .font(.caption.monospacedDigit())
                                    .foregroundStyle(.secondary)
                            }
                        }
                        .accessibilityElement(children: .combine)
                    }
                }
            }
        }
    }

    private var accessibilitySummary: String {
        let parts = segments
            .filter { $0.bytes > 0 }
            .map { "\($0.label): \(formatBytes($0.bytes))" }
        return parts.isEmpty ? "No disk usage" : parts.joined(separator: ", ")
    }
}

#if DEBUG
    #Preview("Disk Usage Bar — Populated") {
        let sample = GameDiskUsage(
            builtBytes: 42_500_000_000,
            sourceBytes: 68_200_000_000,
            workBytes: 18_700_000_000
        )
        let formatter = ByteCountFormatter()
        formatter.countStyle = .file
        return DiskUsageBarView(usage: sample, formatBytes: { formatter.string(fromByteCount: $0) })
            .padding(DesignSpacing.md)
            .frame(width: 340)
    }

    #Preview("Disk Usage Bar — Empty") {
        DiskUsageBarView(usage: GameDiskUsage(), formatBytes: { "\($0) B" })
            .padding(DesignSpacing.md)
            .frame(width: 340)
    }
#endif

struct AsyncGameIconView<Placeholder: View>: View {
    let iconURL: URL?
    let fallbackImage: NSImage?
    let size: CGFloat
    let cornerRadius: CGFloat
    let pixelSize: Int
    @ViewBuilder let placeholder: () -> Placeholder

    @State private var loadedImage: NSImage?

    var body: some View {
        let syncCached = iconURL.flatMap { IconThumbnailCache.shared.cachedThumbnail(for: $0, maxPixelSize: pixelSize) }
        Group {
            if let img = loadedImage ?? syncCached ?? fallbackImage {
                Image(nsImage: img)
                    .resizable()
                    .scaledToFit()
                    .frame(width: size, height: size)
                    .clipShape(.rect(cornerRadius: cornerRadius))
            } else {
                placeholder()
            }
        }
        .task(id: iconURL) {
            guard let iconURL else {
                loadedImage = nil
                return
            }
            if let cached = IconThumbnailCache.shared.cachedThumbnail(for: iconURL, maxPixelSize: pixelSize) {
                loadedImage = cached
                return
            }
            let thumb = await IconThumbnailCache.shared.thumbnail(for: iconURL, maxPixelSize: pixelSize)
            if !Task.isCancelled {
                loadedImage = thumb
            }
        }
    }
}
