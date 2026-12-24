import AppKit
import SwiftUI

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var statusItem: NSStatusItem?
    private let ringController = RingPanelController()
    private let triggerManager = GlobalTriggerManager()
    private var settingsWindow: NSWindow?
    private var onboardingWindow: NSWindow?

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)

        setupStatusBar()
        setupConnections()

        ClipboardManager.shared.startMonitoring()
        triggerManager.start()

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { [weak self] in
            self?.ringController.warmUp()
        }

        if CommandLine.arguments.contains("--open-settings") {
            openSettings()
        } else if !AppState.shared.hasCompletedOnboarding {
            openOnboarding()
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        KeepAwakeController.shared.disable()
    }

    private func setupConnections() {
        ringController.onExecuteSlice = { slice, files in
            ActionRouter.shared.execute(slice: slice, files: files)
        }

        triggerManager.isRingCurrentlyVisible = { [weak self] in
            self?.ringController.isVisible ?? false
        }
        triggerManager.hasActiveHover = { [weak self] in
            self?.ringController.hoveredIndex != nil
        }
        triggerManager.onOpenStarterRing = { [weak self] in
            self?.ringController.show(category: .starter, files: [])
        }
        triggerManager.onCloseRing = { [weak self] in
            self?.ringController.hide()
        }
        triggerManager.onOpenFileRing = { [weak self] cat, urls in
            self?.ringController.show(category: cat, files: urls)
        }
        triggerManager.onReleaseTrigger = { [weak self] in
            self?.ringController.commitCurrentHoverIfAny()
        }

        ActionRouter.shared.onOpenSettings = { [weak self] in
            self?.openSettings()
        }
        FloatShelfManager.shared.onOpenInRing = { [weak self] urls in
            let cat = FileClassifier.classify(urls: urls)
            self?.ringController.show(category: cat, files: urls)
        }
    }

    private func setupStatusBar() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        if let btn = item.button {
            btn.image = Self.makeCatRingMenuBarIcon()
            btn.image?.isTemplate = true
            btn.image?.accessibilityDescription = "RingoRing"
        }
        let menu = NSMenu()
        menu.addItem(withTitle: "Открыть стартовое кольцо (⌥⌘)", action: #selector(menuOpenStarter), keyEquivalent: "")

        let previewSub = NSMenu()
        for cat in RingCategory.allCases {
            let mi = NSMenuItem(title: "Кольцо «\(cat.displayName)»", action: #selector(menuPreviewCategory(_:)), keyEquivalent: "")
            mi.representedObject = cat.rawValue
            previewSub.addItem(mi)
        }
        let previewItem = NSMenuItem(title: "Предпросмотр кольца...", action: nil, keyEquivalent: "")
        previewItem.submenu = previewSub
        menu.addItem(previewItem)

        menu.addItem(.separator())
        menu.addItem(withTitle: "История буфера обмена", action: #selector(menuClipboard), keyEquivalent: "")
        menu.addItem(withTitle: "Полка файлов (поверх окон)", action: #selector(menuFloatShelf), keyEquivalent: "")
        menu.addItem(withTitle: "Музыка у края экрана", action: #selector(menuMusic), keyEquivalent: "")
        menu.addItem(withTitle: "Не спать...", action: #selector(menuKeepAwake), keyEquivalent: "")
        menu.addItem(withTitle: "Режим фокуса", action: #selector(menuFocus), keyEquivalent: "")
        menu.addItem(withTitle: "Чистка клавиатуры", action: #selector(menuCleanKeyboard), keyEquivalent: "")
        menu.addItem(withTitle: "Навести порядок в папке...", action: #selector(menuOrganize), keyEquivalent: "")
        menu.addItem(withTitle: "Удалить приложение...", action: #selector(menuUninstall), keyEquivalent: "")

        menu.addItem(.separator())
        menu.addItem(withTitle: "Настройки и стили...", action: #selector(menuSettings), keyEquivalent: ",")
        menu.addItem(withTitle: "Знакомство с RingoRing...", action: #selector(menuOnboarding), keyEquivalent: "")
        menu.addItem(.separator())
        menu.addItem(withTitle: "Выйти из RingoRing", action: #selector(menuQuit), keyEquivalent: "q")

        for m in menu.items { m.target = self }
        for m in previewSub.items { m.target = self }
        item.menu = menu
        statusItem = item
    }

    @objc private func menuOpenStarter() {
        ringController.show(category: .starter, files: [])
    }

    @objc private func menuPreviewCategory(_ sender: NSMenuItem) {
        guard let raw = sender.representedObject as? String, let cat = RingCategory(rawValue: raw) else { return }
        ringController.show(category: cat, files: [])
    }

    @objc private func menuClipboard() { ActionRouter.shared.executeBuiltIn(.clipboard, files: []) }
    @objc private func menuFloatShelf() { FloatShelfManager.shared.showPanel() }
    @objc private func menuMusic() { MusicEdgeController.shared.toggle() }
    @objc private func menuKeepAwake() { ActionRouter.shared.executeBuiltIn(.keepAwake, files: []) }
    @objc private func menuFocus() { FocusModeController.shared.toggle() }
    @objc private func menuCleanKeyboard() { CleanKeyboardController.shared.start() }
    @objc private func menuOrganize() { ActionRouter.shared.executeBuiltIn(.folderOrganize, files: []) }
    @objc private func menuUninstall() { ActionRouter.shared.executeBuiltIn(.appUninstall, files: []) }
    @objc private func menuSettings() { openSettings() }
    @objc private func menuOnboarding() { openOnboarding() }
    @objc private func menuQuit() { NSApp.terminate(nil) }

    func openSettings() {
        if settingsWindow == nil {
            let vc = NSHostingController(rootView: SettingsWindowView(appState: AppState.shared))
            let win = NSWindow(contentViewController: vc)
            win.title = "Настройки RingoRing"
            win.styleMask = [.titled, .closable, .miniaturizable, .resizable]
            win.isReleasedWhenClosed = false
            win.center()
            NotificationCenter.default.addObserver(
                forName: NSWindow.willCloseNotification,
                object: win,
                queue: .main
            ) { _ in
                Task { @MainActor in
                    PermissionsManager.shared.stopPolling()
                }
            }
            settingsWindow = win
        }
        PermissionsManager.shared.startPolling()
        NSApp.activate(ignoringOtherApps: true)
        settingsWindow?.makeKeyAndOrderFront(nil)
    }

    func openOnboarding() {
        if onboardingWindow == nil {
            let vc = NSHostingController(rootView: OnboardingView(appState: AppState.shared) { [weak self] in
                self?.onboardingWindow?.close()
            })
            let win = NSWindow(contentViewController: vc)
            win.title = "Добро пожаловать в RingoRing"
            win.styleMask = [.titled, .closable]
            win.isReleasedWhenClosed = false
            win.center()
            onboardingWindow = win
        }
        NSApp.activate(ignoringOtherApps: true)
        onboardingWindow?.makeKeyAndOrderFront(nil)
    }

    private static func makeCatRingMenuBarIcon() -> NSImage {
        let size = NSSize(width: 18, height: 18)
        let img = NSImage(size: size, flipped: false) { _ in
            guard let ctx = NSGraphicsContext.current?.cgContext else { return false }
            ctx.setAllowsAntialiasing(true)
            let cx: CGFloat = 9.0
            let cy: CGFloat = 8.0
            let outerR: CGFloat = 5.4
            let innerR: CGFloat = 2.9

            let shape = CGMutablePath()
            shape.addEllipse(in: CGRect(x: cx - outerR, y: cy - outerR, width: outerR * 2, height: outerR * 2))

            func addEar(sign: CGFloat) {
                let bOutA: CGFloat = sign < 0 ? (150 * .pi / 180) : (30 * .pi / 180)
                let bInA: CGFloat  = sign < 0 ? (104 * .pi / 180) : (76 * .pi / 180)
                let pOut = CGPoint(x: cx + cos(bOutA) * (outerR * 0.96), y: cy + sin(bOutA) * (outerR * 0.96))
                let pIn  = CGPoint(x: cx + cos(bInA) * (outerR * 0.96), y: cy + sin(bInA) * (outerR * 0.96))
                let tip  = CGPoint(x: cx + sign * (outerR * 0.72), y: cy + outerR * 1.24)
                let cOut1 = CGPoint(x: cx + sign * (outerR * 0.98), y: cy + outerR * 0.80)
                let cOut2 = CGPoint(x: cx + sign * (outerR * 0.90), y: cy + outerR * 1.18)
                let cIn1  = CGPoint(x: cx + sign * (outerR * 0.54), y: cy + outerR * 1.26)
                let cIn2  = CGPoint(x: cx + sign * (outerR * 0.34), y: cy + outerR * 1.04)
                let mid   = CGPoint(x: cx + sign * outerR * 0.42, y: cy + outerR * 0.48)
                let ear = CGMutablePath()
                if sign > 0 {
                    ear.move(to: pOut)
                    ear.addCurve(to: tip, control1: cOut1, control2: cOut2)
                    ear.addCurve(to: pIn, control1: cIn1, control2: cIn2)
                    ear.addLine(to: mid)
                    ear.closeSubpath()
                } else {
                    ear.move(to: pIn)
                    ear.addCurve(to: tip, control1: cIn2, control2: cIn1)
                    ear.addCurve(to: pOut, control1: cOut2, control2: cOut1)
                    ear.addLine(to: mid)
                    ear.closeSubpath()
                }
                shape.addPath(ear)
            }
            addEar(sign: -1)
            addEar(sign: 1)

            ctx.beginTransparencyLayer(auxiliaryInfo: nil)
            ctx.addPath(shape)
            ctx.setFillColor(NSColor.labelColor.cgColor)
            ctx.fillPath()

            ctx.setBlendMode(.clear)
            ctx.fillEllipse(in: CGRect(x: cx - innerR, y: cy - innerR, width: innerR * 2, height: innerR * 2))
            ctx.endTransparencyLayer()
            return true
        }
        img.isTemplate = true
        return img
    }
}

// MARK: - Offline UI Preview Renderer (--render-preview <dir>)

@MainActor
enum UIPreviewRenderer {
    static func renderAll(to outputDir: String) {
        let dirURL = URL(fileURLWithPath: outputDir, isDirectory: true)
        try? FileManager.default.createDirectory(at: dirURL, withIntermediateDirectories: true)

        let imageSlices = DefaultRings.defaultSlices(for: .images)
        let starterSlices = DefaultRings.defaultSlices(for: .starter)

        // 1. Five styles grid (1-to-1 with lumaring.app Looks section)
        let stylesGrid = VStack(spacing: 24) {
            HStack(spacing: 24) {
                ForEach([RingStyle.ring, .solar, .glass]) { style in
                    VStack(spacing: 8) {
                        RingOverlayView(
                            slices: imageSlices,
                            hoveredIndex: 1,
                            style: style,
                            material: .solid,
                            accentColor: RingAccentPreset.amber.color,
                            centerTitle: "photo.heic",
                            centerSubtitle: "2.4 MB",
                            isSubring: false,
                            isStarter: false,
                            useOfflineMaterialFallback: true
                        )
                        Text(style.displayName).font(.system(size: 16, weight: .semibold)).foregroundStyle(.black.opacity(0.75))
                    }
                }
            }
            HStack(spacing: 36) {
                ForEach([RingStyle.liquid, .mono]) { style in
                    VStack(spacing: 8) {
                        RingOverlayView(
                            slices: imageSlices,
                            hoveredIndex: 1,
                            style: style,
                            material: .solid,
                            accentColor: RingAccentPreset.amber.color,
                            centerTitle: "photo.heic",
                            centerSubtitle: "2.4 MB",
                            isSubring: false,
                            isStarter: false,
                            useOfflineMaterialFallback: true
                        )
                        Text(style.displayName).font(.system(size: 16, weight: .semibold)).foregroundStyle(.black.opacity(0.75))
                    }
                }
            }
        }
        .padding(32)
        .background(Color(hex: "#F3F4F8"))
        savePNG(stylesGrid, to: dirURL.appendingPathComponent("styles_grid.png"))

        // 2. Three materials grid
        let materialsGrid = HStack(spacing: 24) {
            ForEach(RingMaterial.allCases) { mat in
                VStack(spacing: 10) {
                    ZStack {
                        Circle().fill(Color(hex: "#B8FF3B").opacity(0.45)).frame(width: 170, height: 170).blur(radius: 40).offset(x: -75)
                        Circle().fill(Color(hex: "#74A7FF").opacity(0.45)).frame(width: 170, height: 170).blur(radius: 40).offset(x: 75)
                        RingOverlayView(
                            slices: imageSlices,
                            hoveredIndex: 1,
                            style: .ring,
                            material: mat,
                            accentColor: RingAccentPreset.amber.color,
                            centerTitle: "photo.heic",
                            centerSubtitle: "2.4 MB",
                            isSubring: false,
                            isStarter: false,
                            useOfflineMaterialFallback: true
                        )
                    }
                    Text(mat.displayName).font(.system(size: 16, weight: .semibold)).foregroundStyle(.black.opacity(0.75))
                }
            }
        }
        .padding(30)
        .background(Color(hex: "#F3F4F8"))
        savePNG(materialsGrid, to: dirURL.appendingPathComponent("materials_grid.png"))

        // 3. Four accents grid (Glass style)
        let accentsGrid = HStack(spacing: 20) {
            ForEach([RingAccentPreset.white, .champagne, .amber, .ice]) { preset in
                VStack(spacing: 8) {
                    RingOverlayView(
                        slices: imageSlices,
                        hoveredIndex: 1,
                        style: .glass,
                        material: .solid,
                        accentColor: preset.color,
                        centerTitle: "photo.heic",
                        centerSubtitle: "2.4 MB",
                        isSubring: false,
                        isStarter: false,
                        useOfflineMaterialFallback: true
                    )
                    Text(preset.displayName).font(.system(size: 15, weight: .semibold)).foregroundStyle(.black.opacity(0.75))
                }
            }
        }
        .padding(24)
        .background(Color(hex: "#F3F4F8"))
        savePNG(accentsGrid, to: dirURL.appendingPathComponent("accents_grid.png"))

        // 4. Starter Ring (Liquid style)
        let starterView = ZStack {
            LinearGradient(colors: [Color(hex: "#DCE9F9"), Color(hex: "#86A85C")], startPoint: .top, endPoint: .bottom)
            RingOverlayView(
                slices: starterSlices,
                hoveredIndex: 0,
                style: .liquid,
                material: .frosted,
                accentColor: RingAccentPreset.ice.color,
                centerTitle: "Быстрые",
                centerSubtitle: "⌥ ⌘",
                isSubring: false,
                isStarter: true,
                useOfflineMaterialFallback: true
            )
        }
        .frame(width: 460, height: 420)
        savePNG(starterView, to: dirURL.appendingPathComponent("starter_ring.png"))

        // 5. Clipboard window preview with sample items (rendered via real AppKit window so ScrollView/TextField/Buttons work natively!)
        let demoClip = ClipboardManager(customDirectory: FileManager.default.temporaryDirectory.appendingPathComponent("luma_demo_clip_\(UUID().uuidString)"))
        demoClip.items = [
            ClipboardItem(kind: .image, title: "горы.jpg", sourceAppName: "Фото", isStarred: true),
            ClipboardItem(kind: .text, title: "Встреча в 16:00, ауд. 2Б", textContent: "Встреча в 16:00, ауд. 2Б", sourceAppName: "Почта", isStarred: false),
            ClipboardItem(kind: .file, title: "договор.pdf", filePath: "/tmp/contract.pdf", sourceAppName: "Finder", isStarred: false),
            ClipboardItem(kind: .link, title: "https://ringoring.app", textContent: "https://ringoring.app", sourceAppName: "Safari", isStarred: true)
        ]
        saveAppKitWindowPNG(
            ClipboardWindowView(manager: demoClip, onClose: {})
                .background(Color(NSColor.windowBackgroundColor))
                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(Color.white.opacity(0.14), lineWidth: 1))
                .padding(14)
                .frame(width: 438, height: 498)
                .background(Color(red: 0.055, green: 0.06, blue: 0.075)),
            size: CGSize(width: 438, height: 498),
            appearance: .darkAqua,
            to: dirURL.appendingPathComponent("clipboard_window.png")
        )

        // 6. Video Compress card preview (rendered via real AppKit window so Pickers/Toggles/Buttons work natively!)
        let demoMeta = VideoMetadata(url: URL(fileURLWithPath: "/tmp/daisies.mov"), width: 3840, height: 2160, duration: 48, fileSize: 1_200_000_000, thumbnail: nil)
        saveAppKitWindowPNG(
            VideoCompressView(url: demoMeta.url, previewMetadata: demoMeta, onClose: {})
                .background(Color(NSColor.windowBackgroundColor))
                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(Color.white.opacity(0.14), lineWidth: 1))
                .padding(14)
                .frame(width: 478, height: 374)
                .background(Color(red: 0.055, green: 0.06, blue: 0.075)),
            size: CGSize(width: 478, height: 374),
            appearance: .darkAqua,
            to: dirURL.appendingPathComponent("video_compress_card.png")
        )

        // 7. Ring Customizer preview (rendered via real AppKit window so TextField/Buttons/Lists work natively!)
        saveAppKitWindowPNG(
            RingCustomizerView(appState: AppState.shared, useOfflineMaterialFallback: true)
                .frame(width: 780, height: 500)
                .background(Color(NSColor.windowBackgroundColor))
                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(Color.white.opacity(0.14), lineWidth: 1))
                .padding(14)
                .background(Color(red: 0.055, green: 0.06, blue: 0.075)),
            size: CGSize(width: 808, height: 528),
            appearance: .darkAqua,
            to: dirURL.appendingPathComponent("customizer_window.png")
        )
    }

    private static func saveAppKitWindowPNG<V: View>(_ view: V, size: CGSize, appearance: NSAppearance.Name, to url: URL) {
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)

        let window = NSWindow(
            contentRect: NSRect(origin: CGPoint(x: -4000, y: -4000), size: size),
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        window.appearance = NSAppearance(named: appearance)
        window.isOpaque = true
        window.backgroundColor = NSColor(red: 0.055, green: 0.06, blue: 0.075, alpha: 1.0)

        let hosting = NSHostingView(rootView: view.environment(\.colorScheme, appearance == .darkAqua ? .dark : .light))
        hosting.frame = NSRect(origin: .zero, size: size)
        hosting.wantsLayer = true
        hosting.appearance = window.appearance
        window.contentView = hosting

        window.orderBack(nil)
        window.layoutIfNeeded()
        hosting.layoutSubtreeIfNeeded()
        RunLoop.main.run(until: Date().addingTimeInterval(0.25))
        hosting.layoutSubtreeIfNeeded()
        hosting.displayIfNeeded()

        let scale = 2
        let pixW = Int(size.width) * scale
        let pixH = Int(size.height) * scale
        if let rep = NSBitmapImageRep(
            bitmapDataPlanes: nil,
            pixelsWide: pixW,
            pixelsHigh: pixH,
            bitsPerSample: 8,
            samplesPerPixel: 4,
            hasAlpha: true,
            isPlanar: false,
            colorSpaceName: .deviceRGB,
            bytesPerRow: 0,
            bitsPerPixel: 0
        ) {
            rep.size = size
            hosting.cacheDisplay(in: hosting.bounds, to: rep)
            if let png = rep.representation(using: .png, properties: [:]) {
                try? png.write(to: url)
            }
        }
        window.orderOut(nil)
    }

    private static func savePNG<V: View>(_ view: V, to url: URL) {
        let renderer = ImageRenderer(content: view)
        renderer.scale = 2.0
        if let cg = renderer.cgImage {
            let rep = NSBitmapImageRep(cgImage: cg)
            if let data = rep.representation(using: .png, properties: [:]) {
                try? data.write(to: url)
            }
        }
    }
}
