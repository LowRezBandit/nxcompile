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
    let steps: [String]

    init(
        title: String,
        summary: String,
        detailLine: String?,
        action: FailureRecoveryAction,
        steps: [String] = []
    ) {
        self.title = title
        self.summary = summary
        self.detailLine = detailLine
        self.action = action
        self.steps = steps
    }
}

enum BuildFailureDiagnoser {
    private struct Rule {
        let patterns: [String]
        let title: String
        let summary: String
        let action: FailureRecoveryAction
        let steps: [String]
    }

    private static let rules: [Rule] = [
        Rule(
            patterns: ["prod.keys", "unable to decrypt", "missing key", "invalid keyset"],
            title: "Switch 1 Keys (prod.keys) Issue",
            summary: "Decryption keys could not be found or read. Check your prod.keys path in Build Tools.",
            action: .openBuildToolsSettings,
            steps: [
                "Open Build Tools and verify the prod.keys file path exists and is non-empty.",
                "If prod.keys is on a network share, confirm the volume is mounted and readable.",
                "Ensure your prod.keys includes keys for the game's firmware revision.",
            ]
        ),
        Rule(
            patterns: ["no module named", "modulenotfounderror", "externally-managed", "pip install"],
            title: "Python Environment Incomplete",
            summary: "A required Python package or environment is missing. Run Environment Health Check to repair it.",
            action: .openHealthCheck,
            steps: [
                "Open Environment Health Check from Settings.",
                "Run the automated Python / virtual environment repair action.",
                "Retry the build once all Python dependencies report green.",
            ]
        ),
        Rule(
            patterns: ["xcode-select", "xcodebuild", "xcode license", "agreeing to the xcode"],
            title: "Xcode Tools or License Required",
            summary: "Xcode Command Line Tools or license acceptance is required. Check Environment Health Check.",
            action: .openHealthCheck,
            steps: [
                "Open Environment Health Check to verify Xcode and Metal toolchain status.",
                "If prompted, accept the Xcode license in Terminal (`sudo xcodebuild -license accept`).",
                "Retry the build once Xcode tools pass.",
            ]
        ),
        Rule(
            patterns: ["no space left on device", "enospc"],
            title: "Disk Space Full",
            summary: "Ran out of free disk space during the build. Delete intermediate build folders to reclaim space.",
            action: .cleanBuildFolders,
            steps: [
                "Click Delete Build Folders… to clear intermediate *_build / *_survey folders.",
                "Check free space on both your Intermediate Build Folder volume and Output volume.",
                "Consider enabling 'Keep Shader Cache Only' in Settings to reduce disk usage.",
            ]
        ),
        Rule(
            patterns: ["errsecinternalcomponent", "no identity found", "codesign failed", "code object is not signed"],
            title: "Code Signing Failed",
            summary: "macOS code signing failed. Verify or clear your App Signing Identity in Build Tools.",
            action: .openBuildToolsSettings,
            steps: [
                "Open Build Tools and check the App Signing Identity field.",
                "Clear the signing identity to use ad-hoc signing, or select a valid certificate in Keychain Access.",
                "Retry the build.",
            ]
        ),
        Rule(
            patterns: ["the split shader tables differ", "shader_pairs.tsv"],
            title: "Shader Profile Mismatch",
            summary: "The split shader tables do not match the game profile in NXNative. Check the game/update version or NXNative profile tables.",
            action: .jumpToError,
            steps: [
                "Update your NXNative repository to get the latest shader profile tables.",
                "Verify the game's base and update packages belong to the same Title ID and region.",
                "Check the log error line for the exact shader table mismatch.",
            ]
        ),
        Rule(
            patterns: ["bad file descriptor", "errno 9", "being used by another process", "operation not permitted", "permission denied"],
            title: "Source File Access Failed",
            summary: "Could not read a game package file (stale SMB connection, file lock, or macOS Network Volumes permissions).",
            action: .jumpToError,
            steps: [
                "If your game folder is on an SMB network drive, eject and reconnect the share in Finder.",
                "Check System Settings → Privacy & Security → Files & Folders → nxCompile and ensure Network Volumes is enabled.",
                "Close any other app or background process that may be reading the .nsp/.xci files.",
                "Click Retry once the folder is accessible.",
            ]
        ),
        Rule(
            patterns: [
                "no such file or directory: 'scripts/build_ipa_from_nsp.py'",
                "can't open file 'scripts/build_ipa_from_nsp.py'",
                "nxnative repo",
                "settings.tsv",
            ],
            title: "NXNative Repository Issue",
            summary: "Required NXNative build scripts were not found. Verify your NXNative folder in Build Tools.",
            action: .openBuildToolsSettings,
            steps: [
                "Open Build Tools and verify the NXNative Repository path.",
                "Confirm the folder contains scripts/build_ipa_from_nsp.py and dm/games/settings.tsv.",
            ]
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
                    action: rule.action,
                    steps: rule.steps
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
            action: .jumpToError,
            steps: [
                "Click Jump to Error to inspect the failing line and surrounding context.",
                "Run Environment Health Check in Settings if tools or paths recently changed.",
                "Click Retry after resolving the underlying issue.",
            ]
        )
    }
}
