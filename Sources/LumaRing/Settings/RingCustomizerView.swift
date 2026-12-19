import AppKit
import SwiftUI

struct RingCustomizerView: View {
    @ObservedObject var appState: AppState
    var useOfflineMaterialFallback: Bool = false

    enum SourceTab: String, CaseIterable, Identifiable {
        case tools = "Инструменты"
        case apps = "Приложения"
        case keys = "Клавиши"
        case shortcuts = "Команды"
        case folders = "Папки"
        case websites = "Сайты"

        var id: String { rawValue }
    }

    @State private var selectedCategory: RingCategory = .starter
    @State private var selectedSlotIndex: Int = 0
    @State private var sourceTab: SourceTab = .tools
    @State private var searchText: String = ""
    @State private var installedApps: [(name: String, path: String)] = []
    @State private var shortcutsList: [String] = []
    @State private var websiteName: String = "x.com"
    @State private var websiteURL: String = "https://x.com"
    @State private var keyComboTitle: String = "Screenshot"
    @State private var keyComboDisplay: String = "⇧⌘4"
    @State private var keyComboCode: UInt16 = 21

    private var slices: [RingSlice] {
        appState.slices(for: selectedCategory)
    }

    private var selectedSlice: RingSlice? {
        guard selectedSlotIndex >= 0 && selectedSlotIndex < slices.count else { return nil }
        return slices[selectedSlotIndex]
    }

    var body: some View {
        HStack(spacing: 0) {
            // Left: live interactive ring preview + bottom category & color pill (1-to-1)
            VStack(spacing: 14) {
                Spacer()

                Text("Нажмите на любой сектор, чтобы изменить его")
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)

                RingOverlayView(
                    slices: slices,
                    hoveredIndex: selectedSlotIndex,
                    style: appState.ringStyle,
                    material: appState.ringMaterial,
                    accentColor: appState.accentColor,
                    centerTitle: selectedCategory.displayName,
                    centerSubtitle: selectedCategory.triggerHint,
                    isSubring: false,
                    isStarter: selectedCategory == .starter,
                    showOuterLabels: true,
                    useOfflineMaterialFallback: useOfflineMaterialFallback,
                    onSelectSlice: { idx in
                        selectedSlotIndex = idx
                        SoundEngine.shared.playHover(appState.hoverSound)
                    }
                )

                Spacer()

                // Bottom ring switcher & quick accent circles pill (1-to-1 with real Luma Ring screenshot)
                HStack(spacing: 10) {
                    HStack(spacing: 4) {
                        ForEach(RingCategory.allCases) { cat in
                            Button {
                                selectedCategory = cat
                                selectedSlotIndex = 0
                            } label: {
                                Text(cat.shortTabName)
                                    .font(.system(size: 11.5, weight: selectedCategory == cat ? .semibold : .regular))
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 5)
                                    .background(Capsule().fill(selectedCategory == cat ? Color.white.opacity(0.18) : Color.clear))
                                    .foregroundStyle(selectedCategory == cat ? .white : .white.opacity(0.65))
                            }
                            .buttonStyle(.plain)
                        }
                    }

                    Divider().frame(height: 16).background(Color.white.opacity(0.2))

                    HStack(spacing: 6) {
                        ForEach([RingAccentPreset.white, .champagne, .amber, .ice]) { preset in
                            Circle()
                                .fill(preset.color)
                                .frame(width: 14, height: 14)
                                .overlay(Circle().stroke(Color.white, lineWidth: appState.accentPreset == preset ? 2 : 0))
                                .onTapGesture { appState.accentPreset = preset }
                        }
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .background(Capsule().fill(Color(red: 0.11, green: 0.11, blue: 0.13).opacity(0.95)))
                .padding(.bottom, 16)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color.primary.opacity(0.02))

            Divider()

            // Right: Dark vibrancy "Bubble for <Slot>" inspector panel (1-to-1)
            VStack(spacing: 10) {
                HStack {
                    Text("Сектор «\(selectedSlice?.title ?? "Слот \(selectedSlotIndex + 1)")»")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(.white)
                    Spacer()
                    Button("Сбросить") {
                        appState.resetRing(selectedCategory)
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                }

                // Search bar
                HStack(spacing: 6) {
                    Image(systemName: "magnifyingglass").foregroundStyle(.white.opacity(0.5))
                    TextField("Поиск", text: $searchText)
                        .textFieldStyle(.plain)
                        .foregroundStyle(.white)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 7)
                .background(RoundedRectangle(cornerRadius: 8).fill(Color.white.opacity(0.08)))

                // Source tabs: Tools, Apps, Keys, Shortcuts, Folders, Websites
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 4) {
                        ForEach(SourceTab.allCases) { tab in
                            Button {
                                sourceTab = tab
                            } label: {
                                Text(tab.rawValue)
                                    .font(.system(size: 11.5, weight: sourceTab == tab ? .semibold : .regular))
                                    .padding(.horizontal, 9)
                                    .padding(.vertical, 5)
                                    .background(Capsule().fill(sourceTab == tab ? Color.white.opacity(0.2) : Color.clear))
                                    .foregroundStyle(sourceTab == tab ? .white : .white.opacity(0.65))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }

                // Tab body
                ScrollView {
                    VStack(alignment: .leading, spacing: 8) {
                        switch sourceTab {
                        case .tools:
                            toolsListBody
                        case .apps:
                            appsListBody
                        case .keys:
                            keysEditorBody
                        case .shortcuts:
                            shortcutsListBody
                        case .folders:
                            foldersEditorBody
                        case .websites:
                            websitesEditorBody
                        }
                    }
                    .padding(.vertical, 4)
                }
            }
            .padding(14)
            .frame(width: 310)
            .background(Color(red: 0.11, green: 0.11, blue: 0.13))
        }
        .onAppear {
            loadInstalledApps()
            loadShortcuts()
        }
    }

    private var toolsListBody: some View {
        let q = searchText.trimmingCharacters(in: .whitespaces).lowercased()
        return ForEach(ToolGroup.allCases, id: \.self) { group in
            let actions = BuiltInAction.allCases.filter { act in
                act != .back && act.group == group &&
                (q.isEmpty || act.defaultTitle.lowercased().contains(q) || act.descriptionText.lowercased().contains(q))
            }
            if !actions.isEmpty {
                Text(group.rawValue)
                    .font(.system(size: 10.5, weight: .bold))
                    .foregroundStyle(.white.opacity(0.42))
                    .padding(.top, 6)

                ForEach(actions) { act in
                    Button {
                        appState.updateSlice(category: selectedCategory, index: selectedSlotIndex, newSlice: .tool(act))
                    } label: {
                        HStack(spacing: 10) {
                            Image(systemName: act.sfSymbol)
                                .frame(width: 24, height: 24)
                                .background(RoundedRectangle(cornerRadius: 6).fill(Color.white.opacity(0.08)))
                                .foregroundStyle(.white)
                            VStack(alignment: .leading, spacing: 1) {
                                Text(act.defaultTitle)
                                    .font(.system(size: 12.5, weight: .semibold))
                                    .foregroundStyle(.white)
                                Text(act.descriptionText)
                                    .font(.system(size: 10.5))
                                    .foregroundStyle(.white.opacity(0.55))
                                    .lineLimit(1)
                            }
                            Spacer()
                            if selectedSlice?.action == act {
                                Image(systemName: "checkmark.circle.fill").foregroundStyle(appState.accentColor)
                            }
                        }
                        .padding(6)
                        .background(RoundedRectangle(cornerRadius: 8).fill(selectedSlice?.action == act ? Color.white.opacity(0.1) : Color.clear))
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private var appsListBody: some View {
        let q = searchText.trimmingCharacters(in: .whitespaces).lowercased()
        let filtered = installedApps.filter { q.isEmpty || $0.name.lowercased().contains(q) }
        return ForEach(filtered, id: \.path) { app in
            Button {
                appState.updateSlice(category: selectedCategory, index: selectedSlotIndex, newSlice: .app(name: app.name, path: app.path))
            } label: {
                HStack(spacing: 10) {
                    Image(nsImage: NSWorkspace.shared.icon(forFile: app.path))
                        .resizable().frame(width: 22, height: 22)
                    Text(app.name)
                        .font(.system(size: 12.5, weight: .medium))
                        .foregroundStyle(.white)
                    Spacer()
                }
                .padding(6)
                .background(RoundedRectangle(cornerRadius: 8).fill(Color.white.opacity(0.04)))
            }
            .buttonStyle(.plain)
        }
    }

    private var keysEditorBody: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Назначьте сочетание клавиш для этого сектора")
                .font(.caption).foregroundStyle(.white.opacity(0.65))
            TextField("Название", text: $keyComboTitle).textFieldStyle(.roundedBorder)
            HStack(spacing: 6) {
                ForEach([("⇧⌘4", UInt16(21), UInt64(CGEventFlags.maskCommand.rawValue | CGEventFlags.maskShift.rawValue)),
                         ("⌘C", UInt16(8), UInt64(CGEventFlags.maskCommand.rawValue)),
                         ("⌘V", UInt16(9), UInt64(CGEventFlags.maskCommand.rawValue)),
                         ("⌘Space", UInt16(49), UInt64(CGEventFlags.maskCommand.rawValue))], id: \.0) { label, code, mods in
                    Button(label) {
                        let combo = KeyComboPayload(keyCode: code, modifiers: mods, displayString: label)
                        appState.updateSlice(category: selectedCategory, index: selectedSlotIndex, newSlice: .keyCombo(combo, title: keyComboTitle.isEmpty ? label : keyComboTitle))
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                }
            }
        }
        .padding(.top, 8)
    }

    private var shortcutsListBody: some View {
        VStack(alignment: .leading, spacing: 6) {
            if shortcutsList.isEmpty {
                Text("Быстрые команды Apple не найдены или загружаются...").font(.caption).foregroundStyle(.white.opacity(0.6))
            } else {
                ForEach(shortcutsList, id: \.self) { name in
                    Button {
                        appState.updateSlice(category: selectedCategory, index: selectedSlotIndex, newSlice: .shortcut(name: name))
                    } label: {
                        HStack {
                            Image(systemName: "bolt.square.fill").foregroundStyle(.pink)
                            Text(name).foregroundStyle(.white).font(.system(size: 12.5))
                            Spacer()
                        }
                        .padding(6)
                        .background(RoundedRectangle(cornerRadius: 8).fill(Color.white.opacity(0.05)))
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private var foldersEditorBody: some View {
        VStack(alignment: .leading, spacing: 8) {
            let home = FileManager.default.homeDirectoryForCurrentUser
            ForEach(["Desktop", "Documents", "Downloads", "Applications"], id: \.self) { name in
                let path = name == "Applications" ? "/Applications" : home.appendingPathComponent(name).path
                Button {
                    appState.updateSlice(category: selectedCategory, index: selectedSlotIndex, newSlice: .folder(name: name, path: path))
                } label: {
                    HStack {
                        Image(systemName: "folder.fill").foregroundStyle(.blue)
                        Text(name).foregroundStyle(.white)
                        Spacer()
                    }
                    .padding(6)
                    .background(RoundedRectangle(cornerRadius: 8).fill(Color.white.opacity(0.05)))
                }
                .buttonStyle(.plain)
            }
            Button("Выбрать любую папку...") {
                let p = NSOpenPanel()
                p.canChooseDirectories = true
                p.canChooseFiles = false
                if p.runModal() == .OK, let u = p.url {
                    appState.updateSlice(category: selectedCategory, index: selectedSlotIndex, newSlice: .folder(name: u.lastPathComponent, path: u.path))
                }
            }
            .buttonStyle(.borderedProminent)
            .padding(.top, 4)
        }
    }

    private var websitesEditorBody: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Добавьте сайт для быстрого открытия в браузере")
                .font(.caption).foregroundStyle(.white.opacity(0.65))
            TextField("Название (например, x.com)", text: $websiteName).textFieldStyle(.roundedBorder)
            TextField("URL (например, https://x.com)", text: $websiteURL).textFieldStyle(.roundedBorder)
            Button("Назначить сайт") {
                appState.updateSlice(category: selectedCategory, index: selectedSlotIndex, newSlice: .website(title: websiteName, url: websiteURL))
            }
            .buttonStyle(.borderedProminent)
        }
        .padding(.top, 6)
    }

    private func loadInstalledApps() {
        var found: [(String, String)] = []
        for dir in ["/Applications", "/System/Applications"] {
            if let items = try? FileManager.default.contentsOfDirectory(atPath: dir) {
                for item in items where item.hasSuffix(".app") {
                    found.append((item.replacingOccurrences(of: ".app", with: ""), "\(dir)/\(item)"))
                }
            }
        }
        installedApps = found.sorted { $0.0.lowercased() < $1.0.lowercased() }
    }

    private func loadShortcuts() {
        DispatchQueue.global(qos: .utility).async {
            let res = SafeFileOutput.runProcess(executable: "/usr/bin/shortcuts", arguments: ["list"])
            if res.status == 0 {
                let list = res.stdout.components(separatedBy: .newlines).map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
                DispatchQueue.main.async { shortcutsList = list }
            }
        }
    }
}
