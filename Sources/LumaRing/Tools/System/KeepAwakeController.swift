import AppKit
import Foundation
import IOKit.ps
import IOKit.pwr_mgt
import SwiftUI

enum KeepAwakeDuration: String, CaseIterable, Identifiable {
    case oneHour = "1 час"
    case threeHours = "3 часа"
    case eightHours = "8 часов"
    case indefinite = "Пока не выключу"

    var id: String { rawValue }
    var seconds: TimeInterval? {
        switch self {
        case .oneHour: return 3600
        case .threeHours: return 3 * 3600
        case .eightHours: return 8 * 3600
        case .indefinite: return nil
        }
    }
}

@MainActor
final class KeepAwakeController: ObservableObject {
    static let shared = KeepAwakeController()

    @Published var isActive: Bool = false
    @Published var isPresented: Bool = false
    @Published var remainingText: String = ""
    @Published var sleepOnFinish: Bool = false
    @Published var isClosedLidActive: Bool = false
    @Published var isRequestingAdmin: Bool = false

    private var assertionID: IOPMAssertionID = 0
    private var caffeinateProcess: Process?
    private var endDate: Date? = nil
    private var tickTimer: Timer?
    private var safetyTimer: Timer?
    private var pillPanel: FloatingVisualPanel?

    private var activeClamshellFlagURL: URL?
    private var activeClamshellSleepMarkerURL: URL?

    private init() {}

    /// Builds a self-cleaning root watchdog shell script for `pmset -a disablesleep 1`.
    /// Automatically restores `pmset -a disablesleep 0` WITHOUT a second password prompt when:
    /// - RingoRing removes `flagPath` (manual off, timer end, <15% battery, overheating, app quit), OR
    /// - RingoRing PID exits/crashes (`kill -0`), OR
    /// - the optional duration deadline expires.
    /// If `sleepMarkerPath` is present at exit, triggers `/usr/bin/pmset sleepnow` after re-enabling sleep.
    nonisolated static func buildClosedLidWatchdogScript(
        flagPath: String,
        sleepMarkerPath: String,
        ownerPID: Int32,
        durationSeconds: Int?
    ) -> String {
        let qFlag = shellSingleQuote(flagPath)
        let qSleep = shellSingleQuote(sleepMarkerPath)
        let deadlineLine: String
        if let dur = durationSeconds, dur > 0 {
            deadlineLine = "DEADLINE=$(( $(date +%s) + \(dur) ))"
        } else {
            deadlineLine = "DEADLINE=0"
        }

        let innerScript = """
        set -u
        FLAG=\(qFlag)
        SLEEP_MARK=\(qSleep)
        OWNER_PID=\(ownerPID)
        \(deadlineLine)
        cleanup() {
            /usr/bin/pmset -a disablesleep 0 >/dev/null 2>&1 || true
            if [ -f "$SLEEP_MARK" ]; then
                /bin/rm -f "$SLEEP_MARK" >/dev/null 2>&1 || true
                /bin/sleep 0.4
                /usr/bin/pmset sleepnow >/dev/null 2>&1 || true
            fi
            /bin/rm -f "$FLAG" >/dev/null 2>&1 || true
        }
        trap cleanup EXIT INT TERM HUP
        /usr/bin/pmset -a disablesleep 1
        while [ -f "$FLAG" ] && /bin/kill -0 "$OWNER_PID" 2>/dev/null; do
            if [ "$DEADLINE" -gt 0 ] && [ "$(date +%s)" -ge "$DEADLINE" ]; then
                break
            fi
            /bin/sleep 1
        done
        """

        // Launch completely detached so AppleScript `do shell script` returns immediately
        return "/usr/bin/nohup /bin/sh -c \(shellSingleQuote(innerScript)) </dev/null >/dev/null 2>&1 &"
    }

    private nonisolated static func shellSingleQuote(_ value: String) -> String {
        "'" + value.replacingOccurrences(of: "'", with: "'\"'\"'") + "'"
    }

    private nonisolated static func appleScriptEscape(_ value: String) -> String {
        value
            .replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "\"", with: "\\\"")
    }

    func enable(
        duration: KeepAwakeDuration,
        sleepWhenTimerEnds: Bool = false,
        preventClosedLidSleep: Bool = false,
        onComplete: ((Bool) -> Void)? = nil
    ) {
        if preventClosedLidSleep {
            enableWithClosedLid(duration: duration, sleepWhenTimerEnds: sleepWhenTimerEnds, onComplete: onComplete)
            return
        }
        activateCoreKeepAwake(
            duration: duration,
            sleepWhenTimerEnds: sleepWhenTimerEnds,
            clamshellFlagURL: nil,
            clamshellSleepMarkerURL: nil
        )
        onComplete?(true)
    }

    private func enableWithClosedLid(
        duration: KeepAwakeDuration,
        sleepWhenTimerEnds: Bool,
        onComplete: ((Bool) -> Void)?
    ) {
        guard !isRequestingAdmin else {
            onComplete?(false)
            return
        }
        isRequestingAdmin = true

        let token = UUID().uuidString
        let dir = SafeFileOutput.appSupportDirectory()
        let flagURL = dir.appendingPathComponent("clamshell_\(token).active")
        let sleepMarkerURL = dir.appendingPathComponent("clamshell_\(token).sleep")
        try? Data("active".utf8).write(to: flagURL, options: .atomic)
        try? FileManager.default.removeItem(at: sleepMarkerURL)

        let ownerPID = ProcessInfo.processInfo.processIdentifier
        let durInt = duration.seconds.map { Int($0) }
        let shellCmd = Self.buildClosedLidWatchdogScript(
            flagPath: flagURL.path,
            sleepMarkerPath: sleepMarkerURL.path,
            ownerPID: ownerPID,
            durationSeconds: durInt
        )
        let escapedCmd = Self.appleScriptEscape(shellCmd)
        let prompt = "RingoRing: разрешить работу Mac с закрытой крышкой"
        let appleScript = "do shell script \"\(escapedCmd)\" with administrator privileges with prompt \"\(prompt)\""

        Task { [weak self] in
            let result = await SafeFileOutput.runAppleScriptAsync(appleScript, timeoutSeconds: 90.0)
            await MainActor.run {
                guard let self else { return }
                self.isRequestingAdmin = false
                if result == nil {
                    try? FileManager.default.removeItem(at: flagURL)
                    try? FileManager.default.removeItem(at: sleepMarkerURL)
                    UndoToastController.shared.showMessage(
                        title: "Режим закрытой крышки не включён",
                        detail: "Отменён запрос прав администратора"
                    )
                    onComplete?(false)
                    return
                }
                self.activateCoreKeepAwake(
                    duration: duration,
                    sleepWhenTimerEnds: sleepWhenTimerEnds,
                    clamshellFlagURL: flagURL,
                    clamshellSleepMarkerURL: sleepMarkerURL
                )
                onComplete?(true)
            }
        }
    }

    private func activateCoreKeepAwake(
        duration: KeepAwakeDuration,
        sleepWhenTimerEnds: Bool,
        clamshellFlagURL: URL?,
        clamshellSleepMarkerURL: URL?
    ) {
        disable()

        let reason = "RingoRing Keep Awake" as CFString
        IOPMAssertionCreateWithName(
            kIOPMAssertionTypePreventUserIdleDisplaySleep as CFString,
            IOPMAssertionLevel(kIOPMAssertionLevelOn),
            reason,
            &assertionID
        )

        // Bind caffeinate to our PID (-w) so it can NEVER remain orphaned if RingoRing quits
        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: "/usr/bin/caffeinate")
        proc.arguments = ["-i", "-d", "-s", "-w", "\(ProcessInfo.processInfo.processIdentifier)"]
        try? proc.run()
        caffeinateProcess = proc

        isActive = true
        sleepOnFinish = (duration.seconds != nil) && sleepWhenTimerEnds
        activeClamshellFlagURL = clamshellFlagURL
        activeClamshellSleepMarkerURL = clamshellSleepMarkerURL
        isClosedLidActive = (clamshellFlagURL != nil)
        AppState.shared.isAwakeActive = true
        endDate = duration.seconds.map { Date().addingTimeInterval($0) }
        updateRemainingText()
        showPill()

        let t1 = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.tick() }
        }
        t1.tolerance = 0.25
        tickTimer = t1

        let t2 = Timer.scheduledTimer(withTimeInterval: 30.0, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.checkBatteryAndThermalSafety() }
        }
        t2.tolerance = 5.0
        safetyTimer = t2
    }

    func disable(reason: String? = nil, triggerSleep: Bool = false) {
        if assertionID != 0 {
            IOPMAssertionRelease(assertionID)
            assertionID = 0
        }
        caffeinateProcess?.terminate()
        caffeinateProcess = nil
        tickTimer?.invalidate(); tickTimer = nil
        safetyTimer?.invalidate(); safetyTimer = nil

        let wasClosedLid = (activeClamshellFlagURL != nil)
        if let flagURL = activeClamshellFlagURL {
            if triggerSleep, let sleepURL = activeClamshellSleepMarkerURL {
                try? Data("sleep".utf8).write(to: sleepURL, options: .atomic)
            }
            // Removing the flag file tells the root watchdog to immediately run `pmset -a disablesleep 0`
            try? FileManager.default.removeItem(at: flagURL)
        }
        activeClamshellFlagURL = nil
        activeClamshellSleepMarkerURL = nil

        endDate = nil
        isActive = false
        isPresented = false
        sleepOnFinish = false
        isClosedLidActive = false
        remainingText = ""
        AppState.shared.isAwakeActive = false
        AppState.shared.awakeStatusText = ""

        let panelToClose = pillPanel
        pillPanel = nil
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.18) {
            panelToClose?.orderOut(nil)
        }

        if let reason {
            UndoToastController.shared.showMessage(title: "Режим «Не спать» выключен", detail: reason)
        }

        if triggerSleep && !wasClosedLid {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) {
                Task {
                    _ = await SafeFileOutput.runProcessAsync(executable: "/usr/bin/pmset", arguments: ["sleepnow"])
                }
            }
        }
    }

    private func tick() {
        if let end = endDate, Date() >= end {
            let shouldSleep = sleepOnFinish
            disable(
                reason: shouldSleep ? "Таймер завершён — переход в сон" : "Таймер завершён",
                triggerSleep: shouldSleep
            )
            return
        }
        updateRemainingText()
    }

    private func updateRemainingText() {
        if let end = endDate {
            let rem = max(0, Int(end.timeIntervalSinceNow))
            let h = rem / 3600
            let m = (rem % 3600) / 60
            let s = rem % 60
            remainingText = h > 0 ? String(format: "%d:%02d:%02d", h, m, s) : String(format: "%02d:%02d", m, s)
        } else {
            remainingText = isClosedLidActive ? "Крышка закрыта" : "Без таймера"
        }
        AppState.shared.awakeStatusText = remainingText
    }

    private func checkBatteryAndThermalSafety() {
        let thermal = ProcessInfo.processInfo.thermalState
        if thermal == .serious || thermal == .critical {
            disable(reason: "Остановлено для защиты Mac от перегрева")
            return
        }
        if let snapshot = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
           let sources = IOPSCopyPowerSourcesList(snapshot)?.takeRetainedValue() as? [CFTypeRef] {
            for src in sources {
                if let desc = IOPSGetPowerSourceDescription(snapshot, src)?.takeUnretainedValue() as? [String: Any] {
                    let isOnBattery = (desc[kIOPSPowerSourceStateKey as String] as? String) == kIOPSBatteryPowerValue
                    let cap = desc[kIOPSCurrentCapacityKey as String] as? Int ?? 100
                    if isOnBattery && cap <= 15 {
                        disable(reason: "Остановлено из-за низкого заряда (\(cap)%)")
                        return
                    }
                }
            }
        }
    }

    private func showPill() {
        let screen = NSScreen.main?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        var w: CGFloat = 236
        if sleepOnFinish { w += 24 }
        if isClosedLidActive { w += 28 }
        let h: CGFloat = 52
        let frame = NSRect(x: screen.midX - w / 2, y: screen.maxY - h - 6, width: w, height: h)
        let p = FloatingVisualPanel(contentRect: frame, level: .statusBar, hasShadow: false)
        p.isMovableByWindowBackground = true
        p.contentView = NSHostingView(rootView: KeepAwakePillView(controller: self))
        isPresented = false
        p.orderFrontRegardless()
        pillPanel = p
        DispatchQueue.main.async { [weak self] in
            guard let self, self.isActive else { return }
            self.isPresented = true
        }
    }
}

private struct KeepAwakePillView: View {
    @ObservedObject var controller: KeepAwakeController

    private var helpText: String {
        var parts: [String] = []
        if controller.isClosedLidActive {
            parts.append("Работает даже с закрытой крышкой")
        }
        if controller.sleepOnFinish {
            parts.append("По окончании таймера Mac уснёт")
        }
        parts.append("Нажмите, чтобы выключить")
        return parts.joined(separator: " · ")
    }

    var body: some View {
        Button {
            controller.disable()
        } label: {
            HStack(spacing: 6) {
                Image(systemName: "bolt.fill")
                    .font(.system(size: 11))
                    .foregroundStyle(Color(hex: "#A4F22E"))
                if controller.isClosedLidActive {
                    Image(systemName: "laptopcomputer.slash")
                        .font(.system(size: 10.5))
                        .foregroundStyle(Color(hex: "#F58E2B"))
                }
                Text("Не спит · \(controller.remainingText)")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.white)
                if controller.sleepOnFinish {
                    Image(systemName: "moon.zzz.fill")
                        .font(.system(size: 10.5))
                        .foregroundStyle(Color(hex: "#74A7FF"))
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .background(
                Capsule()
                    .fill(Color(red: 0.08, green: 0.08, blue: 0.09).opacity(0.92))
                    .overlay(Capsule().stroke(Color.white.opacity(0.14), lineWidth: 1))
                    .shadow(color: .black.opacity(0.28), radius: 8, y: 4)
            )
        }
        .buttonStyle(.plain)
        .help(helpText)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .floatingSpringAppear(isPresented: controller.isPresented, slideOffsetY: -14, collapsedScale: 0.88)
    }
}

struct KeepAwakePickerView: View {
    @ObservedObject var controller = KeepAwakeController.shared
    @AppStorage("ringoring.keepAwake.sleepWhenTimerEnds") private var sleepWhenTimerEnds: Bool = true
    @AppStorage("ringoring.keepAwake.closedLid") private var preventClosedLidSleep: Bool = false
    var onClose: () -> Void

    var body: some View {
        VStack(spacing: 12) {
            HStack {
                Image(systemName: "bolt.fill").foregroundStyle(Color(hex: "#A4F22E")).font(.title3)
                Text("Не спать").font(.system(size: 16, weight: .bold))
                Spacer()
                if controller.isActive {
                    Text(controller.remainingText).font(.caption).foregroundStyle(.green)
                }
            }

            VStack(alignment: .leading, spacing: 4) {
                Text("• **Обычный режим (без пароля):** не даёт экрану и Mac уснуть, пока крышка открыта.")
                Text("• **Закрытая крышка (пароль / Touch ID):** временно отключает сон системы (`pmset disablesleep`) и автоматически возвращает его по таймеру, при заряде <15%, перегреве или выходе.")
            }
            .font(.system(size: 11.5))
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, alignment: .leading)

            VStack(alignment: .leading, spacing: 10) {
                VStack(alignment: .leading, spacing: 3) {
                    Toggle("Не спать даже с закрытой крышкой", isOn: $preventClosedLidSleep)
                        .toggleStyle(.checkbox)
                        .font(.system(size: 12.5, weight: .medium))
                    Text("Запросит пароль или Touch ID один раз при включении. Автосброс без повторного пароля.")
                        .font(.system(size: 10.5))
                        .foregroundStyle(.secondary)
                }

                Divider()

                VStack(alignment: .leading, spacing: 3) {
                    Toggle("Усыпить Mac, когда таймер закончится", isOn: $sleepWhenTimerEnds)
                        .toggleStyle(.checkbox)
                        .font(.system(size: 12.5, weight: .medium))
                    Text("Сработает для таймеров 1, 3 и 8 ч, даже если другие программы держат экран.")
                        .font(.system(size: 10.5))
                        .foregroundStyle(.secondary)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(10)
            .background(RoundedRectangle(cornerRadius: 10).fill(Color.primary.opacity(0.05)))

            if controller.isRequestingAdmin {
                HStack(spacing: 8) {
                    ProgressView().controlSize(.small)
                    Text("Ожидание подтверждения прав администратора...")
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                }
                .padding(.vertical, 4)
            }

            ForEach(KeepAwakeDuration.allCases) { d in
                Button {
                    let useClosedLid = preventClosedLidSleep
                    let shouldSleep = (d.seconds != nil) && sleepWhenTimerEnds
                    controller.enable(
                        duration: d,
                        sleepWhenTimerEnds: shouldSleep,
                        preventClosedLidSleep: useClosedLid
                    ) { success in
                        if success { onClose() }
                    }
                } label: {
                    HStack {
                        Text(d.rawValue).fontWeight(.medium)
                        Spacer()
                        if preventClosedLidSleep {
                            Image(systemName: "laptopcomputer.slash")
                                .font(.system(size: 11))
                                .foregroundStyle(.orange)
                        }
                        if d.seconds != nil && sleepWhenTimerEnds {
                            Image(systemName: "moon.zzz")
                                .font(.system(size: 11))
                                .foregroundStyle(.secondary)
                        }
                        Image(systemName: "bolt").foregroundStyle(.secondary)
                    }
                    .padding(.vertical, 7)
                    .padding(.horizontal, 12)
                    .background(RoundedRectangle(cornerRadius: 8).fill(Color.primary.opacity(0.06)))
                }
                .buttonStyle(.plain)
                .disabled(controller.isRequestingAdmin)
            }

            HStack {
                if controller.isActive {
                    Button("Выключить", role: .destructive) {
                        controller.disable()
                        onClose()
                    }
                }
                Spacer()
                Button("Закрыть") { onClose() }
            }
        }
        .padding(18)
        .frame(width: 390)
    }
}
