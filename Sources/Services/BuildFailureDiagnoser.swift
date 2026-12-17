import Foundation

enum FailureRecoveryAction: Equatable, Sendable {
    case openBuildToolsSettings
    case openHealthCheck
    case cleanBuildFolders
    case jumpToError

    var buttonTitle: String {
        switch self {
        case .openBuildToolsSettings: "Open Build Tools…"
        case .openHealthCheck: "Open Health Check…"
        case .cleanBuildFolders: "Delete Build Folders…"
        case .jumpToError: "Jump to Error"
        }
    }

    var systemImage: String {
        switch self {
        case .openBuildToolsSettings: "wrench.and.screwdriver"
        case .openHealthCheck: "stethoscope"
        case .cleanBuildFolders: "folder.badge.minus"
        case .jumpToError: "exclamationmark.magnifyingglass"
        }
    }
}

struct FailureDiagnosis: Equatable, Sendable {
    let title: String
    let summary: String
    let detailLine: String?
    let action: FailureRecoveryAction
}

enum BuildFailureDiagnoser {
    private struct Rule {
        let patterns: [String]
        let title: String
        let summary: String
        let action: FailureRecoveryAction
    }

    private static let rules: [Rule] = [
        Rule(
            patterns: ["prod.keys", "unable to decrypt", "missing key", "invalid keyset"],
            title: "Switch 1 Keys (prod.keys) Issue",
            summary: "Decryption keys could not be found or read. Check your prod.keys path in Build Tools.",
            action: .openBuildToolsSettings
        ),
        Rule(
            patterns: ["no module named", "modulenotfounderror", "externally-managed", "pip install"],
            title: "Python Environment Incomplete",
            summary: "A required Python package or environment is missing. Run Environment Health Check to repair it.",
            action: .openHealthCheck
        ),
        Rule(
            patterns: ["xcode-select", "xcodebuild", "xcode license", "agreeing to the xcode"],
            title: "Xcode Tools or License Required",
            summary: "Xcode Command Line Tools or license acceptance is required. Check Environment Health Check.",
            action: .openHealthCheck
        ),
        Rule(
            patterns: ["no space left on device", "enospc"],
            title: "Disk Space Full",
            summary: "Ran out of free disk space during the build. Delete intermediate build folders to reclaim space.",
            action: .cleanBuildFolders
        ),
        Rule(
            patterns: ["errsecinternalcomponent", "no identity found", "codesign failed", "code object is not signed"],
            title: "Code Signing Failed",
            summary: "macOS code signing failed. Verify or clear your App Signing Identity in Build Tools.",
            action: .openBuildToolsSettings
        ),
        Rule(
            patterns: ["the split shader tables differ", "shader_pairs.tsv"],
            title: "Shader Profile Mismatch",
            summary: "The split shader tables do not match the game profile in NXNative. Check the game/update version or NXNative profile tables.",
            action: .jumpToError
        ),
        Rule(
            patterns: ["build_ipa_from_nsp.py", "nxnative repo", "settings.tsv"],
            title: "NXNative Repository Issue",
            summary: "Required NXNative build scripts were not found. Verify your NXNative folder in Build Tools.",
            action: .openBuildToolsSettings
        ),
    ]

    static func diagnose(log: String, exitCode: Int32) -> FailureDiagnosis {
        let plain = LogFormatter.stripANSI(log)
        let lines = plain
            .split(separator: "\n", omittingEmptySubsequences: true)
            .suffix(150)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.hasPrefix("Running:") && !$0.hasPrefix("=== ") }

        for line in lines.reversed() {
            let lower = line.lowercased()
            for rule in rules where rule.patterns.contains(where: { lower.contains($0) }) {
                return FailureDiagnosis(
                    title: rule.title,
                    summary: rule.summary,
                    detailLine: line,
                    action: rule.action
                )
            }
        }

        let fallbackLine = lines.reversed().first { line in
            guard !line.hasPrefix("=== Failed "), let regex = LogFormatter.errorRegex else { return false }
            let range = NSRange(line.startIndex ..< line.endIndex, in: line)
            return regex.firstMatch(in: line, range: range) != nil
        }

        return FailureDiagnosis(
            title: "Build Failed (exit \(exitCode))",
            summary: fallbackLine != nil
                ? "The build stopped with an error. Jump to the error line in the log for details."
                : "The build exited with code \(exitCode). Inspect the log output for details.",
            detailLine: fallbackLine,
            action: .jumpToError
        )
    }
}
