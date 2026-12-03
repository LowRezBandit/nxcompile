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
        case let .failed(code): "Failed (\(code))"
        case .stopped: "Stopped"
        case .cancelled: "Cancelled"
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
}

struct BuildArtifactInfo: Equatable {
    let appName: String
    let version: String
    let buildDate: Date
    let commit: String
    let chain: String?
    let sizeBytes: Int64?
    var bundleIdentifier: String?
    var minimumSystemVersion: String?
}

enum SourcePackageKind: Int, Comparable, Hashable {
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

struct SourcePackageInfo: Identifiable, Equatable {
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

struct PreflightCheckItem: Identifiable, Equatable, Sendable {
    let id: String
    let title: String
    let status: PreflightStatus
    let detail: String
    let isRequired: Bool
}

struct NXNativeRepoStatus: Equatable, Sendable {
    let branch: String
    let commitHash: String
}
