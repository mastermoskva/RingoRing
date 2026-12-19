import AppKit
import Foundation

enum ClipboardKind: String, Codable, CaseIterable {
    case text
    case link
    case image
    case file
}

struct ClipboardItem: Identifiable, Codable, Equatable {
    var id: UUID = UUID()
    var kind: ClipboardKind
    var title: String
    var textContent: String?
    var imageFilename: String?
    var filePath: String?
    var sourceAppName: String
    var sourceAppBundleID: String?
    var createdAt: Date = Date()
    var isStarred: Bool = false

    private static let formatterLock = NSLock()
    private static let todayTimeFormatter: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "ru_RU")
        f.timeStyle = .short
        return f
    }()
    private static let weekdayFormatter: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "ru_RU")
        f.dateFormat = "EEEE"
        return f
    }()

    var formattedDate: String {
        Self.formatterLock.lock()
        defer { Self.formatterLock.unlock() }
        if Calendar.current.isDateInToday(createdAt) {
            return Self.todayTimeFormatter.string(from: createdAt)
        }
        return Self.weekdayFormatter.string(from: createdAt).capitalized
    }
}

@MainActor
final class ClipboardManager: ObservableObject {
    static let shared = ClipboardManager()

    @Published var items: [ClipboardItem] = []
    @Published var isPaused: Bool = false
    @Published var pasteQueue: [UUID] = []

    private var lastChangeCount: Int = NSPasteboard.general.changeCount
    private var timer: Timer?
    private var previousApp: NSRunningApplication?
    private var ignoreNextPasteboardChange: Bool = false

    private let storeURL: URL
    private let imagesDir: URL
    private let ioQueue = DispatchQueue(label: "app.ringoring.clipboard.io", qos: .utility)
    private let imageCache = NSCache<NSString, NSImage>()

    init(customDirectory: URL? = nil) {
        let base = customDirectory ?? SafeFileOutput.appSupportDirectory()
        self.storeURL = base.appendingPathComponent("clipboard.json")
        self.imagesDir = base.appendingPathComponent("clipboard_images", isDirectory: true)
        self.imageCache.countLimit = 60
        try? FileManager.default.createDirectory(at: imagesDir, withIntermediateDirectories: true)
        load()
    }

    func startMonitoring() {
        stopMonitoring()
        lastChangeCount = NSPasteboard.general.changeCount
        // Energy-efficient 1.2s timer with 0.5s coalescing tolerance and zero Task allocations when unchanged
        let t = Timer.scheduledTimer(withTimeInterval: 1.2, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.pollPasteboard()
            }
        }
        t.tolerance = 0.5
        timer = t
    }

    func stopMonitoring() {
        timer?.invalidate()
        timer = nil
    }

    func rememberFrontmostApp() {
        if let app = NSWorkspace.shared.frontmostApplication,
           app.bundleIdentifier != Bundle.main.bundleIdentifier {
            previousApp = app
        }
    }

    func addItem(_ item: ClipboardItem) {
        if let existingIdx = items.firstIndex(where: {
            $0.kind == item.kind && $0.textContent == item.textContent && $0.filePath == item.filePath && item.kind != .image
        }) {
            var existing = items.remove(at: existingIdx)
            existing.createdAt = Date()
            items.insert(existing, at: 0)
        } else {
            items.insert(item, at: 0)
        }
        if items.count > 200 {
            let trimmed = Array(items.suffix(from: 200))
            let dir = imagesDir
            ioQueue.async {
                for old in trimmed {
                    if !old.isStarred, let fn = old.imageFilename {
                        try? FileManager.default.removeItem(at: dir.appendingPathComponent(fn))
                    }
                }
            }
            items = Array(items.prefix(200))
        }
        save()
    }

    func toggleStar(_ item: ClipboardItem) {
        if let idx = items.firstIndex(where: { $0.id == item.id }) {
            items[idx].isStarred.toggle()
            save()
        }
    }

    func deleteItem(_ item: ClipboardItem) {
        items.removeAll { $0.id == item.id }
        pasteQueue.removeAll { $0 == item.id }
        if let fn = item.imageFilename {
            imageCache.removeObject(forKey: fn as NSString)
            let url = imagesDir.appendingPathComponent(fn)
            ioQueue.async {
                try? FileManager.default.removeItem(at: url)
            }
        }
        save()
    }

    func clearUnstarred() {
        let removed = items.filter { !$0.isStarred }
        items.removeAll { !$0.isStarred }
        let dir = imagesDir
        for r in removed {
            if let fn = r.imageFilename {
                imageCache.removeObject(forKey: fn as NSString)
            }
        }
        ioQueue.async {
            for r in removed {
                if let fn = r.imageFilename {
                    try? FileManager.default.removeItem(at: dir.appendingPathComponent(fn))
                }
            }
        }
        save()
    }

    func toggleQueue(_ item: ClipboardItem) {
        if let idx = pasteQueue.firstIndex(of: item.id) {
            pasteQueue.remove(at: idx)
        } else {
            pasteQueue.append(item.id)
        }
    }

    func copyToPasteboard(_ item: ClipboardItem) {
        ignoreNextPasteboardChange = true
        let pb = NSPasteboard.general
        pb.clearContents()
        switch item.kind {
        case .text, .link:
            if let t = item.textContent {
                pb.setString(t, forType: .string)
            }
        case .file:
            if let path = item.filePath {
                pb.writeObjects([NSURL(fileURLWithPath: path)])
            }
        case .image:
            if let img = image(for: item) {
                pb.writeObjects([img])
            }
        }
        lastChangeCount = pb.changeCount
    }

    func pasteItem(_ item: ClipboardItem, dismissWindow: (() -> Void)? = nil) {
        copyToPasteboard(item)
        dismissWindow?()
        if let prev = previousApp {
            prev.activate(options: [])
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.14) {
            Self.sendCommandV()
        }
    }

    func pasteNextInQueue(dismissWindow: (() -> Void)? = nil) {
        guard !pasteQueue.isEmpty else { return }
        let nextID = pasteQueue.removeFirst()
        if let item = items.first(where: { $0.id == nextID }) {
            pasteItem(item, dismissWindow: dismissWindow)
        }
    }

    func image(for item: ClipboardItem) -> NSImage? {
        guard let fn = item.imageFilename else { return nil }
        if let cached = imageCache.object(forKey: fn as NSString) {
            return cached
        }
        if let loaded = NSImage(contentsOf: imagesDir.appendingPathComponent(fn)) {
            imageCache.setObject(loaded, forKey: fn as NSString)
            return loaded
        }
        return nil
    }

    func filteredItems(tab: ClipboardFilterTab, query: String) -> [ClipboardItem] {
        items.filter { item in
            let matchesTab: Bool
            switch tab {
            case .all: matchesTab = true
            case .text: matchesTab = item.kind == .text
            case .links: matchesTab = item.kind == .link
            case .images: matchesTab = item.kind == .image
            case .starred: matchesTab = item.isStarred
            }
            guard matchesTab else { return false }
            let q = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            if q.isEmpty { return true }
            return item.title.lowercased().contains(q)
                || (item.textContent?.lowercased().contains(q) ?? false)
                || item.sourceAppName.lowercased().contains(q)
        }
    }

    private func pollPasteboard() {
        let pb = NSPasteboard.general
        let currentCount = pb.changeCount
        guard currentCount != lastChangeCount else { return }
        lastChangeCount = currentCount
        if ignoreNextPasteboardChange {
            ignoreNextPasteboardChange = false
            return
        }
        guard !isPaused else { return }

        let app = NSWorkspace.shared.frontmostApplication
        let appName = app?.localizedName ?? "Mac"
        let bundleID = app?.bundleIdentifier

        // 1. Check file URLs first
        if let urls = pb.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL],
           let first = urls.first {
            let item = ClipboardItem(
                kind: .file,
                title: first.lastPathComponent,
                filePath: first.path,
                sourceAppName: appName,
                sourceAppBundleID: bundleID
            )
            addItem(item)
            return
        }

        // 2. Check images (offload PNG encoding & disk write to background ioQueue!)
        if let rawPNG = pb.data(forType: .png) ?? pb.data(forType: .tiff) {
            let isAlreadyPNG = pb.data(forType: .png) != nil
            let fn = "clip_\(UUID().uuidString).png"
            let targetURL = imagesDir.appendingPathComponent(fn)
            ioQueue.async { [weak self] in
                let pngData: Data?
                var pxW = 0
                var pxH = 0
                if isAlreadyPNG {
                    pngData = rawPNG
                    if let rep = NSBitmapImageRep(data: rawPNG) {
                        pxW = rep.pixelsWide
                        pxH = rep.pixelsHigh
                    }
                } else if let rep = NSBitmapImageRep(data: rawPNG) {
                    pxW = rep.pixelsWide
                    pxH = rep.pixelsHigh
                    pngData = rep.representation(using: .png, properties: [:])
                } else {
                    pngData = nil
                }
                guard let png = pngData else { return }
                try? png.write(to: targetURL, options: .atomic)
                let cachedImg = NSImage(data: png)
                let title = (pxW > 0 && pxH > 0) ? "Изображение (\(pxW)×\(pxH))" : "Изображение"
                Task { @MainActor [weak self] in
                    guard let self else { return }
                    if let cachedImg {
                        self.imageCache.setObject(cachedImg, forKey: fn as NSString)
                    }
                    let item = ClipboardItem(
                        kind: .image,
                        title: title,
                        imageFilename: fn,
                        sourceAppName: appName,
                        sourceAppBundleID: bundleID
                    )
                    self.addItem(item)
                }
            }
            return
        }

        // 3. Check text / link
        if let str = pb.string(forType: .string)?.trimmingCharacters(in: .newlines), !str.isEmpty {
            let isLink = str.hasPrefix("http://") || str.hasPrefix("https://")
            let firstLine = str.components(separatedBy: .newlines).first ?? str
            let item = ClipboardItem(
                kind: isLink ? .link : .text,
                title: String(firstLine.prefix(80)),
                textContent: str,
                sourceAppName: appName,
                sourceAppBundleID: bundleID
            )
            addItem(item)
        }
    }

    private func save() {
        let snapshot = items
        let url = storeURL
        ioQueue.async {
            if let data = try? JSONEncoder().encode(snapshot) {
                try? data.write(to: url, options: .atomic)
            }
        }
    }

    private func load() {
        if let data = try? Data(contentsOf: storeURL),
           let decoded = try? JSONDecoder().decode([ClipboardItem].self, from: data) {
            items = decoded
        }
    }

    static func sendCommandV() {
        let src = CGEventSource(stateID: .hidSystemState)
        let vKey: CGKeyCode = 9
        let down = CGEvent(keyboardEventSource: src, virtualKey: vKey, keyDown: true)
        down?.flags = .maskCommand
        let up = CGEvent(keyboardEventSource: src, virtualKey: vKey, keyDown: false)
        up?.flags = .maskCommand
        down?.post(tap: .cghidEventTap)
        up?.post(tap: .cghidEventTap)
    }
}

enum ClipboardFilterTab: String, CaseIterable, Identifiable {
    case all = "Все"
    case text = "Текст"
    case links = "Ссылки"
    case images = "Фото"
    case starred = "Избранное"

    var id: String { rawValue }
}
