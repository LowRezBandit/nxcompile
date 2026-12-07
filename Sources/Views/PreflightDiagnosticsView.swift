import AppKit
import SwiftUI

struct PreflightDiagnosticsView: View {
    @Bindable var manager: BuildManager
    @State private var pendingRepairActions: [PreflightRepairAction] = []
    @State private var showRepairConfirmation = false

    var body: some View {
        VStack(alignment: .leading, spacing: DesignSpacing.sm) {
            HStack(spacing: DesignSpacing.sm) {
                Text("Environment Health Check")
                    .font(.callout.weight(.medium))

                Spacer()

                if manager.isRunningPreflight || manager.isRepairingEnvironment {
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

                if manager.isRepairingEnvironment {
                    Button("Cancel", role: .destructive) {
                        manager.cancelPreflightRepair()
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                    .help("Cancel running environment repair")
                    .accessibilityLabel("Cancel environment repair")
                } else {
                    if !manager.automatedRepairActions.isEmpty {
                        Button("Repair All") {
                            requestRepair(manager.automatedRepairActions)
                        }
                        .buttonStyle(.borderedProminent)
                        .controlSize(.small)
                        .disabled(manager.isRunningPreflight)
                        .help("Run all automated environment repairs")
                        .accessibilityLabel("Repair all environment issues")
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
                                    .textSelection(.enabled)
                            }

                            Spacer(minLength: DesignSpacing.sm)

                            if item.status != .passed, let action = item.repairAction {
                                Button(action.buttonTitle) {
                                    requestRepair([action])
                                }
                                .buttonStyle(.bordered)
                                .controlSize(.small)
                                .disabled(manager.isRepairingEnvironment)
                                .help(action.commandSummary)
                                .accessibilityLabel("\(action.buttonTitle) for \(item.title)")
                            }
                        }
                        .accessibilityElement(children: .contain)
                    }
                }
            }

            if manager.isRepairingEnvironment || !manager.repairLogs.isEmpty {
                repairLogSection
            }
        }
        .confirmationDialog(
            "Run Environment Repair?",
            isPresented: $showRepairConfirmation,
            titleVisibility: .visible
        ) {
            Button("Run Repair") {
                let actions = pendingRepairActions
                pendingRepairActions = []
                manager.performPreflightRepair(actions)
            }
            Button("Cancel", role: .cancel) {
                pendingRepairActions = []
            }
        } message: {
            Text(pendingRepairMessage)
        }
    }

    private var repairLogSection: some View {
        VStack(alignment: .leading, spacing: DesignSpacing.xs) {
            Divider()

            HStack(spacing: DesignSpacing.sm) {
                if manager.isRepairingEnvironment {
                    ProgressView()
                        .controlSize(.small)
                    Text("Running repair…")
                        .font(.caption.weight(.medium))
                } else if let summary = manager.repairSummary {
                    Image(systemName: manager.repairSucceeded == true ? "checkmark.circle.fill" : "xmark.octagon.fill")
                        .foregroundStyle(manager.repairSucceeded == true ? .green : .red)
                        .font(.caption)
                        .accessibilityHidden(true)
                    Text(summary)
                        .font(.caption.weight(.medium))
                        .lineLimit(2)
                }

                Spacer()

                if !manager.isRepairingEnvironment, !manager.repairLogs.isEmpty {
                    Button("Clear") {
                        manager.clearPreflightRepairLog()
                    }
                    .buttonStyle(.borderless)
                    .font(.caption)
                    .help("Clear repair output")
                    .accessibilityLabel("Clear repair output")
                }
            }

            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 2) {
                        ForEach(Array(manager.repairLogs.enumerated()), id: \.offset) { idx, line in
                            Text(line)
                                .font(.caption2.monospaced())
                                .foregroundStyle(line.hasPrefix("$ ") ? Color.accentColor : .primary)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .textSelection(.enabled)
                                .id(idx)
                        }
                    }
                    .padding(DesignSpacing.sm)
                }
                .frame(minHeight: 72, maxHeight: 140)
                .background(Color(nsColor: .textBackgroundColor), in: RoundedRectangle(cornerRadius: 6))
                .onChange(of: manager.repairLogs.count) { _, count in
                    if count > 0 {
                        proxy.scrollTo(count - 1, anchor: .bottom)
                    }
                }
            }
        }
    }

    private var pendingRepairMessage: String {
        let commands = pendingRepairActions
            .filter(\.isAutomated)
            .map(\.commandSummary)
            .joined(separator: "\n")
        return "The following command(s) will be executed:\n\n\(commands)"
    }

    private func requestRepair(_ actions: [PreflightRepairAction]) {
        let automated = actions.filter(\.isAutomated)
        if automated.isEmpty {
            if case let .openURL(url, _)? = actions.first {
                NSWorkspace.shared.open(url)
            }
            return
        }
        pendingRepairActions = automated
        showRepairConfirmation = true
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
    #Preview("Preflight — Mixed Results & Repair") {
        let manager = BuildManager(previewGames: [])
        manager.preflightChecks = [
            PreflightCheckItem(id: "nxnative-repo", title: "NXNative Repository", status: .passed, detail: "Found scripts/build_ipa_from_nsp.py & dm/games/settings.tsv", isRequired: true),
            PreflightCheckItem(id: "metal", title: "Metal Toolchain", status: .failed, detail: "Metal compiler component not installed", isRequired: true, repairAction: .downloadMetalToolchain),
            PreflightCheckItem(id: "prod-keys", title: "Switch 1 Keys (prod.keys)", status: .warning, detail: "Not found (Switch 2 builds work without it)", isRequired: false),
            PreflightCheckItem(id: "pypkgs", title: "Python Packages", status: .failed, detail: "Missing: capstone>=5,<6, nsz", isRequired: true, repairAction: .pipInstall(pythonPath: "/opt/homebrew/bin/python3", packages: ["capstone>=5,<6", "nsz"], breakSystemPackages: true)),
        ]
        manager.repairLogs = [
            "$ /opt/homebrew/bin/python3 -m pip install --break-system-packages capstone>=5,<6 nsz",
            "Collecting capstone<6,>=5",
            "Successfully installed capstone-5.0.3 nsz-4.6.1",
        ]
        manager.repairSucceeded = true
        manager.repairSummary = "Environment repair finished."
        return PreflightDiagnosticsView(manager: manager)
            .padding()
            .frame(width: 560)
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
