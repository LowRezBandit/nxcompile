import AppKit
import SwiftUI

enum BuildStatus: Equatable {
    case idle
    case queued
    case building
    case succeeded
    case failed(Int32)
    case stopped
    case cancelled

    var label: String {
        switch self {
        case .idle: "Idle"
        case .queued: "Queued"
        case .building: "Building..."
        case .succeeded: "Complete"
        case .failed: "Failed"
        case .stopped: "Stopped"
        case .cancelled: "Cancelled"
        }
    }

    var helpText: String? {
        switch self {
        case let .failed(code): "Build failed with exit code \(code)"
        default: nil
        }
    }

    var color: Color {
        switch self {
        case .idle: .secondary
        case .queued: .orange
        case .building: .blue
        case .succeeded: .green
        case .failed: .red
        case .stopped: .yellow
        case .cancelled: .secondary
        }
    }

    var isFinished: Bool {
        switch self {
        case .succeeded, .failed, .stopped, .cancelled:
            true
        case .idle, .queued, .building:
            false
        }
    }
}

struct BuildQueueItem: Identifiable, Equatable {
    let id: String
    let gameName: String
    var status: BuildStatus = .queued
    var progress: Double = 0
    var stepLabel: String = ""
    var duration: TimeInterval?
    var startDate: Date?
    var etaSeconds: Double?
}

/// Structured NDJSON events emitted by `scripts/build_ipa_from_nsp.py --progress json`.
enum BuildProgressEvent: Equatable, Sendable {
    case stage(k: Int, n: Int, name: String, step: String)
    case step(k: Int, name: String, step: String)
    case progress(
        k: Int,
        name: String,
        step: String,
        done: Double,
        total: Double,
        unit: String,
        estimated: Bool,
        note: String,
        fraction: Double?,
        etaSeconds: Double?
    )
    case stageEnd(k: Int, name: String, ok: Bool, warn: Bool, summary: String, elapsedSeconds: Double)
    case shadersStale(reason: String, oldValue: String, newValue: String, count: Int)
    case game(titleID: String, name: String, version: String, bundleID: String, outPath: String?)
    case say(message: String, isError: Bool)
    case unknown(event: String, raw: String)

    static func parse(line: String) -> BuildProgressEvent? {
        let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.hasPrefix("{"),
              let data = trimmed.data(using: .utf8),
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let ev = obj["ev"] as? String
        else {
            return nil
        }

        switch ev {
        case "stage":
            return .stage(
                k: intValue(obj["k"]) ?? 0,
                n: intValue(obj["n"]) ?? 0,
                name: obj["name"] as? String ?? "",
                step: obj["step"] as? String ?? ""
            )
        case "step":
            return .step(
                k: intValue(obj["k"]) ?? 0,
                name: obj["name"] as? String ?? "",
                step: obj["step"] as? String ?? ""
            )
        case "progress":
            let k = intValue(obj["k"]) ?? 0
            let name = obj["name"] as? String ?? ""
            let step = obj["step"] as? String ?? ""
            let done = doubleValue(obj["done"]) ?? 0
            let total = doubleValue(obj["total"]) ?? 0
            let unit = obj["unit"] as? String ?? ""
            let estimated = boolValue(obj["est"]) ?? false
            let note = obj["note"] as? String ?? ""
            let fraction = doubleValue(obj["frac"])
            let etaSeconds = doubleValue(obj["eta"])
            return .progress(
                k: k,
                name: name,
                step: step,
                done: done,
                total: total,
                unit: unit,
                estimated: estimated,
                note: note,
                fraction: fraction,
                etaSeconds: etaSeconds
            )
        case "stage_end":
            return .stageEnd(
                k: intValue(obj["k"]) ?? 0,
                name: obj["name"] as? String ?? "",
                ok: boolValue(obj["ok"]) ?? false,
                warn: boolValue(obj["warn"]) ?? false,
                summary: obj["summary"] as? String ?? "",
                elapsedSeconds: doubleValue(obj["elapsed"]) ?? 0
            )
        case "shaders_stale":
            return .shadersStale(
                reason: obj["reason"] as? String ?? "",
                oldValue: stringified(obj["old"]),
                newValue: stringified(obj["new"]),
                count: intValue(obj["count"]) ?? 0
            )
        case "game":
            return .game(
                titleID: (obj["title_id"] as? String ?? "").uppercased(),
                name: obj["name"] as? String ?? "",
                version: obj["version"] as? String ?? "",
                bundleID: obj["bundle_id"] as? String ?? "",
                outPath: obj["out"] as? String
            )
        case "say":
            let message = obj["msg"] as? String ?? ""
            return .say(message: message, isError: message.hasPrefix("[RED] "))
        default:
            return .unknown(event: ev, raw: trimmed)
        }
    }

    private static func intValue(_ any: Any?) -> Int? {
        if let i = any as? Int {
            return i
        }
        if let n = any as? NSNumber {
            return n.intValue
        }
        return nil
    }

    private static func doubleValue(_ any: Any?) -> Double? {
        if any == nil || any is NSNull {
            return nil
        }
        if let d = any as? Double {
            return d
        }
        if let n = any as? NSNumber {
            return n.doubleValue
        }
        return nil
    }

    private static func boolValue(_ any: Any?) -> Bool? {
        if let b = any as? Bool {
            return b
        }
        if let n = any as? NSNumber {
            return n.boolValue
        }
        return nil
    }

    private static func stringified(_ any: Any?) -> String {
        if let s = any as? String {
            return s
        }
        if let arr = any as? [String] {
            return arr.joined(separator: ", ")
        }
        if let arr = any as? [Any] {
            return arr.map { "\($0)" }.joined(separator: ", ")
        }
        if let any, !(any is NSNull) {
            return "\(any)"
        }
        return ""
    }
}

struct BuildArtifactInfo: Equatable, Codable {
    let appName: String
    let version: String
    let buildDate: Date
    let commit: String
    let chain: String?
    let sizeBytes: Int64?
    var bundleIdentifier: String?
    var minimumSystemVersion: String?
}

enum SourcePackageKind: Int, Comparable, Hashable, Codable {
    case base = 0
    case update = 1
    case dlc = 2
    case other = 3

    static func < (lhs: SourcePackageKind, rhs: SourcePackageKind) -> Bool {
        lhs.rawValue < rhs.rawValue
    }

    var label: String {
        switch self {
        case .base: "Base"
        case .update: "Update"
        case .dlc: "DLC"
        case .other: "Source"
        }
    }

    var color: Color {
        switch self {
        case .base: .blue
        case .update: .green
        case .dlc: .purple
        case .other: .secondary
        }
    }
}

struct PackageContentRecord: Codable, Equatable {
    let kind: String
    let titleID: String
    let version: UInt32
}

struct CachedPackageMetadata: Codable, Equatable {
    let fileSize: Int64
    let modTime: TimeInterval
    let contents: [PackageContentRecord]
}

struct SourcePackageInfo: Identifiable, Equatable, Codable {
    let id: String
    let kinds: [SourcePackageKind]
    let displayName: String
    let version: String?
    let rawFilename: String
    let titleID: String?
}

func baseTitleIDPrefix(_ titleID: String) -> String {
    let trimmed = titleID.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
    return String(trimmed.prefix(13))
}

struct GameEntry: Identifiable {
    let id: String
    let name: String
    let folderURL: URL
    var iconImage: NSImage?
    var iconURL: URL?
    var sourcePackages: [SourcePackageInfo]
    var detectedTitleID: String?
    var hasSwitch2Source: Bool
    var isSelected: Bool = false
    var status: BuildStatus = .idle
    var buildInfo: [BuildArtifactInfo] = []
    var builtAppURLs: [URL] = []
    var workFolders: [URL] = []
    var availableUpdateVersion: String?
    var lastBuildDuration: TimeInterval?
    var customBuildScriptURL: URL?
    var log: String = ""
}

struct LibrarySnapshotKey: Codable, Equatable {
    let sourcesPath: String
    let gamesRootPath: String
    let flatOutputLayout: Bool
    let buildRootPath: String
}

struct CachedGameEntry: Codable, Equatable {
    let id: String
    let name: String
    let folderURL: URL
    let iconURL: URL?
    let sourcePackages: [SourcePackageInfo]
    let detectedTitleID: String?
    let hasSwitch2Source: Bool
    let buildInfo: [BuildArtifactInfo]
    let builtAppURLs: [URL]
    let workFolders: [URL]
    let availableUpdateVersion: String?
    let lastBuildDuration: TimeInterval?
    let customBuildScriptURL: URL?

    init(from entry: GameEntry) {
        id = entry.id
        name = entry.name
        folderURL = entry.folderURL
        iconURL = entry.iconURL
        sourcePackages = entry.sourcePackages
        detectedTitleID = entry.detectedTitleID
        hasSwitch2Source = entry.hasSwitch2Source
        buildInfo = entry.buildInfo
        builtAppURLs = entry.builtAppURLs
        workFolders = entry.workFolders
        availableUpdateVersion = entry.availableUpdateVersion
        lastBuildDuration = entry.lastBuildDuration
        customBuildScriptURL = entry.customBuildScriptURL
    }

    func toGameEntry(isSelected: Bool) -> GameEntry {
        GameEntry(
            id: id,
            name: name,
            folderURL: folderURL,
            iconImage: nil,
            iconURL: iconURL,
            sourcePackages: sourcePackages,
            detectedTitleID: detectedTitleID,
            hasSwitch2Source: hasSwitch2Source,
            isSelected: isSelected,
            status: .idle,
            buildInfo: buildInfo,
            builtAppURLs: builtAppURLs,
            workFolders: workFolders,
            availableUpdateVersion: availableUpdateVersion,
            lastBuildDuration: lastBuildDuration,
            customBuildScriptURL: customBuildScriptURL,
            log: ""
        )
    }
}

struct LibrarySnapshot: Codable, Equatable {
    static let currentVersion = 1

    let version: Int
    let key: LibrarySnapshotKey
    let savedAt: Date
    let selectedGameID: String?
    let entries: [CachedGameEntry]

    init(
        version: Int = Self.currentVersion,
        key: LibrarySnapshotKey,
        savedAt: Date = Date(),
        selectedGameID: String?,
        entries: [CachedGameEntry]
    ) {
        self.version = version
        self.key = key
        self.savedAt = savedAt
        self.selectedGameID = selectedGameID
        self.entries = entries
    }
}

enum SidebarFilter: String, CaseIterable {
    case all = "All"
    case unbuilt = "Unbuilt"
    case outdated = "Updates"
    case failed = "Failed"
}

enum BuildOutputMode: String, CaseIterable {
    case applications
    case custom

    var label: String {
        switch self {
        case .applications: "Applications"
        case .custom: "Custom Folder"
        }
    }
}

enum BuildRootMode: String, CaseIterable {
    case insideSource
    case custom

    var label: String {
        switch self {
        case .insideSource: "Inside Source Folder"
        case .custom: "Custom Folder"
        }
    }
}

enum WorkFolderRetentionPolicy: String, CaseIterable {
    case keepAll
    case keepShaderCacheOnly
    case deleteAll

    var label: String {
        switch self {
        case .keepAll: "Keep All"
        case .keepShaderCacheOnly: "Keep Shader Cache Only"
        case .deleteAll: "Delete All"
        }
    }

    static func migrated(from rawValue: String?, legacyDeleteAll: Bool) -> WorkFolderRetentionPolicy {
        if let rawValue, let policy = WorkFolderRetentionPolicy(rawValue: rawValue) {
            return policy
        }
        return legacyDeleteAll ? .deleteAll : .keepAll
    }
}

enum PostBuildCleanupPolicy: String, CaseIterable {
    case useDefault
    case keepAll
    case keepShaderCacheOnly
    case deleteAll

    init?(legacyOrRawValue rawValue: String) {
        switch rawValue {
        case "keep":
            self = .keepAll
        case "delete":
            self = .deleteAll
        default:
            self.init(rawValue: rawValue)
        }
    }

    var label: String {
        switch self {
        case .useDefault: "Default"
        case .keepAll: "Keep All"
        case .keepShaderCacheOnly: "Keep Shader Cache Only"
        case .deleteAll: "Delete All"
        }
    }
}

struct GameDiskUsage: Equatable, Sendable {
    var builtBytes: Int64 = 0
    var sourceBytes: Int64 = 0
    var workBytes: Int64 = 0

    var totalBytes: Int64 {
        builtBytes + sourceBytes + workBytes
    }

    var reclaimableBytes: Int64 {
        workBytes
    }

    static func + (lhs: GameDiskUsage, rhs: GameDiskUsage) -> GameDiskUsage {
        GameDiskUsage(
            builtBytes: lhs.builtBytes + rhs.builtBytes,
            sourceBytes: lhs.sourceBytes + rhs.sourceBytes,
            workBytes: lhs.workBytes + rhs.workBytes
        )
    }
}

struct VolumeSpaceInfo: Equatable, Sendable, Identifiable {
    static let lowSpaceThresholdBytes: Int64 = 20_000_000_000

    let id: String
    let volumeName: String
    let roleLabel: String
    let folderPaths: [String]
    let availableBytes: Int64
    let totalBytes: Int64
    let isExternal: Bool

    var usedBytes: Int64 {
        max(0, totalBytes - availableBytes)
    }

    var isLowSpace: Bool {
        availableBytes < Self.lowSpaceThresholdBytes
    }
}

enum PreflightStatus: Equatable, Sendable {
    case passed
    case warning
    case failed

    var iconName: String {
        switch self {
        case .passed: "checkmark.circle.fill"
        case .warning: "exclamationmark.triangle.fill"
        case .failed: "xmark.circle.fill"
        }
    }

    var color: Color {
        switch self {
        case .passed: .green
        case .warning: .orange
        case .failed: .red
        }
    }
}

enum PreflightRepairAction: Equatable, Sendable {
    case downloadMetalToolchain
    case brewInstall(brewPath: String, formulas: [String])
    case pipInstall(pythonPath: String, packages: [String], breakSystemPackages: Bool)
    case openURL(URL, label: String)

    var buttonTitle: String {
        switch self {
        case .downloadMetalToolchain:
            "Download Metal"
        case let .brewInstall(_, formulas):
            "Install \(formulas.joined(separator: ", "))"
        case .pipInstall:
            "Install Packages"
        case let .openURL(_, label):
            label
        }
    }

    var isAutomated: Bool {
        switch self {
        case .downloadMetalToolchain, .brewInstall, .pipInstall:
            true
        case .openURL:
            false
        }
    }

    var executableAndArguments: (executable: String, arguments: [String])? {
        switch self {
        case .downloadMetalToolchain:
            ("/usr/bin/xcodebuild", ["-downloadComponent", "MetalToolchain"])
        case let .brewInstall(brewPath, formulas):
            (brewPath, ["install"] + formulas)
        case let .pipInstall(pythonPath, packages, breakSystemPackages):
            (
                pythonPath,
                ["-m", "pip", "install"]
                    + (breakSystemPackages ? ["--break-system-packages"] : [])
                    + packages
            )
        case .openURL:
            nil
        }
    }

    var commandSummary: String {
        switch self {
        case .downloadMetalToolchain:
            "xcodebuild -downloadComponent MetalToolchain"
        case let .brewInstall(_, formulas):
            "brew install \(formulas.joined(separator: " "))"
        case let .pipInstall(pythonPath, packages, breakSystemPackages):
            "\(pythonPath) -m pip install\(breakSystemPackages ? " --break-system-packages" : "") \(packages.joined(separator: " "))"
        case let .openURL(url, _):
            url.absoluteString
        }
    }
}

struct PreflightCheckItem: Identifiable, Equatable, Sendable {
    let id: String
    let title: String
    let status: PreflightStatus
    let detail: String
    let isRequired: Bool
    var repairAction: PreflightRepairAction?
}

struct NXNativeRepoStatus: Equatable, Sendable {
    let branch: String
    let commitHash: String
}

enum AppFreshness: Equatable, Sendable {
    case upToDate
    case shadersStale(appChain: String, repoChain: String)
    case behind(commits: Int)
    case notInHistory
    case unknown

    var isShadersStale: Bool {
        if case .shadersStale = self {
            return true
        }
        return false
    }
}

struct NXNativeToolchainInfo: Equatable, Sendable {
    let chain: String?
    let headCommit: String?
}

enum SidebarDragPayload {
    private static let prefix = "nxcompile-sidebar-drag:"

    static func encode(gameIDs: [String]) -> String {
        guard let data = try? JSONEncoder().encode(gameIDs),
              let json = String(data: data, encoding: .utf8)
        else {
            return prefix + "[]"
        }
        return prefix + json
    }

    static func decode(_ string: String) -> [String]? {
        guard string.hasPrefix(prefix) else { return nil }
        let json = String(string.dropFirst(prefix.count))
        guard let data = json.data(using: .utf8),
              let ids = try? JSONDecoder().decode([String].self, from: data),
              !ids.isEmpty
        else {
            return nil
        }
        return ids
    }
}
