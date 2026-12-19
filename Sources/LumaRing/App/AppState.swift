import AppKit
import Foundation
import ServiceManagement
import SwiftUI

@MainActor
final class AppState: ObservableObject {
    static let shared = AppState()

    @Published var ringStyle: RingStyle {
        didSet { UserDefaults.standard.set(ringStyle.rawValue, forKey: Keys.ringStyle) }
    }
    @Published var ringMaterial: RingMaterial {
        didSet { UserDefaults.standard.set(ringMaterial.rawValue, forKey: Keys.ringMaterial) }
    }
    @Published var accentPreset: RingAccentPreset {
        didSet { UserDefaults.standard.set(accentPreset.rawValue, forKey: Keys.accentPreset) }
    }
    @Published var customAccentHex: String {
        didSet { UserDefaults.standard.set(customAccentHex, forKey: Keys.customAccentHex) }
    }
    @Published var hoverSound: HoverSoundOption {
        didSet { UserDefaults.standard.set(hoverSound.rawValue, forKey: Keys.hoverSound) }
    }
    @Published var triggerMode: TriggerMode {
        didSet { UserDefaults.standard.set(triggerMode.rawValue, forKey: Keys.triggerMode) }
    }
    @Published var launchAtLogin: Bool {
        didSet {
            UserDefaults.standard.set(launchAtLogin, forKey: Keys.launchAtLogin)
            applyLaunchAtLogin(launchAtLogin)
        }
    }
    @Published var hasCompletedOnboarding: Bool {
        didSet { UserDefaults.standard.set(hasCompletedOnboarding, forKey: Keys.onboarding) }
    }
    @Published var showOuterLabels: Bool {
        didSet { UserDefaults.standard.set(showOuterLabels, forKey: Keys.outerLabels) }
    }
    @Published var customRings: [RingCategory: [RingSlice]] {
        didSet { saveCustomRings() }
    }

    // Live status indicators
    @Published var isFocusActive: Bool = false
    @Published var isAwakeActive: Bool = false
    @Published var awakeStatusText: String = ""
    @Published var isCleanKeyboardActive: Bool = false
    @Published var isMusicPlayerVisible: Bool = false

    var accentColor: Color {
        if accentPreset == .custom {
            return Color(hex: customAccentHex)
        }
        return accentPreset.color
    }

    private enum Keys {
        static let ringStyle = "luma.ringStyle"
        static let ringMaterial = "luma.ringMaterial"
        static let accentPreset = "luma.accentPreset"
        static let customAccentHex = "luma.customAccentHex"
        static let hoverSound = "luma.hoverSound"
        static let triggerMode = "luma.triggerMode"
        static let launchAtLogin = "luma.launchAtLogin"
        static let onboarding = "luma.hasCompletedOnboarding"
        static let outerLabels = "luma.showOuterLabels"
        static let customRings = "ringoring.customRings.v2.ru"
    }

    private init() {
        let ud = UserDefaults.standard
        self.ringStyle = RingStyle(rawValue: ud.string(forKey: Keys.ringStyle) ?? "") ?? .ring
        self.ringMaterial = RingMaterial(rawValue: ud.string(forKey: Keys.ringMaterial) ?? "") ?? .frosted
        self.accentPreset = RingAccentPreset(rawValue: ud.string(forKey: Keys.accentPreset) ?? "") ?? .amber
        self.customAccentHex = ud.string(forKey: Keys.customAccentHex) ?? "#9EF038"
        self.hoverSound = HoverSoundOption(rawValue: ud.string(forKey: Keys.hoverSound) ?? "") ?? .crisp
        self.triggerMode = TriggerMode(rawValue: ud.string(forKey: Keys.triggerMode) ?? "") ?? .hold
        self.launchAtLogin = ud.bool(forKey: Keys.launchAtLogin)
        self.hasCompletedOnboarding = ud.bool(forKey: Keys.onboarding)
        self.showOuterLabels = ud.object(forKey: Keys.outerLabels) == nil ? false : ud.bool(forKey: Keys.outerLabels)
        self.customRings = Self.loadCustomRings()
    }

    func slices(for category: RingCategory, urls: [URL] = []) -> [RingSlice] {
        let base = customRings[category] ?? DefaultRings.defaultSlices(for: category)
        return DefaultRings.contextualSlices(base: base, category: category, urls: urls)
    }

    func updateSlice(category: RingCategory, index: Int, newSlice: RingSlice) {
        var list = customRings[category] ?? DefaultRings.defaultSlices(for: category)
        guard index >= 0 && index < list.count else { return }
        list[index] = newSlice
        customRings[category] = list
    }

    func resetRing(_ category: RingCategory) {
        customRings[category] = DefaultRings.defaultSlices(for: category)
    }

    func resetAllRings() {
        var map: [RingCategory: [RingSlice]] = [:]
        for cat in RingCategory.allCases {
            map[cat] = DefaultRings.defaultSlices(for: cat)
        }
        customRings = map
    }

    private func saveCustomRings() {
        var raw: [String: [RingSlice]] = [:]
        for (k, v) in customRings {
            raw[k.rawValue] = v
        }
        if let data = try? JSONEncoder().encode(raw) {
            UserDefaults.standard.set(data, forKey: Keys.customRings)
        }
    }

    private static func loadCustomRings() -> [RingCategory: [RingSlice]] {
        if let data = UserDefaults.standard.data(forKey: Keys.customRings),
           let decoded = try? JSONDecoder().decode([String: [RingSlice]].self, from: data) {
            var map: [RingCategory: [RingSlice]] = [:]
            for cat in RingCategory.allCases {
                map[cat] = decoded[cat.rawValue] ?? DefaultRings.defaultSlices(for: cat)
            }
            return map
        }
        var map: [RingCategory: [RingSlice]] = [:]
        for cat in RingCategory.allCases {
            map[cat] = DefaultRings.defaultSlices(for: cat)
        }
        return map
    }

    private func applyLaunchAtLogin(_ enabled: Bool) {
        if Bundle.main.bundleURL.pathExtension == "app" {
            if enabled {
                try? SMAppService.mainApp.register()
            } else {
                try? SMAppService.mainApp.unregister()
            }
        }
    }
}
