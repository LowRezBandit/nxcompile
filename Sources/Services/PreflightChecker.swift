import Foundation

enum PreflightChecker {
    struct Configuration: Sendable {
        let sourcesPath: String
        let nxnativeRepoPath: String
        let prodKeysPath: String
        let extraPath: String
        var gamesRootPath: String = "/Applications"
        var buildRootMode: BuildRootMode = .insideSource
        var customBuildRootPath: String = ""
        var mountedVolumeURLsOverride: [URL]?
        var isSourcesNetworkVolumeOverride: Bool?
    }

    struct PullResult: Sendable {
        let succeeded: Bool
        let message: String
    }

    /// Runs environment health checks for required paths, Xcode, Metal, CLI tools, Python 3.12+ (arm64) & packages, and optional Switch 1 assets.
    static func runChecks(config: Configuration) -> [PreflightCheckItem] {
        let fm = FileManager.default
        let effectivePath = buildEffectivePATH(extraPath: config.extraPath)

        let repoTrimmed = config.nxnativeRepoPath.trimmingCharacters(in: .whitespacesAndNewlines)
        let repoURL = URL(fileURLWithPath: repoTrimmed)
        var isRepoDir: ObjCBool = false
        let repoExists = !repoTrimmed.isEmpty
            && fm.fileExists(atPath: repoURL.path, isDirectory: &isRepoDir)
            && isRepoDir.boolValue
        let repoValid = repoExists && isValidRepoRoot(repoURL)

        let repoDetail: String = {
            if repoValid {
                return "Found scripts/build_ipa_from_nsp.py & dm/games/settings.tsv"
            }
            if repoExists {
                var missing: [String] = []
                if !fm.fileExists(atPath: repoURL.appendingPathComponent("scripts/build_ipa_from_nsp.py").path) {
                    missing.append("scripts/build_ipa_from_nsp.py")
                }
                if !fm.fileExists(atPath: repoURL.appendingPathComponent("dm/games/settings.tsv").path) {
                    missing.append("dm/games/settings.tsv")
                }
                return "Missing \(missing.joined(separator: ", ")) in \(repoURL.path)"
            }
            return "Folder not found: \(repoTrimmed)"
        }()

        let repoCheck = PreflightCheckItem(
            id: "nxnative-repo",
            title: "NXNative Repository",
            status: repoValid ? .passed : .failed,
            detail: repoDetail,
            isRequired: true
        )

        let sourcesTrimmed = config.sourcesPath.trimmingCharacters(in: .whitespacesAndNewlines)
        let sourcesURL = URL(fileURLWithPath: sourcesTrimmed)
        var isSourcesDir: ObjCBool = false
        let sourcesUnmountedVol = sourcesTrimmed.isEmpty
            ? nil
            : unmountedVolumeName(for: sourcesURL, mountedVolumeURLs: config.mountedVolumeURLsOverride)
        let sourcesExists = !sourcesTrimmed.isEmpty
            && sourcesUnmountedVol == nil
            && fm.fileExists(atPath: sourcesTrimmed, isDirectory: &isSourcesDir)
            && isSourcesDir.boolValue
        let sourcesDetail: String = if let vol = sourcesUnmountedVol {
            "Volume '\(vol)' is not mounted (\(sourcesTrimmed))"
        } else if sourcesExists {
            sourcesTrimmed
        } else {
            "Folder not found: \(sourcesTrimmed)"
        }
        let sourcesCheck = PreflightCheckItem(
            id: "sources-folder",
            title: "Game Sources Folder",
            status: sourcesExists ? .passed : .failed,
            detail: sourcesDetail,
            isRequired: true
        )

        let outputCheck = checkTargetDirectory(
            id: "output-folder",
            title: "Built Games Output Folder",
            path: config.gamesRootPath,
            emptyError: "No output folder is configured",
            mountedVolumeURLs: config.mountedVolumeURLsOverride
        )

        var extraFolderChecks: [PreflightCheckItem] = [outputCheck]
        if config.buildRootMode == .custom {
            extraFolderChecks.append(
                checkTargetDirectory(
                    id: "build-root-folder",
                    title: "Intermediate Build Folder",
                    path: config.customBuildRootPath,
                    emptyError: "Custom Folder is selected, but no folder path is configured",
                    mountedVolumeURLs: config.mountedVolumeURLsOverride
                )
            )
        }

        let isSourcesNetwork = config.isSourcesNetworkVolumeOverride ?? (sourcesExists && isNetworkVolume(sourcesURL))
        if isSourcesNetwork, config.buildRootMode == .insideSource {
            extraFolderChecks.append(
                PreflightCheckItem(
                    id: "smb-build-root-tip",
                    title: "Network Source Volume Performance",
                    status: .warning,
                    detail: "Game Sources Folder is on a network volume. Set Intermediate Build Folder to a local SSD in General Settings for faster builds.",
                    isRequired: false
                )
            )
        }

        let xcodeCheck = checkXcode()
        let metalCheck = checkMetalToolchain()
        let (homebrewCheck, cliToolsCheck) = checkHomebrewAndCLITools(searchPath: effectivePath)
        let pythonChecks = checkPythonAndPackages(
            repoURL: repoURL,
            repoExists: repoExists,
            searchPath: effectivePath
        )

        let keysTrimmed = config.prodKeysPath.trimmingCharacters(in: .whitespacesAndNewlines)
        var isKeysDir: ObjCBool = false
        let keysExists = !keysTrimmed.isEmpty
            && fm.fileExists(atPath: keysTrimmed, isDirectory: &isKeysDir)
            && !isKeysDir.boolValue
        let keysCheck = PreflightCheckItem(
            id: "prod-keys",
            title: "Switch 1 Keys (prod.keys)",
            status: keysExists ? .passed : .warning,
            detail: keysExists
                ? keysTrimmed
                : "Not found (required for Switch 1 builds; Switch 2 builds work without it)",
            isRequired: false
        )

        let nxExtractURL = repoURL.appendingPathComponent("dm/tools/nx_extract_bin/nx_extract")
        let nxExtractExists = repoExists && fm.fileExists(atPath: nxExtractURL.path)
        let nxExtractCheck = PreflightCheckItem(
            id: "nx-extract",
            title: "nx_extract Metadata Tool",
            status: nxExtractExists ? .passed : .warning,
            detail: nxExtractExists
                ? "Found at dm/tools/nx_extract_bin/nx_extract"
                : "Not found (optional; used for deep package metadata scanning)",
            isRequired: false
        )

        return [
            repoCheck,
            sourcesCheck,
        ] + extraFolderChecks + [
            xcodeCheck,
            metalCheck,
            homebrewCheck,
            cliToolsCheck,
        ] + pythonChecks + [
            keysCheck,
            nxExtractCheck,
        ]
    }

    /// Returns the volume name if `url` points inside `/Volumes/<Name>` and that volume is not mounted.
    static func unmountedVolumeName(for url: URL, mountedVolumeURLs: [URL]? = nil) -> String? {
        let path = url.standardizedFileURL.path
        let prefix = "/Volumes/"
        guard path.hasPrefix(prefix) else { return nil }
        let remainder = path.dropFirst(prefix.count)
        guard let volumeName = remainder.split(separator: "/", maxSplits: 1).first, !volumeName.isEmpty else {
            return nil
        }
        let mountPointPath = "\(prefix)\(volumeName)"
        let mounted = mountedVolumeURLs
            ?? FileManager.default.mountedVolumeURLs(includingResourceValuesForKeys: nil, options: [])
            ?? []
        let isMounted = mounted.contains { $0.standardizedFileURL.path == mountPointPath }
        return isMounted ? nil : String(volumeName)
    }

    /// Returns `true` when `url` resides on a non-local (e.g. SMB/NFS) filesystem.
    static func isNetworkVolume(_ url: URL) -> Bool {
        guard let values = try? url.resourceValues(forKeys: [.volumeIsLocalKey]),
              let isLocal = values.volumeIsLocal
        else {
            return false
        }
        return !isLocal
    }

    private static func isDirectoryPathWritable(_ url: URL) -> Bool {
        let fm = FileManager.default
        var current = url.standardizedFileURL
        while true {
            var isDir: ObjCBool = false
            if fm.fileExists(atPath: current.path, isDirectory: &isDir) {
                return isDir.boolValue && fm.isWritableFile(atPath: current.path)
            }
            let parent = current.deletingLastPathComponent()
            if parent.path == current.path {
                return false
            }
            current = parent
        }
    }

    private static func checkTargetDirectory(
        id: String,
        title: String,
        path: String,
        emptyError: String,
        mountedVolumeURLs: [URL]?
    ) -> PreflightCheckItem {
        let trimmed = path.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            return PreflightCheckItem(id: id, title: title, status: .failed, detail: emptyError, isRequired: true)
        }
        let url = URL(fileURLWithPath: trimmed)
        if let volumeName = unmountedVolumeName(for: url, mountedVolumeURLs: mountedVolumeURLs) {
            return PreflightCheckItem(
                id: id,
                title: title,
                status: .failed,
                detail: "Volume '\(volumeName)' is not mounted (\(trimmed))",
                isRequired: true
            )
        }
        guard isDirectoryPathWritable(url) else {
            return PreflightCheckItem(
                id: id,
                title: title,
                status: .failed,
                detail: "Folder is not writable: \(trimmed)",
                isRequired: true
            )
        }
        return PreflightCheckItem(id: id, title: title, status: .passed, detail: trimmed, isRequired: true)
    }

    static func isValidRepoRoot(_ url: URL) -> Bool {
        let fm = FileManager.default
        return fm.isReadableFile(atPath: url.appendingPathComponent("scripts/build_ipa_from_nsp.py").path)
            && fm.isReadableFile(atPath: url.appendingPathComponent("dm/games/settings.tsv").path)
    }

    /// Searches upward from `NXNATIVE_REPO`, cwd, and app bundle to locate an `nxnative` checkout.
    static func autoDetectRepoRoot(
        savedPath: String? = nil,
        environment: [String: String] = ProcessInfo.processInfo.environment,
        searchSeeds: [URL]? = nil
    ) -> URL? {
        if let savedPath = savedPath?.trimmingCharacters(in: .whitespacesAndNewlines), !savedPath.isEmpty {
            let url = URL(fileURLWithPath: savedPath)
            if isValidRepoRoot(url) {
                return url.standardizedFileURL
            }
        }

        var seeds: [URL] = searchSeeds ?? [
            URL(fileURLWithPath: FileManager.default.currentDirectoryPath),
            Bundle.main.bundleURL,
            URL(fileURLWithPath: CommandLine.arguments.first ?? "").deletingLastPathComponent(),
        ]
        if let envRepo = environment["NXNATIVE_REPO"]?.trimmingCharacters(in: .whitespacesAndNewlines),
           !envRepo.isEmpty
        {
            seeds.insert(URL(fileURLWithPath: envRepo), at: 0)
        }

        for seed in seeds {
            var cursor = seed.standardizedFileURL
            for _ in 0 ..< 8 {
                if isValidRepoRoot(cursor) {
                    return cursor
                }
                let parent = cursor.deletingLastPathComponent()
                if parent.path == cursor.path {
                    break
                }
                cursor = parent
            }
        }
        return nil
    }

    /// Scans common macOS locations (env vars, Switch emulators, `~/keys`, `~/Games`, and `/Volumes`)
    /// for a readable, non-empty `prod.keys` file. Never reads or logs key contents.
    static func autoDetectProdKeys(
        savedPath: String? = nil,
        environment: [String: String] = ProcessInfo.processInfo.environment,
        homeDirectory: URL = FileManager.default.homeDirectoryForCurrentUser,
        volumesDirectory: URL? = URL(fileURLWithPath: "/Volumes", isDirectory: true)
    ) -> String? {
        let fm = FileManager.default

        func validKeyFile(_ path: String) -> Bool {
            let trimmed = path.trimmingCharacters(in: .whitespacesAndNewlines)
            var isDir: ObjCBool = false
            guard !trimmed.isEmpty,
                  fm.fileExists(atPath: trimmed, isDirectory: &isDir),
                  !isDir.boolValue,
                  fm.isReadableFile(atPath: trimmed)
            else {
                return false
            }
            let url = URL(fileURLWithPath: trimmed)
            let resourceValues = try? url.resourceValues(forKeys: [.isSymbolicLinkKey])
            if resourceValues?.isSymbolicLink == true {
                return false
            }
            guard let attrs = try? fm.attributesOfItem(atPath: trimmed),
                  let size = attrs[.size] as? NSNumber,
                  size.int64Value > 0
            else {
                return false
            }
            return true
        }

        func resolveKeyFileOrDirectory(_ path: String) -> String? {
            let trimmed = path.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else { return nil }
            if validKeyFile(trimmed) {
                return URL(fileURLWithPath: trimmed).standardizedFileURL.path
            }
            var isDir: ObjCBool = false
            if fm.fileExists(atPath: trimmed, isDirectory: &isDir), isDir.boolValue {
                let nested = URL(fileURLWithPath: trimmed).appendingPathComponent("prod.keys").path
                if validKeyFile(nested) {
                    return URL(fileURLWithPath: nested).standardizedFileURL.path
                }
            }
            return nil
        }

        if let savedPath, let resolved = resolveKeyFileOrDirectory(savedPath) {
            return resolved
        }

        for envKey in ["PROD_KEYS", "DM_KEYS"] {
            if let envPath = environment[envKey], let resolved = resolveKeyFileOrDirectory(envPath) {
                return resolved
            }
        }

        let relativeCandidates = [
            "Library/Application Support/nxnative/prod.keys",
            "Library/Application Support/nxnative/system/prod.keys",
            "Library/Application Support/Ryujinx/system/prod.keys",
            ".config/Ryujinx/system/prod.keys",
            "Library/Application Support/yuzu/keys/prod.keys",
            "Library/Application Support/suyu/keys/prod.keys",
            "Library/Application Support/sudachi/keys/prod.keys",
            "Library/Application Support/eden/keys/prod.keys",
            "Library/Application Support/citron/keys/prod.keys",
            ".switch/prod.keys",
            "keys/prod.keys",
            "Keys/prod.keys",
            "prod.keys",
            "Games/prod.keys",
            "Games/keys/prod.keys",
            "Switch/prod.keys",
            "Switch/keys/prod.keys",
            "Documents/prod.keys",
            "Downloads/prod.keys",
            "Desktop/prod.keys",
        ]

        for rel in relativeCandidates {
            let candidate = homeDirectory.appendingPathComponent(rel).path
            if validKeyFile(candidate) {
                return URL(fileURLWithPath: candidate).standardizedFileURL.path
            }
        }

        if let volumesDirectory,
           let mounts = try? fm.contentsOfDirectory(
               at: volumesDirectory,
               includingPropertiesForKeys: [.isDirectoryKey, .isSymbolicLinkKey],
               options: [.skipsHiddenFiles]
           )
        {
            for mount in mounts {
                let vals = try? mount.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey])
                if vals?.isSymbolicLink == true || vals?.isDirectory != true {
                    continue
                }
                for sub in ["prod.keys", "keys/prod.keys", "Keys/prod.keys", "switch/prod.keys", "Switch/prod.keys", "nsp/prod.keys"] {
                    let candidate = mount.appendingPathComponent(sub).path
                    if validKeyFile(candidate) {
                        return URL(fileURLWithPath: candidate).standardizedFileURL.path
                    }
                }
            }
        }

        return nil
    }

    /// Resolves Python 3, preferring the repo `.venv`, then Homebrew (`arm64`) on `PATH`, then system Python.
    static func autoDetectPython(repoURL: URL?, repoExists: Bool, extraPath: String) -> String? {
        if let repoURL, repoExists {
            let venvPython = repoURL.appendingPathComponent(".venv/bin/python3")
            if FileManager.default.isExecutableFile(atPath: venvPython.path) {
                return venvPython.path
            }
        }
        return resolveExecutable("python3", searchPath: buildEffectivePATH(extraPath: extraPath))
    }

    static func needsOnboarding(sourcesPath: String, nxnativeRepoPath: String) -> Bool {
        let fm = FileManager.default
        let sourcesTrimmed = sourcesPath.trimmingCharacters(in: .whitespacesAndNewlines)
        var isSourcesDir: ObjCBool = false
        let sourcesOK = !sourcesTrimmed.isEmpty
            && fm.fileExists(atPath: sourcesTrimmed, isDirectory: &isSourcesDir)
            && isSourcesDir.boolValue

        let repoTrimmed = nxnativeRepoPath.trimmingCharacters(in: .whitespacesAndNewlines)
        let repoURL = URL(fileURLWithPath: repoTrimmed)
        let repoOK = !repoTrimmed.isEmpty && isValidRepoRoot(repoURL)

        return !(sourcesOK && repoOK)
    }

    private static func checkXcode() -> PreflightCheckItem {
        let result = runCapture("/usr/bin/xcodebuild", arguments: ["-version"])
        if result.exitCode == 0 {
            let firstLine = result.output
                .split(whereSeparator: \.isNewline)
                .first
                .map(String.init)?
                .trimmingCharacters(in: .whitespacesAndNewlines)
            if let firstLine, !firstLine.isEmpty {
                return PreflightCheckItem(
                    id: "xcode",
                    title: "Xcode",
                    status: .passed,
                    detail: firstLine,
                    isRequired: true
                )
            }
        }
        return PreflightCheckItem(
            id: "xcode",
            title: "Xcode",
            status: .failed,
            detail: "Xcode not found (xcodebuild -version failed)",
            isRequired: true,
            repairAction: URL(string: "https://developer.apple.com/download/all/")
                .map { .openURL($0, label: "Get Xcode") }
        )
    }

    private static func checkMetalToolchain() -> PreflightCheckItem {
        let findResult = runCapture("/usr/bin/xcrun", arguments: ["-find", "metal"])
        let metalPath = findResult.output.trimmingCharacters(in: .whitespacesAndNewlines)
        if findResult.exitCode == 0, !metalPath.isEmpty {
            let verResult = runCapture("/usr/bin/xcrun", arguments: ["metal", "--version"])
            let versionLine = verResult.output
                .split(whereSeparator: \.isNewline)
                .first
                .map(String.init)?
                .trimmingCharacters(in: .whitespacesAndNewlines)
            let detail = (verResult.exitCode == 0 && versionLine?.isEmpty == false)
                ? (versionLine ?? metalPath)
                : metalPath
            return PreflightCheckItem(
                id: "metal",
                title: "Metal Toolchain",
                status: .passed,
                detail: detail,
                isRequired: true
            )
        }
        return PreflightCheckItem(
            id: "metal",
            title: "Metal Toolchain",
            status: .failed,
            detail: "Metal compiler component not installed (run: xcodebuild -downloadComponent MetalToolchain)",
            isRequired: true,
            repairAction: .downloadMetalToolchain
        )
    }

    private static func checkHomebrewAndCLITools(searchPath: String) -> (homebrew: PreflightCheckItem, cliTools: PreflightCheckItem) {
        let brewPath = resolveExecutable("brew", searchPath: searchPath)
        let homebrewItem = PreflightCheckItem(
            id: "homebrew",
            title: "Homebrew",
            status: brewPath != nil ? .passed : .warning,
            detail: brewPath ?? "Not found (optional; needed to install missing CLI tools via brew)",
            isRequired: false,
            repairAction: brewPath == nil
                ? URL(string: "https://brew.sh").map { .openURL($0, label: "Get Homebrew") }
                : nil
        )

        let requiredBins: [(bin: String, label: String, formula: String)] = [
            ("git", "git", "git"),
            ("xcodegen", "xcodegen", "xcodegen"),
            ("zstd", "zstd", "zstd"),
            ("glslangValidator", "glslangValidator (glslang)", "glslang"),
        ]
        var missingLabels: [String] = []
        var missingFormulas: [String] = []
        for entry in requiredBins where resolveExecutable(entry.bin, searchPath: searchPath) == nil {
            missingLabels.append(entry.label)
            missingFormulas.append(entry.formula)
        }

        let cliRepair: PreflightRepairAction? = if !missingFormulas.isEmpty, let brewPath {
            .brewInstall(brewPath: brewPath, formulas: missingFormulas)
        } else {
            nil
        }

        let cliItem = PreflightCheckItem(
            id: "cli-tools",
            title: "CLI Build Tools",
            status: missingLabels.isEmpty ? .passed : .failed,
            detail: missingLabels.isEmpty
                ? "git, xcodegen, zstd, glslangValidator available"
                : "Missing on PATH: \(missingLabels.joined(separator: ", "))",
            isRequired: true,
            repairAction: cliRepair
        )

        return (homebrewItem, cliItem)
    }

    private static func checkPythonAndPackages(
        repoURL: URL,
        repoExists: Bool,
        searchPath: String
    ) -> [PreflightCheckItem] {
        let brewPath = resolveExecutable("brew", searchPath: searchPath)
        let pythonPath: String? = {
            if repoExists {
                let venvPython = repoURL.appendingPathComponent(".venv/bin/python3")
                if FileManager.default.isExecutableFile(atPath: venvPython.path) {
                    return venvPython.path
                }
            }
            return resolveExecutable("python3", searchPath: searchPath)
        }()

        guard let pythonPath else {
            return [
                PreflightCheckItem(
                    id: "python",
                    title: "Python 3",
                    status: .failed,
                    detail: "Neither .venv/bin/python3 nor python3 on PATH was found",
                    isRequired: true,
                    repairAction: brewPath.map { .brewInstall(brewPath: $0, formulas: ["python"]) }
                ),
            ]
        }

        let probeScript = """
        import importlib.metadata, importlib.util, json, os, platform, sys, sysconfig
        ver = list(sys.version_info[:3])
        arch = platform.machine()
        in_venv = (sys.prefix != sys.base_prefix)
        stdlib = sysconfig.get_path("stdlib") or ""
        ext_managed = (not in_venv) and os.path.exists(os.path.join(stdlib, "EXTERNALLY-MANAGED"))
        missing = []
        for mod, spec in [("lz4", "lz4"), ("fontTools", "fonttools"), ("nsz", "nsz"), ("zbic", "zbic")]:
            if importlib.util.find_spec(mod) is None:
                missing.append(spec)
        if importlib.util.find_spec("capstone") is None:
            missing.append("capstone>=5,<6")
        else:
            try:
                cv = importlib.metadata.version("capstone")
                major = int(cv.split(".")[0])
                if major != 5:
                    missing.append("capstone>=5,<6")
            except Exception:
                missing.append("capstone>=5,<6")
        if sys.version_info < (3, 14) and importlib.util.find_spec("backports.zstd") is None:
            missing.append("backports.zstd")
        print(json.dumps({
            "version": ver,
            "arch": arch,
            "ext_managed": ext_managed,
            "missing": missing
        }))
        """

        let probe = runCapture(pythonPath, arguments: ["-c", probeScript])
        if probe.exitCode == 0,
           let parsed = parsePythonProbeOutput(probe.output, pythonPath: pythonPath, brewPath: brewPath)
        {
            return [parsed.python, parsed.packages]
        }

        return [
            PreflightCheckItem(
                id: "python",
                title: "Python 3",
                status: .failed,
                detail: "Could not inspect Python environment at \(pythonPath)",
                isRequired: true,
                repairAction: brewPath.map { .brewInstall(brewPath: $0, formulas: ["python"]) }
            ),
        ]
    }

    static func parsePythonProbeOutput(
        _ jsonString: String,
        pythonPath: String,
        brewPath: String? = nil
    ) -> (python: PreflightCheckItem, packages: PreflightCheckItem)? {
        let trimmed = jsonString.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let data = trimmed.data(using: .utf8),
              let info = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let ver = info["version"] as? [Int], ver.count >= 2,
              let arch = info["arch"] as? String
        else {
            return nil
        }

        let verText = ver.map(String.init).joined(separator: ".")
        let isVersionOK = ver[0] > 3 || (ver[0] == 3 && ver[1] >= 12)
        let isArm64 = arch == "arm64"

        let pythonItem = if isVersionOK, isArm64 {
            PreflightCheckItem(
                id: "python",
                title: "Python 3",
                status: .passed,
                detail: "Python \(verText) (\(arch)) — \(pythonPath)",
                isRequired: true
            )
        } else {
            PreflightCheckItem(
                id: "python",
                title: "Python 3",
                status: .warning,
                detail: !isArm64
                    ? "Needs arm64 Python (found \(arch) \(verText) at \(pythonPath))"
                    : "Needs Python 3.12+ (found \(verText) at \(pythonPath))",
                isRequired: true,
                repairAction: brewPath.map { .brewInstall(brewPath: $0, formulas: ["python"]) }
            )
        }

        let missingPkgs = info["missing"] as? [String] ?? []
        let extManaged = info["ext_managed"] as? Bool ?? false
        let packagesItem = if missingPkgs.isEmpty {
            PreflightCheckItem(
                id: "pypkgs",
                title: "Python Packages",
                status: .passed,
                detail: "lz4, capstone 5.x, fonttools, nsz, zbic installed",
                isRequired: true
            )
        } else {
            PreflightCheckItem(
                id: "pypkgs",
                title: "Python Packages",
                status: .failed,
                detail: "Missing: \(missingPkgs.joined(separator: ", "))\(extManaged ? " (EXTERNALLY-MANAGED; use .venv or --break-system-packages)" : "")",
                isRequired: true,
                repairAction: .pipInstall(
                    pythonPath: pythonPath,
                    packages: missingPkgs,
                    breakSystemPackages: extManaged
                )
            )
        }

        return (pythonItem, packagesItem)
    }

    static func readRepoStatus(at repoURL: URL, extraPath: String) -> NXNativeRepoStatus? {
        let fm = FileManager.default
        guard fm.fileExists(atPath: repoURL.appendingPathComponent(".git").path),
              let gitPath = resolveExecutable("git", searchPath: buildEffectivePATH(extraPath: extraPath))
        else {
            return nil
        }

        let branchResult = runGit(["rev-parse", "--abbrev-ref", "HEAD"], gitPath: gitPath, in: repoURL)
        let hashResult = runGit(["rev-parse", "--short", "HEAD"], gitPath: gitPath, in: repoURL)
        guard branchResult.exitCode == 0, hashResult.exitCode == 0 else { return nil }

        let branch = branchResult.output.trimmingCharacters(in: .whitespacesAndNewlines)
        let hash = hashResult.output.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !branch.isEmpty, !hash.isEmpty else { return nil }
        return NXNativeRepoStatus(branch: branch, commitHash: hash)
    }

    static func stripDirtySuffix(_ commit: String) -> String {
        var cleaned = commit.trimmingCharacters(in: .whitespacesAndNewlines)
        for suffix in ["+dirty", "-dirty"] where cleaned.hasSuffix(suffix) {
            cleaned = String(cleaned.dropLast(suffix.count))
        }
        return cleaned
    }

    static func readDMSHChain(at repoURL: URL) -> String? {
        let headerURL = repoURL.appendingPathComponent("dm/gfx/nvn/dmsh_chain.h")
        guard let content = try? String(contentsOf: headerURL, encoding: .utf8) else {
            return nil
        }
        for rawLine in content.split(whereSeparator: \.isNewline) {
            var line = String(rawLine)
            if let commentRange = line.range(of: "//") {
                line = String(line[..<commentRange.lowerBound])
            }
            if let blockStart = line.range(of: "/*") {
                line = String(line[..<blockStart.lowerBound])
            }
            let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
            guard trimmed.hasPrefix("#define") else { continue }
            let afterDefine = trimmed.dropFirst("#define".count).trimmingCharacters(in: .whitespaces)
            guard afterDefine.hasPrefix("DMSH_CHAIN") else { continue }
            let remainder = afterDefine.dropFirst("DMSH_CHAIN".count)
            guard remainder.first?.isWhitespace == true else { continue }
            var value = remainder.trimmingCharacters(in: .whitespaces)
            if value.hasPrefix("\""), value.hasSuffix("\""), value.count >= 2 {
                value = String(value.dropFirst().dropLast())
            }
            if !value.isEmpty {
                return value
            }
        }
        return nil
    }

    static func readToolchainInfo(at repoURL: URL, extraPath: String) -> NXNativeToolchainInfo {
        let chain = readDMSHChain(at: repoURL)
        let fm = FileManager.default
        var headCommit: String?

        if fm.fileExists(atPath: repoURL.appendingPathComponent(".git").path),
           let gitPath = resolveExecutable("git", searchPath: buildEffectivePATH(extraPath: extraPath))
        {
            let hashResult = runGit(["rev-parse", "--short=12", "HEAD"], gitPath: gitPath, in: repoURL)
            if hashResult.exitCode == 0 {
                let trimmed = stripDirtySuffix(hashResult.output)
                if !trimmed.isEmpty {
                    headCommit = trimmed
                }
            }
        }

        if headCommit == nil {
            let stampURL = repoURL.appendingPathComponent(".nxnative-commit")
            if let stamp = try? String(contentsOf: stampURL, encoding: .utf8) {
                let trimmed = stripDirtySuffix(stamp)
                if !trimmed.isEmpty {
                    headCommit = trimmed
                }
            }
        }

        return NXNativeToolchainInfo(chain: chain, headCommit: headCommit)
    }

    static func classifyFreshness(
        for info: BuildArtifactInfo,
        toolchain: NXNativeToolchainInfo,
        repoURL: URL,
        gitPath: String?
    ) -> AppFreshness {
        if let repoChain = toolchain.chain,
           let appChain = info.chain?.trimmingCharacters(in: .whitespacesAndNewlines),
           !appChain.isEmpty,
           appChain != repoChain
        {
            return .shadersStale(appChain: appChain, repoChain: repoChain)
        }

        let appCommit = stripDirtySuffix(info.commit)
        guard !appCommit.isEmpty, appCommit != "latest", appCommit != "?" else {
            return .unknown
        }

        if let headCommit = toolchain.headCommit,
           headCommit.hasPrefix(appCommit) || appCommit.hasPrefix(headCommit)
        {
            return .upToDate
        }

        let fm = FileManager.default
        guard let gitPath,
              fm.fileExists(atPath: repoURL.appendingPathComponent(".git").path)
        else {
            return .unknown
        }

        let ancestorCheck = runGit(["merge-base", "--is-ancestor", appCommit, "HEAD"], gitPath: gitPath, in: repoURL)
        if ancestorCheck.exitCode == 0 {
            let countResult = runGit(["rev-list", "--count", "\(appCommit)..HEAD"], gitPath: gitPath, in: repoURL)
            if countResult.exitCode == 0,
               let count = Int(countResult.output.trimmingCharacters(in: .whitespacesAndNewlines))
            {
                return count == 0 ? .upToDate : .behind(commits: count)
            }
            return .unknown
        } else if ancestorCheck.exitCode == 1 {
            return .notInHistory
        }
        return .unknown
    }

    static func evaluateLibraryFreshness(
        games: [GameEntry],
        repoURL: URL,
        extraPath: String
    ) -> (toolchain: NXNativeToolchainInfo, freshnessByGameID: [String: AppFreshness]) {
        let toolchain = readToolchainInfo(at: repoURL, extraPath: extraPath)
        let gitPath = resolveExecutable("git", searchPath: buildEffectivePATH(extraPath: extraPath))

        struct CacheKey: Hashable {
            let chain: String?
            let commit: String
        }
        var cache: [CacheKey: AppFreshness] = [:]
        var byGameID: [String: AppFreshness] = [:]

        func priority(_ freshness: AppFreshness) -> Int {
            switch freshness {
            case .shadersStale: 4
            case .behind: 3
            case .notInHistory: 2
            case .upToDate: 1
            case .unknown: 0
            }
        }

        for game in games where !game.buildInfo.isEmpty {
            var worst: AppFreshness = .unknown
            for info in game.buildInfo {
                let key = CacheKey(chain: info.chain, commit: info.commit)
                let freshness = cache[key] ?? {
                    let computed = classifyFreshness(
                        for: info,
                        toolchain: toolchain,
                        repoURL: repoURL,
                        gitPath: gitPath
                    )
                    cache[key] = computed
                    return computed
                }()
                if priority(freshness) > priority(worst) {
                    worst = freshness
                }
            }
            byGameID[game.id] = worst
        }

        return (toolchain, byGameID)
    }

    static func pullUpdates(at repoURL: URL, extraPath: String) -> PullResult {
        guard let gitPath = resolveExecutable("git", searchPath: buildEffectivePATH(extraPath: extraPath)) else {
            return PullResult(succeeded: false, message: "git executable not found on PATH.")
        }
        let result = runGit(["pull", "--ff-only"], gitPath: gitPath, in: repoURL)
        let trimmed = result.output.trimmingCharacters(in: .whitespacesAndNewlines)
        if result.exitCode == 0 {
            return PullResult(succeeded: true, message: trimmed.isEmpty ? "Repository is up to date." : trimmed)
        }
        return PullResult(succeeded: false, message: trimmed.isEmpty ? "git pull failed (exit \(result.exitCode))." : trimmed)
    }

    static func buildEffectivePATH(extraPath: String) -> String {
        let defaults = ["/opt/homebrew/bin", "/usr/local/bin", "/usr/bin", "/bin", "/usr/sbin", "/sbin"]
        let extra = extraPath
            .split(separator: ":")
            .map { String($0).trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        let envPath = ProcessInfo.processInfo.environment["PATH"]?
            .split(separator: ":")
            .map(String.init) ?? []
        var seen = Set<String>()
        var combined: [String] = []
        for entry in extra + defaults + envPath where seen.insert(entry).inserted {
            combined.append(entry)
        }
        return combined.joined(separator: ":")
    }

    static func resolveExecutable(_ name: String, searchPath: String) -> String? {
        let fm = FileManager.default
        for dir in searchPath.split(separator: ":") {
            let candidate = URL(fileURLWithPath: String(dir)).appendingPathComponent(name).path
            if fm.isExecutableFile(atPath: candidate) {
                return candidate
            }
        }
        return nil
    }

    private static func runGit(_ arguments: [String], gitPath: String, in directory: URL) -> (exitCode: Int32, output: String) {
        runCapture(gitPath, arguments: arguments, currentDirectory: directory)
    }

    private static func runCapture(
        _ executablePath: String,
        arguments: [String],
        currentDirectory: URL? = nil
    ) -> (exitCode: Int32, output: String) {
        guard FileManager.default.isExecutableFile(atPath: executablePath) else {
            return (-1, "Executable not found: \(executablePath)")
        }
        let process = Process()
        process.executableURL = URL(fileURLWithPath: executablePath)
        process.arguments = arguments
        if let currentDirectory {
            process.currentDirectoryURL = currentDirectory
        }

        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = pipe
        process.standardInput = FileHandle.nullDevice

        do {
            try process.run()
            process.waitUntilExit()
            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            let text = String(data: data, encoding: .utf8) ?? ""
            return (process.terminationStatus, text)
        } catch {
            return (-1, error.localizedDescription)
        }
    }
}

/// Runs automated `PreflightRepairAction` commands sequentially with live line streaming and `SIGTERM` cancellation.
final class PreflightRepairRunner: @unchecked Sendable {
    private let lock = NSLock()
    private var currentProcess: Process?
    private var cancelled = false

    private final class LineBuffer: @unchecked Sendable {
        private let lock = NSLock()
        private var buffer = Data()

        func append(_ data: Data, onLine: (String) -> Void) {
            let lines: [String] = lock.withLock {
                buffer.append(data)
                var out: [String] = []
                while let idx = buffer.firstIndex(of: 0x0A) {
                    let slice = buffer[..<idx]
                    buffer.removeSubrange(...idx)
                    let text = String(decoding: slice, as: UTF8.self)
                        .trimmingCharacters(in: CharacterSet(charactersIn: "\r"))
                    if !text.isEmpty {
                        out.append(text)
                    }
                }
                return out
            }
            for line in lines {
                onLine(line)
            }
        }

        func flush(onLine: (String) -> Void) {
            let tail: String = lock.withLock {
                guard !buffer.isEmpty else { return "" }
                let text = String(decoding: buffer, as: UTF8.self)
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                buffer.removeAll()
                return text
            }
            if !tail.isEmpty {
                onLine(tail)
            }
        }
    }

    func run(
        actions: [PreflightRepairAction],
        extraPath: String,
        onLine: @escaping @Sendable (String) -> Void
    ) async -> (succeeded: Bool, summary: String) {
        let runnable = actions.filter(\.isAutomated)
        guard !runnable.isEmpty else {
            return (true, "Nothing to repair automatically.")
        }

        lock.withLock {
            cancelled = false
            currentProcess = nil
        }

        return await Task.detached(priority: .userInitiated) { [weak self] in
            guard let self else { return (false, "Repair runner deallocated.") }
            for action in runnable {
                if lock.withLock({ self.cancelled }) {
                    return (false, "Repair cancelled.")
                }
                onLine("$ \(action.commandSummary)")
                let (ok, code) = execute(action, extraPath: extraPath, onLine: onLine)
                if !ok {
                    let wasCancelled = lock.withLock { self.cancelled }
                    if wasCancelled {
                        return (false, "Repair cancelled.")
                    }
                    return (false, "Command failed (exit \(code)): \(action.commandSummary)")
                }
            }
            return (true, "Environment repair finished.")
        }.value
    }

    func cancel() {
        let proc: Process? = lock.withLock {
            cancelled = true
            return currentProcess
        }
        proc?.terminate()
    }

    private func execute(
        _ action: PreflightRepairAction,
        extraPath: String,
        onLine: @escaping @Sendable (String) -> Void
    ) -> (Bool, Int32) {
        guard let (executable, arguments) = action.executableAndArguments else {
            return (true, 0)
        }

        let process = Process()
        process.executableURL = URL(fileURLWithPath: executable)
        process.arguments = arguments

        var env = ProcessInfo.processInfo.environment
        env["PATH"] = PreflightChecker.buildEffectivePATH(extraPath: extraPath)
        env["PYTHONUNBUFFERED"] = "1"
        process.environment = env

        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = pipe
        process.standardInput = FileHandle.nullDevice

        let lineBuffer = LineBuffer()
        pipe.fileHandleForReading.readabilityHandler = { handle in
            let data = handle.availableData
            if data.isEmpty {
                handle.readabilityHandler = nil
                return
            }
            lineBuffer.append(data, onLine: onLine)
        }

        lock.withLock { currentProcess = process }
        do {
            try process.run()
            process.waitUntilExit()
        } catch {
            lock.withLock { currentProcess = nil }
            pipe.fileHandleForReading.readabilityHandler = nil
            onLine("Error launching \(executable): \(error.localizedDescription)")
            return (false, 1)
        }

        pipe.fileHandleForReading.readabilityHandler = nil
        let tail = pipe.fileHandleForReading.readDataToEndOfFile()
        if !tail.isEmpty {
            lineBuffer.append(tail, onLine: onLine)
        }
        lineBuffer.flush(onLine: onLine)

        lock.withLock { currentProcess = nil }
        return (process.terminationStatus == 0, process.terminationStatus)
    }
}
