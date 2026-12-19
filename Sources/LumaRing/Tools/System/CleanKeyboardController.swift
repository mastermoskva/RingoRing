import AppKit
import Carbon
import SwiftUI

@MainActor
final class CleanKeyboardController: ObservableObject {
    static let shared = CleanKeyboardController()

    @Published var isActive: Bool = false
    @Published var isPresented: Bool = false
    @Published var unlockProgress: Double = 0
    @Published var trackpadLockRemaining: Int = 0
    @Published var autoEndRemainingSeconds: Int = 900

    private var eventTap: CFMachPort?
    private var runLoopSource: CFRunLoopSource?
    private var overlayPanel: FloatingVisualPanel?
    private var tickTimer: Timer?

    private var leftCmdDown = false
    private var rightCmdDown = false
    private var bothCmdSince: Date? = nil

    private init() {}

    func start() {
        guard !isActive else { return }
        isActive = true
        AppState.shared.isCleanKeyboardActive = true
        unlockProgress = 0
        trackpadLockRemaining = 0
        autoEndRemainingSeconds = 15 * 60
        leftCmdDown = false
        rightCmdDown = false
        bothCmdSince = nil

        installBlockingTap()
        showOverlay()

        let t = Timer.scheduledTimer(withTimeInterval: 0.05, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.tick() }
        }
        t.tolerance = 0.015
        tickTimer = t
    }

    func stop() {
        guard isActive else { return }
        isActive = false
        isPresented = false
        AppState.shared.isCleanKeyboardActive = false
        tickTimer?.invalidate(); tickTimer = nil

        if let tap = eventTap {
            CGEvent.tapEnable(tap: tap, enable: false)
            if let src = runLoopSource {
                CFRunLoopRemoveSource(CFRunLoopGetCurrent(), src, .commonModes)
            }
            eventTap = nil
            runLoopSource = nil
        }
        let panelToClose = overlayPanel
        overlayPanel = nil
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.18) {
            panelToClose?.orderOut(nil)
        }
    }

    func lockTrackpad(seconds: Int) {
        trackpadLockRemaining = min(120, max(30, seconds))
    }

    private var tickCounter = 0

    private func tick() {
        tickCounter += 1
        if tickCounter % 20 == 0 {
            autoEndRemainingSeconds -= 1
            if trackpadLockRemaining > 0 { trackpadLockRemaining -= 1 }
            if autoEndRemainingSeconds <= 0 {
                stop()
                return
            }
        }
        if let since = bothCmdSince {
            let elapsed = Date().timeIntervalSince(since)
            unlockProgress = min(1.0, elapsed / 1.0)
            if elapsed >= 1.0 {
                stop()
            }
        } else {
            unlockProgress = 0
        }
    }

    private func installBlockingTap() {
        let nxSysDefined: UInt64 = 14
        let mask: CGEventMask =
            (1 << CGEventType.keyDown.rawValue) |
            (1 << CGEventType.keyUp.rawValue) |
            (1 << CGEventType.flagsChanged.rawValue) |
            (1 << nxSysDefined) |
            (1 << CGEventType.leftMouseDown.rawValue) |
            (1 << CGEventType.rightMouseDown.rawValue) |
            (1 << CGEventType.scrollWheel.rawValue)

        let refcon = Unmanaged.passUnretained(self).toOpaque()
        if let tap = CGEvent.tapCreate(
            tap: .cgSessionEventTap,
            place: .headInsertEventTap,
            options: .defaultTap,
            eventsOfInterest: mask,
            callback: { _, type, event, userInfo in
                guard let userInfo else { return Unmanaged.passUnretained(event) }
                let ctrl = Unmanaged<CleanKeyboardController>.fromOpaque(userInfo).takeUnretainedValue()

                if type == .flagsChanged {
                    let code = event.getIntegerValueField(.keyboardEventKeycode)
                    let isCmd = event.flags.contains(.maskCommand)
                    Task { @MainActor in
                        if code == 55 { ctrl.leftCmdDown = isCmd }
                        if code == 54 { ctrl.rightCmdDown = isCmd }
                        if !isCmd {
                            ctrl.leftCmdDown = false
                            ctrl.rightCmdDown = false
                        }
                        if ctrl.leftCmdDown && ctrl.rightCmdDown {
                            if ctrl.bothCmdSince == nil { ctrl.bothCmdSince = Date() }
                        } else {
                            ctrl.bothCmdSince = nil
                        }
                    }
                    return nil
                }

                if type == .keyDown || type == .keyUp || type.rawValue == 14 {
                    return nil
                }

                if type == .leftMouseDown || type == .rightMouseDown || type == .scrollWheel {
                    let lockActive = MainActor.assumeIsolated { ctrl.trackpadLockRemaining > 0 }
                    if lockActive { return nil }
                }

                return Unmanaged.passUnretained(event)
            },
            userInfo: refcon
        ) {
            eventTap = tap
            let src = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, tap, 0)
            runLoopSource = src
            CFRunLoopAddSource(CFRunLoopGetCurrent(), src, .commonModes)
            CGEvent.tapEnable(tap: tap, enable: true)
        }
    }

    private func showOverlay() {
        let screen = NSScreen.main?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        let w: CGFloat = 460
        let h: CGFloat = 290
        let frame = NSRect(x: screen.midX - w / 2, y: screen.midY - h / 2, width: w, height: h)
        let p = FloatingVisualPanel(contentRect: frame, level: .screenSaver, hasShadow: false)
        p.isMovableByWindowBackground = true
        p.contentView = NSHostingView(rootView: CleanKeyboardOverlayView(controller: self))
        isPresented = false
        p.orderFrontRegardless()
        overlayPanel = p
        DispatchQueue.main.async { [weak self] in
            guard let self, self.isActive else { return }
            self.isPresented = true
        }
    }
}

private struct CleanKeyboardOverlayView: View {
    @ObservedObject var controller: CleanKeyboardController

    var body: some View {
        VStack(spacing: 14) {
            HStack {
                Image(systemName: "keyboard")
                    .font(.system(size: 20))
                    .foregroundStyle(Color(hex: "#A4F22E"))
                Text("Клавиатура заблокирована")
                    .font(.system(size: 16, weight: .bold))
                    .foregroundStyle(.white)
                Spacer()
                Text(String(format: "%02d:%02d", controller.autoEndRemainingSeconds / 60, controller.autoEndRemainingSeconds % 60))
                    .font(.system(size: 12, design: .monospaced))
                    .foregroundStyle(.white.opacity(0.6))
            }

            Text("Спокойно протирайте клавиши — все кнопки, включая яркость и громкость, отключены.")
                .font(.system(size: 12))
                .foregroundStyle(.white.opacity(0.75))
                .frame(maxWidth: .infinity, alignment: .leading)

            VStack(spacing: 6) {
                HStack {
                    Text("Удерживайте обе клавиши ⌘ для разблокировки")
                        .font(.system(size: 12.5, weight: .semibold))
                        .foregroundStyle(.white)
                    Spacer()
                }
                ProgressView(value: controller.unlockProgress)
                    .tint(Color(hex: "#A4F22E"))
            }

            HStack(spacing: 8) {
                Text("Трекпад:")
                    .font(.system(size: 12))
                    .foregroundStyle(.white.opacity(0.7))
                if controller.trackpadLockRemaining > 0 {
                    Text("Осталось \(controller.trackpadLockRemaining)с")
                        .font(.system(size: 12, weight: .bold, design: .monospaced))
                        .foregroundStyle(.orange)
                } else {
                    ForEach([30, 60, 120], id: \.self) { sec in
                        Button(sec < 60 ? "\(sec)с" : "\(sec / 60)м") {
                            controller.lockTrackpad(seconds: sec)
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                    }
                }
                Spacer()
            }

            HStack {
                Spacer()
                Button("Разблокировать") { controller.stop() }
                    .buttonStyle(.borderedProminent)
                    .disabled(controller.trackpadLockRemaining > 0)
            }
        }
        .padding(20)
        .frame(width: 420, height: 250)
        .background(
            RoundedRectangle(cornerRadius: 22)
                .fill(Color(red: 0.09, green: 0.09, blue: 0.11).opacity(0.95))
                .overlay(RoundedRectangle(cornerRadius: 22).stroke(Color.white.opacity(0.16), lineWidth: 1))
                .shadow(color: .black.opacity(0.45), radius: 18, y: 8)
        )
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .floatingSpringAppear(isPresented: controller.isPresented, slideOffsetY: 12, collapsedScale: 0.88)
    }
}
