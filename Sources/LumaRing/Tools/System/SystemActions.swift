import AppKit
import Foundation

@MainActor
enum SystemActions {
    static func captureAreaToClipboard() {
        Task {
            let res = await SafeFileOutput.runProcessAsync(executable: "/usr/sbin/screencapture", arguments: ["-i", "-c"])
            if res.status == 0 {
                UndoToastController.shared.showMessage(title: "Область скопирована в буфер")
            }
        }
    }

    static func captureAreaToFile() {
        let desktop = FileManager.default.urls(for: .desktopDirectory, in: .userDomainMask).first!
        let ts = ISO8601DateFormatter().string(from: Date()).replacingOccurrences(of: ":", with: "-")
        let out = desktop.appendingPathComponent("Скриншот_\(ts).png")
        Task {
            let res = await SafeFileOutput.runProcessAsync(executable: "/usr/sbin/screencapture", arguments: ["-i", out.path])
            if res.status == 0 && FileManager.default.fileExists(atPath: out.path) {
                UndoToastController.shared.showMessage(title: "Скриншот сохранён", detail: out.lastPathComponent)
            }
        }
    }

    static func recordScreen() {
        // Trigger macOS built-in Screenshot & Record toolbar (⇧⌘5)
        let src = CGEventSource(stateID: .hidSystemState)
        let key5: CGKeyCode = 23
        let down = CGEvent(keyboardEventSource: src, virtualKey: key5, keyDown: true)
        down?.flags = [.maskCommand, .maskShift]
        let up = CGEvent(keyboardEventSource: src, virtualKey: key5, keyDown: false)
        up?.flags = [.maskCommand, .maskShift]
        down?.post(tap: .cghidEventTap)
        up?.post(tap: .cghidEventTap)
    }

    static func pickColor() {
        NSColorSampler().show { color in
            guard let color = color?.usingColorSpace(.sRGB) else { return }
            let r = Int(round(color.redComponent * 255))
            let g = Int(round(color.greenComponent * 255))
            let b = Int(round(color.blueComponent * 255))
            let hex = String(format: "#%02X%02X%02X", r, g, b)
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(hex, forType: .string)
            UndoToastController.shared.showMessage(title: "Цвет скопирован: \(hex)", detail: "rgb(\(r), \(g), \(b))")
        }
    }

    static func toggleDarkMode() {
        Task {
            _ = await SafeFileOutput.runAppleScriptAsync("tell application \"System Events\" to tell appearance preferences to set dark mode to not dark mode")
        }
    }

    static func openMissionControl() {
        Task {
            _ = await SafeFileOutput.runProcessAsync(executable: "/usr/bin/open", arguments: ["-a", "Mission Control"])
        }
    }

    static func showDesktop() {
        let src = CGEventSource(stateID: .hidSystemState)
        let f11: CGKeyCode = 103
        CGEvent(keyboardEventSource: src, virtualKey: f11, keyDown: true)?.post(tap: .cghidEventTap)
        CGEvent(keyboardEventSource: src, virtualKey: f11, keyDown: false)?.post(tap: .cghidEventTap)
    }

    static func toggleHideDock() {
        Task {
            _ = await SafeFileOutput.runAppleScriptAsync("tell application \"System Events\" to set autohide of dock preferences to not (autohide of dock preferences)")
        }
    }

    static func lockScreen() {
        let src = CGEventSource(stateID: .hidSystemState)
        let qKey: CGKeyCode = 12
        let down = CGEvent(keyboardEventSource: src, virtualKey: qKey, keyDown: true)
        down?.flags = [.maskControl, .maskCommand]
        let up = CGEvent(keyboardEventSource: src, virtualKey: qKey, keyDown: false)
        up?.flags = [.maskControl, .maskCommand]
        down?.post(tap: .cghidEventTap)
        up?.post(tap: .cghidEventTap)
    }

    static func sleepMac() {
        Task {
            _ = await SafeFileOutput.runProcessAsync(executable: "/usr/bin/pmset", arguments: ["sleepnow"])
        }
    }

    static func toggleMute() {
        Task {
            _ = await SafeFileOutput.runAppleScriptAsync("set volume output muted (not output muted of (get volume settings))")
        }
    }

    static func showEmojiPicker() {
        NSApp.orderFrontCharacterPalette(nil)
    }
}
