import AppKit
import CryptoKit
import Foundation
import UniformTypeIdentifiers

struct FileInfoDetails {
    let url: URL
    let name: String
    let sizeBytes: Int64
    let kindDescription: String
    let createdAt: Date?
    let modifiedAt: Date?
    let permissionsOctal: String
    let sha256: String
}

struct OrganizeGroup: Identifiable {
    let id = UUID()
    let folderName: String
    let sfSymbol: String
    let files: [URL]
}

struct OrganizePlan {
    let rootFolder: URL
    let groups: [OrganizeGroup]
    var totalFiles: Int { groups.reduce(0) { $0 + $1.files.count } }
}

struct AppLeftoverItem: Identifiable, Equatable {
    let id = UUID()
    let url: URL
    let category: String
    let sizeBytes: Int64
}

struct AppUninstallPlan {
    let appURL: URL
    let appName: String
    let bundleID: String
    let appSizeBytes: Int64
    let leftovers: [AppLeftoverItem]

    var totalSizeBytes: Int64 {
        appSizeBytes + leftovers.reduce(0) { $0 + $1.sizeBytes }
    }
}

enum FileOperations {
    static func moveFiles(_ urls: [URL], to destFolder: URL) throws -> UndoRecord {
        let fm = FileManager.default
        var moves: [FileMoveOperation] = []
        for u in urls {
            let dest = SafeFileOutput.uniqueURL(in: destFolder, fileName: u.lastPathComponent)
            try fm.moveItem(at: u, to: dest)
            moves.append(FileMoveOperation(from: u, to: dest))
        }
        return UndoRecord(
            title: "Перемещено: \(moves.count) эл.",
            detail: "в «\(destFolder.lastPathComponent)»",
            action: .restoreMoves(moves: moves, createdDirectories: [])
        )
    }

    static func copyFiles(_ urls: [URL], to destFolder: URL) throws -> UndoRecord {
        let fm = FileManager.default
        var copied: [URL] = []
        for u in urls {
            let dest = SafeFileOutput.uniqueURL(in: destFolder, fileName: u.lastPathComponent)
            try fm.copyItem(at: u, to: dest)
            copied.append(dest)
        }
        return UndoRecord(
            title: "Скопировано: \(copied.count) эл.",
            detail: "в «\(destFolder.lastPathComponent)»",
            action: .deleteCopied(copied)
        )
    }

    static func renameFile(_ url: URL, newName: String) throws -> UndoRecord {
        let trimmed = newName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            throw NSError(domain: "LumaRing.Files", code: 1, userInfo: [NSLocalizedDescriptionKey: "Name cannot be empty"])
        }
        let dest = url.deletingLastPathComponent().appendingPathComponent(trimmed)
        try FileManager.default.moveItem(at: url, to: dest)
        return UndoRecord(
            title: "Переименовано в \(trimmed)",
            detail: "было: \(url.lastPathComponent)",
            action: .renameBack(from: url, to: dest)
        )
    }

    static func duplicateFiles(_ urls: [URL]) throws -> [URL] {
        let fm = FileManager.default
        var results: [URL] = []
        for u in urls {
            let dest = SafeFileOutput.uniqueURL(near: u, suffix: "copy")
            try fm.copyItem(at: u, to: dest)
            results.append(dest)
        }
        return results
    }

    static func zipFiles(_ urls: [URL]) throws -> URL {
        guard let first = urls.first else {
            throw NSError(domain: "LumaRing.Files", code: 2, userInfo: [NSLocalizedDescriptionKey: "No files selected"])
        }
        let archiveURL = SafeFileOutput.uniqueURL(near: first, suffix: urls.count > 1 ? "archive" : "", newExtension: "zip")
        if urls.count == 1 {
            let res = SafeFileOutput.runProcess(executable: "/usr/bin/ditto", arguments: ["-c", "-k", "--sequesterRsrc", "--keepParent", first.path, archiveURL.path])
            if res.status != 0 {
                throw NSError(domain: "LumaRing.Files", code: 3, userInfo: [NSLocalizedDescriptionKey: res.stderr])
            }
            return archiveURL
        }
        // Multiple files: stage symlinks or zip parent paths
        let tmpStage = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("luma_zip_\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tmpStage, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tmpStage) }
        for u in urls {
            let dst = SafeFileOutput.uniqueURL(in: tmpStage, fileName: u.lastPathComponent)
            try FileManager.default.copyItem(at: u, to: dst)
        }
        let res = SafeFileOutput.runProcess(executable: "/usr/bin/ditto", arguments: ["-c", "-k", "--sequesterRsrc", tmpStage.path, archiveURL.path])
        if res.status != 0 {
            throw NSError(domain: "LumaRing.Files", code: 4, userInfo: [NSLocalizedDescriptionKey: res.stderr])
        }
        return archiveURL
    }

    @MainActor
    static func airDrop(_ urls: [URL]) {
        guard !urls.isEmpty, let service = NSSharingService(named: .sendViaAirDrop) else { return }
        service.perform(withItems: urls)
    }

    static func openInTerminal(_ url: URL) {
        let dir = FileClassifier.isFolder(url) ? url : url.deletingLastPathComponent()
        Task.detached(priority: .userInitiated) {
            _ = SafeFileOutput.runProcess(executable: "/usr/bin/open", arguments: ["-a", "Terminal", dir.path])
        }
    }

    static func copyPath(_ urls: [URL], nameOnly: Bool) {
        let text = urls.map { nameOnly ? $0.lastPathComponent : $0.path }.joined(separator: "\n")
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
    }

    static func fileInfo(_ url: URL) -> FileInfoDetails {
        let fm = FileManager.default
        let attrs = (try? fm.attributesOfItem(atPath: url.path)) ?? [:]
        let size = SafeFileOutput.fileSize(at: url)
        let created = attrs[.creationDate] as? Date
        let modified = attrs[.modificationDate] as? Date
        let posix = (attrs[.posixPermissions] as? NSNumber)?.intValue ?? 0
        let permStr = String(format: "%o", posix)
        let uti = UTType(filenameExtension: url.pathExtension)?.localizedDescription ?? (FileClassifier.isFolder(url) ? "Folder" : "Document")

        var hashStr = "—"
        if !FileClassifier.isFolder(url), size < 150_000_000, let data = try? Data(contentsOf: url) {
            let digest = SHA256.hash(data: data)
            hashStr = digest.map { String(format: "%02x", $0) }.joined()
        }
        return FileInfoDetails(
            url: url,
            name: url.lastPathComponent,
            sizeBytes: size,
            kindDescription: uti,
            createdAt: created,
            modifiedAt: modified,
            permissionsOctal: permStr,
            sha256: hashStr
        )
    }

    // MARK: - Organize Folder

    static func planOrganizeFolder(_ folder: URL) -> OrganizePlan {
        let fm = FileManager.default
        let contents = (try? fm.contentsOfDirectory(at: folder, includingPropertiesForKeys: [.isDirectoryKey, .isHiddenKey], options: [.skipsHiddenFiles])) ?? []

        var buckets: [String: (String, [URL])] = [:]
        for item in contents {
            if FileClassifier.isFolder(item) { continue }
            let (cat, icon) = organizeCategory(for: item)
            var entry = buckets[cat] ?? (icon, [])
            entry.1.append(item)
            buckets[cat] = entry
        }

        let groups = buckets.keys.sorted().compactMap { key -> OrganizeGroup? in
            guard let (icon, files) = buckets[key], !files.isEmpty else { return nil }
            return OrganizeGroup(folderName: key, sfSymbol: icon, files: files.sorted { $0.lastPathComponent < $1.lastPathComponent })
        }
        return OrganizePlan(rootFolder: folder, groups: groups)
    }

    static func executeOrganize(_ plan: OrganizePlan) throws -> UndoRecord {
        let fm = FileManager.default
        var moves: [FileMoveOperation] = []
        var createdDirs: [URL] = []

        for group in plan.groups {
            let subDir = plan.rootFolder.appendingPathComponent(group.folderName, isDirectory: true)
            if !fm.fileExists(atPath: subDir.path) {
                try fm.createDirectory(at: subDir, withIntermediateDirectories: true)
                createdDirs.append(subDir)
            }
            for file in group.files {
                let dest = SafeFileOutput.uniqueURL(in: subDir, fileName: file.lastPathComponent)
                try fm.moveItem(at: file, to: dest)
                moves.append(FileMoveOperation(from: file, to: dest))
            }
        }
        return UndoRecord(
            title: "Разобрано файлов: \(moves.count)",
            detail: "в папке «\(plan.rootFolder.lastPathComponent)»",
            action: .restoreMoves(moves: moves, createdDirectories: createdDirs)
        )
    }

    private static func organizeCategory(for url: URL) -> (String, String) {
        let ext = url.pathExtension.lowercased()
        if ["jpg", "jpeg", "png", "heic", "heif", "webp", "gif", "tiff", "svg", "bmp", "psd"].contains(ext) {
            return ("Images", "photo")
        }
        if ["mp4", "mov", "m4v", "mkv", "avi", "webm"].contains(ext) {
            return ("Videos", "film")
        }
        if ["mp3", "m4a", "wav", "aiff", "flac", "aac", "ogg"].contains(ext) {
            return ("Audio", "waveform")
        }
        if ["pdf", "doc", "docx", "xls", "xlsx", "ppt", "pptx", "pages", "numbers", "key", "txt", "rtf", "md", "csv"].contains(ext) {
            return ("Documents", "doc.text")
        }
        if ["zip", "rar", "7z", "tar", "gz", "tgz", "xz"].contains(ext) {
            return ("Archives", "archivebox")
        }
        if ["dmg", "pkg", "app", "iso"].contains(ext) {
            return ("Installers", "shippingbox")
        }
        if ["swift", "py", "js", "ts", "tsx", "html", "css", "json", "yml", "yaml", "xml", "sh", "c", "cpp", "rs", "go"].contains(ext) {
            return ("Code", "chevron.left.forwardslash.chevron.right")
        }
        return ("Other", "folder")
    }

    // MARK: - App Uninstaller

    static func scanAppLeftovers(appURL: URL) -> AppUninstallPlan {
        let infoPlistURL = appURL.appendingPathComponent("Contents/Info.plist")
        var bundleID = ""
        var appName = appURL.deletingPathExtension().lastPathComponent
        if let dict = NSDictionary(contentsOf: infoPlistURL) {
            if let bid = dict["CFBundleIdentifier"] as? String { bundleID = bid }
            if let name = (dict["CFBundleDisplayName"] as? String) ?? (dict["CFBundleName"] as? String), !name.isEmpty {
                appName = name
            }
        }

        let appSize = SafeFileOutput.fileSize(at: appURL)
        let library = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library")
        let searchDirs: [(String, String)] = [
            ("Application Support", "Application Data"),
            ("Caches", "Caches"),
            ("Preferences", "Settings"),
            ("Containers", "Containers"),
            ("Group Containers", "Group Containers"),
            ("Saved Application State", "Saved State"),
            ("Logs", "Logs"),
            ("WebKit", "Web Data"),
            ("HTTPStorages", "HTTP Storage"),
            ("LaunchAgents", "Launch Agents")
        ]

        let bidLower = bundleID.lowercased()
        let nameLower = appName.lowercased()
        let compactName = nameLower.replacingOccurrences(of: " ", with: "")

        var leftovers: [AppLeftoverItem] = []
        let fm = FileManager.default

        for (sub, category) in searchDirs {
            let dir = library.appendingPathComponent(sub)
            guard let items = try? fm.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles]) else { continue }
            for item in items {
                let itemLower = item.lastPathComponent.lowercased()
                let matchesBID = !bidLower.isEmpty && itemLower.contains(bidLower)
                let matchesName = nameLower.count >= 4 && (itemLower == nameLower || itemLower.hasPrefix(nameLower + ".") || itemLower == compactName || itemLower.hasPrefix(compactName + "."))
                if matchesBID || matchesName {
                    let sz = SafeFileOutput.fileSize(at: item)
                    leftovers.append(AppLeftoverItem(url: item, category: category, sizeBytes: sz))
                }
            }
        }

        leftovers.sort { $0.sizeBytes > $1.sizeBytes }
        return AppUninstallPlan(appURL: appURL, appName: appName, bundleID: bundleID, appSizeBytes: appSize, leftovers: leftovers)
    }

    static func uninstallApp(_ plan: AppUninstallPlan, selectedLeftoverIDs: Set<UUID>) throws -> Int {
        let fm = FileManager.default
        var moved = 0
        if fm.fileExists(atPath: plan.appURL.path) {
            try fm.trashItem(at: plan.appURL, resultingItemURL: nil)
            moved += 1
        }
        for item in plan.leftovers where selectedLeftoverIDs.contains(item.id) {
            if fm.fileExists(atPath: item.url.path) {
                try? fm.trashItem(at: item.url, resultingItemURL: nil)
                moved += 1
            }
        }
        return moved
    }
}
