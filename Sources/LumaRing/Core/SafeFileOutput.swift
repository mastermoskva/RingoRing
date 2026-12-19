import AppKit
import Foundation

enum SafeFileOutput {
    private static let formatterLock = NSLock()
    private static let sharedByteFormatter: ByteCountFormatter = {
        let f = ByteCountFormatter()
        f.allowedUnits = [.useBytes, .useKB, .useMB, .useGB]
        f.countStyle = .file
        return f
    }()

    static func uniqueURL(near sourceURL: URL, suffix: String = "", newExtension: String? = nil) -> URL {
        let fm = FileManager.default
        var dir = sourceURL.deletingLastPathComponent()
        if !fm.isWritableFile(atPath: dir.path) {
            dir = fm.urls(for: .desktopDirectory, in: .userDomainMask).first ?? URL(fileURLWithPath: NSTemporaryDirectory())
        }

        let baseName = sourceURL.deletingPathExtension().lastPathComponent
        let ext = newExtension ?? sourceURL.pathExtension
        let cleanSuffix = suffix.isEmpty ? "" : "_\(suffix)"

        func makeURL(counter: Int?) -> URL {
            let numPart = counter.map { " \($0)" } ?? ""
            let fileName = ext.isEmpty ? "\(baseName)\(cleanSuffix)\(numPart)" : "\(baseName)\(cleanSuffix)\(numPart).\(ext)"
            return dir.appendingPathComponent(fileName)
        }

        var candidate = makeURL(counter: nil)
        if !fm.fileExists(atPath: candidate.path) && candidate != sourceURL {
            return candidate
        }
        var n = 2
        while true {
            candidate = makeURL(counter: n)
            if !fm.fileExists(atPath: candidate.path) {
                return candidate
            }
            n += 1
        }
    }

    static func uniqueURL(in directory: URL, fileName: String) -> URL {
        let fm = FileManager.default
        let raw = directory.appendingPathComponent(fileName)
        if !fm.fileExists(atPath: raw.path) {
            return raw
        }
        let base = raw.deletingPathExtension().lastPathComponent
        let ext = raw.pathExtension
        var n = 2
        while true {
            let name = ext.isEmpty ? "\(base) \(n)" : "\(base) \(n).\(ext)"
            let cand = directory.appendingPathComponent(name)
            if !fm.fileExists(atPath: cand.path) {
                return cand
            }
            n += 1
        }
    }

    static func formattedByteCount(_ bytes: Int64) -> String {
        formatterLock.lock()
        defer { formatterLock.unlock() }
        return sharedByteFormatter.string(fromByteCount: max(0, bytes))
    }

    static func fileSize(at url: URL) -> Int64 {
        let fm = FileManager.default
        var isDir: ObjCBool = false
        guard fm.fileExists(atPath: url.path, isDirectory: &isDir) else { return 0 }
        if isDir.boolValue {
            return directorySize(at: url)
        }
        if let attrs = try? fm.attributesOfItem(atPath: url.path), let num = attrs[.size] as? NSNumber {
            return num.int64Value
        }
        return 0
    }

    static func directorySize(at url: URL) -> Int64 {
        let fm = FileManager.default
        guard let enumerator = fm.enumerator(
            at: url,
            includingPropertiesForKeys: [.fileSizeKey, .isRegularFileKey],
            options: [.skipsHiddenFiles]
        ) else { return 0 }
        var total: Int64 = 0
        for case let fileURL as URL in enumerator {
            if let values = try? fileURL.resourceValues(forKeys: [.fileSizeKey, .isRegularFileKey]),
               values.isRegularFile == true,
               let size = values.fileSize {
                total += Int64(size)
            }
        }
        return total
    }

    static func summaryForFiles(_ urls: [URL]) -> (title: String, subtitle: String) {
        if urls.isEmpty {
            return ("Быстрые", "⌥ ⌘")
        }
        if urls.count == 1, let u = urls.first {
            let size = formattedByteCount(fileSize(at: u))
            return (u.lastPathComponent, size)
        }
        let total = urls.reduce(Int64(0)) { $0 + fileSize(at: $1) }
        return ("\(urls.count) ф.", formattedByteCount(total))
    }

    /// Instant non-blocking summary for opening the ring with zero main-thread directory traversal.
    static func fastSummaryForFiles(_ urls: [URL]) -> (title: String, subtitle: String, needsAsyncSize: Bool) {
        if urls.isEmpty {
            return ("Быстрые", "⌥ ⌘", false)
        }
        if urls.count == 1, let u = urls.first {
            let vals = try? u.resourceValues(forKeys: [.isDirectoryKey, .isPackageKey, .fileSizeKey])
            let isDir = vals?.isDirectory ?? false
            let isPkg = vals?.isPackage ?? (u.pathExtension.lowercased() == "app")
            if isDir || isPkg {
                return (u.lastPathComponent, isPkg ? "Приложение" : "Папка", true)
            }
            let sz = Int64(vals?.fileSize ?? 0)
            return (u.lastPathComponent, formattedByteCount(sz), false)
        }
        if urls.count <= 20 {
            var total: Int64 = 0
            for u in urls {
                let vals = try? u.resourceValues(forKeys: [.isDirectoryKey, .isPackageKey, .fileSizeKey])
                if (vals?.isDirectory ?? false) || (vals?.isPackage ?? false) {
                    return ("\(urls.count) ф.", "Подсчёт...", true)
                }
                total += Int64(vals?.fileSize ?? 0)
            }
            return ("\(urls.count) ф.", formattedByteCount(total), false)
        }
        return ("\(urls.count) ф.", "Подсчёт...", true)
    }

    static func computeTotalSizeAsync(_ urls: [URL]) async -> Int64 {
        await Task.detached(priority: .utility) {
            var total: Int64 = 0
            for u in urls {
                if Task.isCancelled { return total }
                total += fileSize(at: u)
            }
            return total
        }.value
    }

    @discardableResult
    static func runAppleScript(_ source: String) -> String? {
        var error: NSDictionary?
        guard let script = NSAppleScript(source: source) else { return nil }
        let result = script.executeAndReturnError(&error)
        if error != nil { return nil }
        return result.stringValue
    }

    /// Thread-safe non-blocking AppleScript runner using `/usr/bin/osascript`.
    static func runAppleScriptAsync(_ source: String, timeoutSeconds: Double = 2.0) async -> String? {
        let res = await runProcessAsync(
            executable: "/usr/bin/osascript",
            arguments: ["-e", source],
            timeoutSeconds: timeoutSeconds
        )
        guard res.status == 0 else { return nil }
        return res.stdout.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    static func frontmostFinderSelection() -> [URL] {
        guard NSWorkspace.shared.frontmostApplication?.bundleIdentifier == "com.apple.finder" else {
            return []
        }
        let script = """
        tell application "Finder"
            set sel to selection
            set outPaths to ""
            repeat with itemRef in sel
                set outPaths to outPaths & (POSIX path of (itemRef as alias)) & linefeed
            end repeat
            return outPaths
        end tell
        """
        guard let output = runAppleScript(script), !output.isEmpty else { return [] }
        return output
            .components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
            .map { URL(fileURLWithPath: $0) }
    }

    static func frontmostFinderSelectionAsync() async -> [URL] {
        let isFinder = await MainActor.run {
            NSWorkspace.shared.frontmostApplication?.bundleIdentifier == "com.apple.finder"
        }
        guard isFinder else { return [] }
        let script = """
        tell application "Finder"
            set sel to selection
            set outPaths to ""
            repeat with itemRef in sel
                set outPaths to outPaths & (POSIX path of (itemRef as alias)) & linefeed
            end repeat
            return outPaths
        end tell
        """
        guard let output = await runAppleScriptAsync(script, timeoutSeconds: 0.7), !output.isEmpty else {
            return []
        }
        return output
            .components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
            .map { URL(fileURLWithPath: $0) }
    }

    static func frontmostFinderFolder() -> URL? {
        let script = """
        tell application "Finder"
            if (count of Finder windows) > 0 then
                return POSIX path of (target of front Finder window as alias)
            else
                return POSIX path of (path to downloads folder)
            end if
        end tell
        """
        if let path = runAppleScript(script)?.trimmingCharacters(in: .whitespacesAndNewlines), !path.isEmpty {
            return URL(fileURLWithPath: path)
        }
        return FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask).first
    }

    static func frontmostFinderFolderAsync() async -> URL? {
        let script = """
        tell application "Finder"
            if (count of Finder windows) > 0 then
                return POSIX path of (target of front Finder window as alias)
            else
                return POSIX path of (path to downloads folder)
            end if
        end tell
        """
        if let path = await runAppleScriptAsync(script, timeoutSeconds: 1.5), !path.isEmpty {
            return URL(fileURLWithPath: path)
        }
        return FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask).first
    }

    static func ffmpegPath() -> String? {
        let candidates = ["/opt/homebrew/bin/ffmpeg", "/usr/local/bin/ffmpeg", "/usr/bin/ffmpeg"]
        for path in candidates where FileManager.default.isExecutableFile(atPath: path) {
            return path
        }
        return nil
    }

    static func appSupportDirectory() -> URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        let dir = base.appendingPathComponent("RingoRing", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    /// Drains stdout & stderr concurrently BEFORE waitUntilExit() to prevent 64KB POSIX pipe deadlocks.
    @discardableResult
    static func runProcess(
        executable: String,
        arguments: [String],
        timeoutSeconds: Double? = nil
    ) -> (status: Int32, stdout: String, stderr: String) {
        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: executable)
        proc.arguments = arguments
        let outPipe = Pipe()
        let errPipe = Pipe()
        proc.standardOutput = outPipe
        proc.standardError = errPipe

        do {
            try proc.run()
        } catch {
            return (-1, "", error.localizedDescription)
        }

        var timeoutWorkItem: DispatchWorkItem?
        if let timeout = timeoutSeconds, timeout > 0 {
            let item = DispatchWorkItem {
                if proc.isRunning {
                    proc.terminate()
                }
            }
            timeoutWorkItem = item
            DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + timeout, execute: item)
        }

        let group = DispatchGroup()
        var outData = Data()
        var errData = Data()

        group.enter()
        DispatchQueue.global(qos: .userInitiated).async {
            outData = outPipe.fileHandleForReading.readDataToEndOfFile()
            group.leave()
        }

        group.enter()
        DispatchQueue.global(qos: .userInitiated).async {
            errData = errPipe.fileHandleForReading.readDataToEndOfFile()
            group.leave()
        }

        proc.waitUntilExit()
        timeoutWorkItem?.cancel()
        group.wait()

        let out = String(data: outData, encoding: .utf8) ?? ""
        let err = String(data: errData, encoding: .utf8) ?? ""
        return (proc.terminationStatus, out, err)
    }

    static func runProcessAsync(
        executable: String,
        arguments: [String],
        timeoutSeconds: Double? = nil
    ) async -> (status: Int32, stdout: String, stderr: String) {
        await Task.detached(priority: .userInitiated) {
            runProcess(executable: executable, arguments: arguments, timeoutSeconds: timeoutSeconds)
        }.value
    }
}
