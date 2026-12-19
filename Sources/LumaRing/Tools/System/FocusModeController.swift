import AppKit
import ApplicationServices
import SwiftUI

@MainActor
private final class FocusOverlayModel: ObservableObject {
    @Published var cutoutGlobal: CGRect = .zero
    @Published var isPresented: Bool = false
}

@MainActor
final class FocusModeController {
    static let shared = FocusModeController()

    private var overlayPanels: [NSPanel] = []
    private var pillPanel: NSPanel?
    private var trackingTimer: Timer?
    private var previousDockAutohide: Bool? = nil
    private let model = FocusOverlayModel()

    private(set) var isActive: Bool = false

    private init() {}

    func toggle() {
        if isActive { disable() } else { enable() }
    }

    func enable() {
        guard !isActive else { return }
        isActive = true
        AppState.shared.isFocusActive = true

        Task {
            if let res = await SafeFileOutput.runAppleScriptAsync("tell application \"System Events\" to get autohide of dock preferences") {
                self.previousDockAutohide = (res.lowercased() == "true")
            }
            _ = await SafeFileOutput.runAppleScriptAsync("tell application \"System Events\" to set autohide of dock preferences to true")
        }

        updateFocusedWindowCutout()
        model.isPresented = false
        buildOverlays()
        showExitPill()

        DispatchQueue.main.async { [weak self] in
            guard let self, self.isActive else { return }
            self.model.isPresented = true
        }

        let timer = Timer.scheduledTimer(withTimeInterval: 0.3, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.refreshCutout()
            }
        }
        timer.tolerance = 0.1
        trackingTimer = timer
    }

    func disable() {
        guard isActive else { return }
        isActive = false
        AppState.shared.isFocusActive = false

        trackingTimer?.invalidate()
        trackingTimer = nil
        model.isPresented = false

        let panelsToClose = overlayPanels
        let pillToClose = pillPanel
        overlayPanels.removeAll()
        pillPanel = nil

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.18) {
            for p in panelsToClose { p.orderOut(nil) }
            pillToClose?.orderOut(nil)
        }

        if let prev = previousDockAutohide {
            previousDockAutohide = nil
            Task {
                _ = await SafeFileOutput.runAppleScriptAsync("tell application \"System Events\" to set autohide of dock preferences to \(prev ? "true" : "false")")
            }
        }
    }

    private func buildOverlays() {
        for p in overlayPanels { p.orderOut(nil) }
        overlayPanels.removeAll()

        for screen in NSScreen.screens {
            let p = FloatingVisualPanel(contentRect: screen.frame, level: .floating, hasShadow: false)
            p.ignoresMouseEvents = true
            p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
            p.contentView = NSHostingView(rootView: FocusDimOverlayView(screenFrame: screen.frame, model: model))
            p.orderFrontRegardless()
            overlayPanels.append(p)
        }
    }

    private func refreshCutout() {
        updateFocusedWindowCutout()
    }

    private func updateFocusedWindowCutout() {
        guard AXIsProcessTrusted(),
              let frontApp = NSWorkspace.shared.frontmostApplication,
              frontApp.bundleIdentifier != Bundle.main.bundleIdentifier else {
            return
        }
        let appElem = AXUIElementCreateApplication(frontApp.processIdentifier)
        var winRef: CFTypeRef?
        guard AXUIElementCopyAttributeValue(appElem, kAXFocusedWindowAttribute as CFString, &winRef) == .success,
              let winElem = winRef else { return }

        var posRef: CFTypeRef?
        var sizeRef: CFTypeRef?
        AXUIElementCopyAttributeValue(winElem as! AXUIElement, kAXPositionAttribute as CFString, &posRef)
        AXUIElementCopyAttributeValue(winElem as! AXUIElement, kAXSizeAttribute as CFString, &sizeRef)

        var pt = CGPoint.zero
        var sz = CGSize.zero
        if let p = posRef { AXValueGetValue(p as! AXValue, .cgPoint, &pt) }
        if let s = sizeRef { AXValueGetValue(s as! AXValue, .cgSize, &sz) }
        if sz.width > 40 && sz.height > 40 {
            let nextRect = CGRect(origin: pt, size: sz)
            if nextRect != model.cutoutGlobal {
                model.cutoutGlobal = nextRect
            }
        }
    }

    private func showExitPill() {
        let screen = NSScreen.main?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        let w: CGFloat = 204
        let h: CGFloat = 52
        let frame = NSRect(x: screen.midX - w / 2, y: screen.maxY - h - 6, width: w, height: h)
        let p = FloatingVisualPanel(contentRect: frame, level: .statusBar, hasShadow: false)
        p.isMovableByWindowBackground = true
        p.contentView = NSHostingView(rootView: FocusStatusPill(model: model) { [weak self] in
            self?.disable()
        })
        p.orderFrontRegardless()
        pillPanel = p
    }
}

private struct FocusDimOverlayView: View {
    let screenFrame: CGRect
    @ObservedObject var model: FocusOverlayModel

    var body: some View {
        let primaryHeight = NSScreen.screens.first?.frame.height ?? screenFrame.height
        let screenTopGlobal = primaryHeight - screenFrame.maxY
        let cutoutGlobal = model.cutoutGlobal
        let localCutout = CGRect(
            x: cutoutGlobal.minX - screenFrame.minX,
            y: cutoutGlobal.minY - screenTopGlobal,
            width: cutoutGlobal.width,
            height: cutoutGlobal.height
        )

        ZStack {
            RingVisualEffectView(material: .hudWindow, blendingMode: .behindWindow, state: .active)
            Color.black.opacity(0.45)
        }
        .mask(
            Canvas { ctx, size in
                ctx.fill(Path(CGRect(origin: .zero, size: size)), with: .color(.white))
                if localCutout.width > 40 && localCutout.height > 40 {
                    ctx.blendMode = .destinationOut
                    ctx.fill(Path(roundedRect: localCutout.insetBy(dx: -4, dy: -4), cornerRadius: 14), with: .color(.black))
                }
            }
        )
        .opacity(model.isPresented ? 1.0 : 0.0)
        .animation(.easeOut(duration: 0.18), value: model.isPresented)
        .ignoresSafeArea()
    }
}

private struct FocusStatusPill: View {
    @ObservedObject var model: FocusOverlayModel
    let onExit: () -> Void

    var body: some View {
        Button(action: onExit) {
            HStack(spacing: 6) {
                Circle().fill(Color(hex: "#A4F22E")).frame(width: 7, height: 7)
                Text("Фокус вкл. · Выход")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.white)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .background(
                Capsule()
                    .fill(Color.black.opacity(0.86))
                    .overlay(Capsule().stroke(Color.white.opacity(0.16), lineWidth: 1))
                    .shadow(color: .black.opacity(0.28), radius: 8, y: 4)
            )
        }
        .buttonStyle(.plain)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .floatingSpringAppear(isPresented: model.isPresented, slideOffsetY: -14, collapsedScale: 0.88)
    }
}
