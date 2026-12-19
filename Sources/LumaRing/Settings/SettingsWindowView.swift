import AppKit
import SwiftUI

struct SettingsWindowView: View {
    @ObservedObject var appState: AppState
    @ObservedObject var permissions = PermissionsManager.shared

    enum SettingsTab: String, CaseIterable, Identifiable {
        case looks = "Оформление"
        case rings = "Кольца"
        case triggers = "Вызов"
        case permissions = "Разрешения"
        case about = "О программе"

        var id: String { rawValue }
        var icon: String {
            switch self {
            case .looks: return "paintbrush"
            case .rings: return "circle.grid.cross"
            case .triggers: return "command"
            case .permissions: return "lock.shield"
            case .about: return "info.circle"
            }
        }
    }

    @State private var activeTab: SettingsTab = .looks
    @State private var previewHover: Int? = 1

    var body: some View {
        NavigationSplitView {
            List(SettingsTab.allCases, selection: $activeTab) { tab in
                Label(tab.rawValue, systemImage: tab.icon)
                    .tag(tab)
            }
            .listStyle(.sidebar)
            .navigationSplitViewColumnWidth(min: 150, ideal: 170, max: 190)
        } detail: {
            switch activeTab {
            case .looks:
                looksTab
            case .rings:
                RingCustomizerView(appState: appState)
            case .triggers:
                triggersTab
            case .permissions:
                permissionsTab
            case .about:
                aboutTab
            }
        }
        .frame(minWidth: 820, minHeight: 580)
        .onAppear { permissions.startPolling() }
        .onDisappear { permissions.stopPolling() }
    }

    // MARK: - Looks Tab (5 Styles, 3 Materials, 4+ Accents, 4 Hover Sounds)

    private var looksTab: some View {
        ScrollView {
            VStack(spacing: 22) {
                // Live interactive ring preview on soft backdrop
                ZStack {
                    RoundedRectangle(cornerRadius: 20)
                        .fill(
                            LinearGradient(
                                colors: [Color(hex: "#F4F5F8"), Color(hex: "#EAECEF")],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                    // Ambient color blobs behind ring (so Clear & Frosted materials visibly shine!)
                    Circle().fill(Color(hex: "#B8FF3B").opacity(0.35)).frame(width: 180, height: 180).blur(radius: 45).offset(x: -90, y: 10)
                    Circle().fill(Color(hex: "#74A7FF").opacity(0.35)).frame(width: 180, height: 180).blur(radius: 45).offset(x: 90, y: 10)

                    RingOverlayView(
                        slices: appState.slices(for: .images),
                        hoveredIndex: previewHover,
                        style: appState.ringStyle,
                        material: appState.ringMaterial,
                        accentColor: appState.accentColor,
                        centerTitle: "photo.heic",
                        centerSubtitle: "2.4 MB",
                        isSubring: false,
                        isStarter: false,
                        showOuterLabels: appState.showOuterLabels,
                        useOfflineMaterialFallback: true,
                        onSelectSlice: { idx in
                            previewHover = idx
                            SoundEngine.shared.playHover(appState.hoverSound)
                        }
                    )
                }
                .frame(height: 320)

                // Five styles
                VStack(alignment: .leading, spacing: 10) {
                    Text("Пять стилей").font(.system(size: 14, weight: .bold))
                    HStack(spacing: 10) {
                        ForEach(RingStyle.allCases) { style in
                            let selected = appState.ringStyle == style
                            Button {
                                appState.ringStyle = style
                                SoundEngine.shared.playHover(appState.hoverSound)
                            } label: {
                                VStack(spacing: 4) {
                                    Text(style.displayName).font(.system(size: 13, weight: .semibold))
                                    Text(style.subtitle).font(.system(size: 10)).foregroundStyle(.secondary).lineLimit(1)
                                }
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 10)
                                .padding(.horizontal, 6)
                                .background(RoundedRectangle(cornerRadius: 12).fill(selected ? Color.accentColor.opacity(0.16) : Color.primary.opacity(0.05)))
                                .overlay(RoundedRectangle(cornerRadius: 12).stroke(selected ? Color.accentColor : Color.clear, lineWidth: 1.5))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }

                // Three materials
                HStack(spacing: 24) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Три материала").font(.system(size: 14, weight: .bold))
                        Picker("", selection: $appState.ringMaterial) {
                            ForEach(RingMaterial.allCases) { m in Text(m.displayName).tag(m) }
                        }
                        .pickerStyle(.segmented)
                        .frame(width: 260)
                    }

                    VStack(alignment: .leading, spacing: 8) {
                        Text("Четыре акцента или любой цвет").font(.system(size: 14, weight: .bold))
                        HStack(spacing: 8) {
                            ForEach([RingAccentPreset.white, .champagne, .amber, .ice]) { preset in
                                let sel = appState.accentPreset == preset
                                Button {
                                    appState.accentPreset = preset
                                } label: {
                                    HStack(spacing: 5) {
                                        Circle().fill(preset.color).frame(width: 11, height: 11)
                                            .overlay(Circle().stroke(Color.primary.opacity(0.2), lineWidth: 0.6))
                                        Text(preset.displayName).font(.system(size: 12, weight: sel ? .semibold : .regular))
                                    }
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 5)
                                    .background(Capsule().fill(sel ? Color.primary.opacity(0.12) : Color.primary.opacity(0.04)))
                                }
                                .buttonStyle(.plain)
                            }
                            ColorPicker("", selection: Binding(
                                get: { appState.accentColor },
                                set: { newColor in
                                    appState.customAccentHex = newColor.toHexString()
                                    appState.accentPreset = .custom
                                }
                            ))
                            .labelsHidden()
                        }
                    }
                }

                // Hover Sound & Outer Labels
                HStack(spacing: 24) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Звук при наведении").font(.system(size: 14, weight: .bold))
                        HStack(spacing: 6) {
                            ForEach(HoverSoundOption.allCases) { opt in
                                Button(opt.displayName) {
                                    appState.hoverSound = opt
                                    SoundEngine.shared.playHover(opt)
                                }
                                .buttonStyle(.bordered)
                                .tint(appState.hoverSound == opt ? .accentColor : .secondary)
                                .controlSize(.small)
                            }
                        }
                    }
                    Spacer()
                    Toggle("Показывать подписи снаружи кольца", isOn: $appState.showOuterLabels)
                        .toggleStyle(.switch)
                }
            }
            .padding(24)
        }
    }

    // MARK: - Triggers Tab

    private var triggersTab: some View {
        Form {
            Section("Как открыть кольцо") {
                LabeledContent("Файловое кольцо (Фото, PDF, Видео, Аудио, Файлы)") {
                    Text("Перетащите файл + нажмите ⌥ Option").fontWeight(.semibold)
                }
                LabeledContent("Стартовое кольцо (быстрые инструменты везде)") {
                    Text("Удерживайте ⌥ Option + ⌘ Command").fontWeight(.semibold)
                }
                LabeledContent("Резервная клавиша (работает без Универсального доступа)") {
                    Text("⌃ Control + ⌥ Option + Пробел").fontWeight(.semibold)
                }
                Picker("Режим взаимодействия", selection: $appState.triggerMode) {
                    ForEach(TriggerMode.allCases) { m in Text(m.displayName).tag(m) }
                }
                .pickerStyle(.segmented)
            }

            Section("Основные") {
                Toggle("Запускать RingoRing при входе в систему", isOn: $appState.launchAtLogin)
            }
        }
        .formStyle(.grouped)
        .padding(16)
    }

    // MARK: - Permissions Tab

    private var permissionsTab: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text("Разрешения").font(.system(size: 20, weight: .bold))
            Text("Все инструменты работают 100% локально на вашем Mac. Запись экрана не запрашивается.")
                .foregroundStyle(.secondary)

            permissionRow(
                title: "Универсальный доступ (Accessibility)",
                detail: "Нужен для жестов Файл + ⌥, ⌥⌘, отслеживания окна в Фокусе, вставки и Чистки клавиатуры.",
                granted: permissions.isAccessibilityGranted,
                actionTitle: "Выдать доступ"
            ) {
                permissions.requestAccessibility()
                permissions.openAccessibilitySettings()
            }

            permissionRow(
                title: "Автоматизация (Apple Events)",
                detail: "Используется для плеера Apple Music и Spotify, тёмной темы, сортировки Finder и скрытия Dock.",
                granted: true,
                actionTitle: "Открыть настройки"
            ) {
                permissions.openAutomationSettings()
            }
            Spacer()
        }
        .padding(24)
    }

    private func permissionRow(title: String, detail: String, granted: Bool, actionTitle: String, action: @escaping () -> Void) -> some View {
        HStack(spacing: 14) {
            Image(systemName: granted ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                .font(.system(size: 24))
                .foregroundStyle(granted ? .green : .orange)
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.system(size: 14, weight: .semibold))
                Text(detail).font(.system(size: 12)).foregroundStyle(.secondary)
            }
            Spacer()
            Button(actionTitle, action: action)
                .buttonStyle(.borderedProminent)
        }
        .padding(14)
        .background(RoundedRectangle(cornerRadius: 12).fill(Color.primary.opacity(0.05)))
    }

    // MARK: - About Tab

    private var aboutTab: some View {
        VStack(spacing: 14) {
            Spacer()
            if let img = mascotImage() {
                Image(nsImage: img).resizable().frame(width: 84, height: 84)
            }
            Text("RingoRing").font(.system(size: 24, weight: .bold))
            Text("Версия 1.0 · Нативная утилита для macOS (Swift / SwiftUI)")
                .font(.system(size: 13)).foregroundStyle(.secondary)
            Text("6 контекстных колец · 5 стилей · 3 материала · 100% локальная обработка на Mac")
                .font(.system(size: 12.5)).foregroundStyle(.secondary)
            Spacer()
        }
        .frame(maxWidth: .infinity)
    }

    private func mascotImage() -> NSImage? {
        if let url = Bundle.main.url(forResource: "AppMascot", withExtension: "png") ?? Bundle.module.url(forResource: "AppMascot", withExtension: "png") {
            return NSImage(contentsOf: url)
        }
        return nil
    }
}
