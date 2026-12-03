import SwiftUI

struct PreflightDiagnosticsView: View {
    @Bindable var manager: BuildManager

    var body: some View {
        VStack(alignment: .leading, spacing: DesignSpacing.sm) {
            HStack {
                Text("Environment Health Check")
                    .font(.callout.weight(.medium))

                Spacer()

                if manager.isRunningPreflight {
                    ProgressView()
                        .controlSize(.small)
                } else if let summary = summaryStatus {
                    HStack(spacing: DesignSpacing.xs) {
                        Image(systemName: summary.iconName)
                            .accessibilityHidden(true)
                        Text(summary.label)
                            .lineLimit(1)
                    }
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(summary.color)
                    .padding(.horizontal, DesignSpacing.sm)
                    .padding(.vertical, 3)
                    .background(summary.color.opacity(0.14), in: Capsule())
                    .id(manager.lastPreflightCheckDate)
                    .transition(.opacity)
                    .animation(.easeInOut(duration: 0.2), value: manager.lastPreflightCheckDate)
                    .help(lastCheckedTooltip)
                    .accessibilityElement(children: .combine)
                }

                Button("Re-check") {
                    manager.runPreflightChecks()
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .disabled(manager.isRunningPreflight)
                .help("Re-run environment diagnostics")
                .accessibilityLabel("Re-run environment health checks")
            }

            if manager.preflightChecks.isEmpty {
                if manager.isRunningPreflight {
                    HStack(spacing: DesignSpacing.sm) {
                        ProgressView()
                            .controlSize(.small)
                        Text("Checking environment…")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    .padding(.vertical, DesignSpacing.xs)
                } else {
                    Text("Click Re-check to validate paths and build tools.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            } else {
                VStack(alignment: .leading, spacing: DesignSpacing.xs) {
                    ForEach(manager.preflightChecks) { item in
                        HStack(alignment: .top, spacing: DesignSpacing.sm) {
                            Image(systemName: item.status.iconName)
                                .foregroundStyle(item.status.color)
                                .font(.callout)
                                .accessibilityHidden(true)

                            VStack(alignment: .leading, spacing: 2) {
                                HStack(spacing: DesignSpacing.xs) {
                                    Text(item.title)
                                        .font(.callout.weight(.medium))
                                    if !item.isRequired, item.status != .passed {
                                        Text("Optional")
                                            .font(.caption2.weight(.medium))
                                            .foregroundStyle(.secondary)
                                            .padding(.horizontal, 6)
                                            .padding(.vertical, 1)
                                            .background(Color.secondary.opacity(0.12), in: Capsule())
                                    }
                                }
                                Text(item.detail)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(2)
                                    .truncationMode(.middle)
                            }
                        }
                        .accessibilityElement(children: .combine)
                    }
                }
            }
        }
    }

    private var summaryStatus: (label: String, iconName: String, color: Color)? {
        let checks = manager.preflightChecks
        guard !checks.isEmpty else { return nil }
        let failedCount = checks.filter { $0.status == .failed }.count
        if failedCount > 0 {
            return ("\(failedCount) failed", "xmark.circle.fill", .red)
        }
        let warningCount = checks.filter { $0.status == .warning }.count
        if warningCount > 0 {
            let word = warningCount == 1 ? "warning" : "warnings"
            return ("\(warningCount) \(word)", "exclamationmark.triangle.fill", .orange)
        }
        return ("All checks passed", "checkmark.circle.fill", .green)
    }

    private var lastCheckedTooltip: String {
        guard let date = manager.lastPreflightCheckDate else {
            return "Environment check summary"
        }
        return "Last checked at \(date.formatted(date: .omitted, time: .shortened))"
    }
}

#if DEBUG
    #Preview("Preflight — Mixed Results") {
        let manager = BuildManager(previewGames: [])
        manager.preflightChecks = [
            PreflightCheckItem(id: "repo", title: "NXNative Repository", status: .passed, detail: "Found scripts/build_ipa_from_nsp.py", isRequired: true),
            PreflightCheckItem(id: "keys", title: "Switch 1 Keys (prod.keys)", status: .warning, detail: "Not found (Switch 2 builds work without it)", isRequired: false),
            PreflightCheckItem(id: "python", title: "Python 3", status: .failed, detail: "Neither .venv/bin/python3 nor python3 on PATH was found", isRequired: true),
        ]
        return PreflightDiagnosticsView(manager: manager)
            .padding()
            .frame(width: 520)
    }

    #Preview("Preflight — Dark") {
        let manager = BuildManager(previewGames: [])
        manager.preflightChecks = [
            PreflightCheckItem(id: "repo", title: "NXNative Repository", status: .passed, detail: "Found scripts/build_ipa_from_nsp.py", isRequired: true),
        ]
        return PreflightDiagnosticsView(manager: manager)
            .padding()
            .frame(width: 520)
            .preferredColorScheme(.dark)
    }
#endif
