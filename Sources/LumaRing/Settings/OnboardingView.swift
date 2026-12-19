import AppKit
import SwiftUI

struct OnboardingView: View {
    @ObservedObject var appState: AppState
    @ObservedObject var permissions = PermissionsManager.shared
    var onFinish: () -> Void

    @State private var step: Int = 0
    @State private var hoverIdx: Int? = 0

    private let stepTitles = [
        "Добро пожаловать в RingoRing",
        "Настрой стиль под себя",
        "Настрой первый сектор",
        "Всё готово"
    ]

    var body: some View {
        VStack(spacing: 18) {
            // Top dark onboarding pill bar (1-to-1 with real Luma Ring onboarding)
            HStack {
                Button {
                    if step > 0 { step -= 1 }
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "chevron.left")
                        Text("Назад")
                    }
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(step > 0 ? .white : .white.opacity(0.35))
                }
                .buttonStyle(.plain)
                .disabled(step == 0)

                Spacer()

                Text(stepTitles[step])
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.white)

                Spacer()

                HStack(spacing: 10) {
                    Button("Пропустить") {
                        appState.hasCompletedOnboarding = true
                        onFinish()
                    }
                    .buttonStyle(.plain)
                    .font(.system(size: 12))
                    .foregroundStyle(.white.opacity(0.65))

                    Button(step == 3 ? "Готово" : "Далее") {
                        if step < 3 {
                            step += 1
                        } else {
                            appState.hasCompletedOnboarding = true
                            onFinish()
                        }
                    }
                    .buttonStyle(.plain)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.black)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 5)
                    .background(Capsule().fill(.white))
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .background(Capsule().fill(Color(red: 0.09, green: 0.09, blue: 0.11)))
            .padding(.horizontal, 24)
            .padding(.top, 16)

            // Step content
            Group {
                switch step {
                case 0:
                    welcomeStep
                case 1:
                    stylePickerStep
                case 2:
                    RingCustomizerView(appState: appState)
                        .frame(height: 430)
                        .clipShape(RoundedRectangle(cornerRadius: 16))
                default:
                    readyStep
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .padding(.horizontal, 24)
            .padding(.bottom, 20)
        }
        .frame(width: 780, height: 560)
    }

    private var welcomeStep: some View {
        VStack(spacing: 16) {
            Spacer()
            if let url = Bundle.main.url(forResource: "AppMascot", withExtension: "png") ?? Bundle.module.url(forResource: "AppMascot", withExtension: "png"),
               let img = NSImage(contentsOf: url) {
                Image(nsImage: img).resizable().frame(width: 82, height: 82)
            }
            Text("RingoRing для всего на Mac.")
                .font(.system(size: 28, weight: .bold))
            Text("Перетащите файл и нажмите ⌥ Option — или удерживайте ⌥⌘ в любом месте.\nВсе файлы обрабатываются 100% локально на вашем Mac.")
                .multilineTextAlignment(.center)
                .foregroundStyle(.secondary)

            HStack(spacing: 12) {
                if permissions.isAccessibilityGranted {
                    Label("Универсальный доступ выдан", systemImage: "checkmark.circle.fill")
                        .foregroundStyle(.green)
                        .font(.system(size: 13, weight: .semibold))
                } else {
                    Button("Выдать Универсальный доступ") {
                        permissions.requestAccessibility()
                        permissions.openAccessibilitySettings()
                    }
                    .buttonStyle(.borderedProminent)
                }
            }
            .padding(.top, 8)
            Spacer()
        }
    }

    private var stylePickerStep: some View {
        VStack(spacing: 16) {
            RingOverlayView(
                slices: appState.slices(for: .starter),
                hoveredIndex: hoverIdx,
                style: appState.ringStyle,
                material: appState.ringMaterial,
                accentColor: appState.accentColor,
                centerTitle: "Быстрые",
                centerSubtitle: "⌥ ⌘",
                isSubring: false,
                isStarter: true,
                useOfflineMaterialFallback: true,
                onSelectSlice: { idx in
                    hoverIdx = idx
                    SoundEngine.shared.playHover(appState.hoverSound)
                }
            )
            .frame(height: 290)

            HStack(spacing: 8) {
                ForEach(RingStyle.allCases) { s in
                    Button(s.displayName) { appState.ringStyle = s }
                        .buttonStyle(.bordered)
                        .tint(appState.ringStyle == s ? .accentColor : .secondary)
                }
            }

            HStack(spacing: 14) {
                Picker("", selection: $appState.ringMaterial) {
                    ForEach(RingMaterial.allCases) { m in Text(m.displayName).tag(m) }
                }
                .pickerStyle(.segmented)
                .frame(width: 220)

                HStack(spacing: 8) {
                    ForEach([RingAccentPreset.white, .champagne, .amber, .ice]) { p in
                        Circle().fill(p.color).frame(width: 18, height: 18)
                            .overlay(Circle().stroke(Color.primary, lineWidth: appState.accentPreset == p ? 2 : 0.5))
                            .onTapGesture { appState.accentPreset = p }
                    }
                }
            }
        }
    }

    private var readyStep: some View {
        VStack(spacing: 16) {
            Spacer()
            Image(systemName: "sparkles")
                .font(.system(size: 46))
                .foregroundStyle(Color(hex: "#A4F22E"))
            Text("RingoRing живёт в строке меню")
                .font(.system(size: 22, weight: .bold))
            VStack(alignment: .leading, spacing: 8) {
                Label("Перетащите фото, PDF, видео, аудио или приложение + ⌥ Option", systemImage: "hand.draw")
                Label("Удерживайте ⌥ + ⌘ в любом месте для быстрых инструментов", systemImage: "command")
                Label("Или нажмите ⌃ + ⌥ + Пробел в любой момент", systemImage: "keyboard")
            }
            .font(.system(size: 13.5))
            .padding(16)
            .background(RoundedRectangle(cornerRadius: 14).fill(Color.primary.opacity(0.05)))
            Spacer()
        }
    }
}
