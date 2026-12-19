import AppKit
import SwiftUI

@MainActor
final class RingViewModel: ObservableObject {
    @Published var slices: [RingSlice] = []
    @Published var hoveredIndex: Int? = nil
    @Published var continuousBulgeAngle: Double = -Double.pi / 2.0
    @Published var bulgeAmount: Double = 0.0
    @Published var centerTitle: String = ""
    @Published var centerSubtitle: String = ""
    @Published var isSubring: Bool = false
    @Published var isStarter: Bool = true
    @Published var style: RingStyle = .ring
    @Published var material: RingMaterial = .frosted
    @Published var accentColor: Color = RingAccentPreset.amber.color
    @Published var showOuterLabels: Bool = false
    @Published var isPresented: Bool = false
}

private struct RingReactiveRootView: View {
    @ObservedObject var model: RingViewModel
    let onSelectSlice: (Int) -> Void
    let onBack: () -> Void

    var body: some View {
        RingOverlayView(
            slices: model.slices,
            hoveredIndex: model.hoveredIndex,
            style: model.style,
            material: model.material,
            accentColor: model.accentColor,
            centerTitle: model.centerTitle,
            centerSubtitle: model.centerSubtitle,
            isSubring: model.isSubring,
            isStarter: model.isStarter,
            showOuterLabels: model.showOuterLabels,
            continuousBulgeAngle: model.continuousBulgeAngle,
            bulgeAmountOverride: model.bulgeAmount,
            isPresented: model.isPresented,
            onSelectSlice: onSelectSlice,
            onBack: onBack
        )
    }
}

@MainActor
final class RingPanelController: NSObject {
    private var panel: RingPanel?
    private var hostingContainer: RingDropHostingView?
    private let viewModel = RingViewModel()

    private var localMouseMonitor: Any?
    private var globalMouseMonitor: Any?
    private var keyMonitor: Any?
    private var centerLeaveWorkItem: DispatchWorkItem?
    private var sizeCalculationTask: Task<Void, Never>?
    private var lastPointerPoint: CGPoint? = nil

    private(set) var isVisible: Bool = false
    private(set) var currentCategory: RingCategory = .starter
    private(set) var currentFiles: [URL] = []
    private(set) var currentSlices: [RingSlice] = []
    private var subringStack: [[RingSlice]] = []

    var hoveredIndex: Int? { viewModel.hoveredIndex }
    var onExecuteSlice: ((RingSlice, [URL]) -> Void)?

    private let panelSize: CGFloat = 380

    /// Pre-warms the NSPanel, active SwiftUI ring style, and AudioToolbox sound IDs at launch.
    func warmUp() {
        SoundEngine.shared.warmUp()
        guard panel == nil else { return }
        let appState = AppState.shared
        viewModel.style = appState.ringStyle
        viewModel.material = appState.ringMaterial
        viewModel.accentColor = appState.accentColor
        viewModel.showOuterLabels = appState.showOuterLabels
        viewModel.slices = appState.slices(for: .starter, urls: [])
        viewModel.isStarter = true
        let defaultFrame = NSRect(x: -1000, y: -1000, width: panelSize, height: panelSize)
        ensurePanelCreated(frame: defaultFrame)
        panel?.alphaValue = 0
    }

    private func ensurePanelCreated(frame: NSRect) {
        guard panel == nil else { return }
        let p = RingPanel(
            contentRect: frame,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        p.level = .popUpMenu
        p.isOpaque = false
        p.backgroundColor = .clear
        p.hasShadow = false
        p.isFloatingPanel = true
        p.hidesOnDeactivate = false
        p.becomesKeyOnlyIfNeeded = true
        p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient]
        self.panel = p

        let container = RingDropHostingView(frame: NSRect(origin: .zero, size: frame.size))
        container.onHoverPoint = { [weak self] localPt in
            self?.handlePointer(localPoint: localPt)
        }
        container.onDropFiles = { [weak self] urls, localPt in
            self?.handleDrop(urls: urls, at: localPt)
        }
        container.onClickPoint = { [weak self] localPt in
            self?.handleClick(localPoint: localPt)
        }
        container.setRootViewOnce(
            RingReactiveRootView(
                model: viewModel,
                onSelectSlice: { [weak self] idx in
                    self?.activateSlice(at: idx, overrideFiles: nil)
                },
                onBack: { [weak self] in
                    self?.popSubring()
                }
            )
        )
        p.contentView = container
        self.hostingContainer = container
    }

    func show(category: RingCategory, files: [URL], at screenPoint: CGPoint? = nil) {
        centerLeaveWorkItem?.cancel()
        sizeCalculationTask?.cancel()
        lastPointerPoint = nil
        let appState = AppState.shared
        SoundEngine.shared.prepareForSession(appState.hoverSound)
        self.currentCategory = category
        self.currentFiles = files
        self.subringStack = []
        self.currentSlices = appState.slices(for: category, urls: files)

        let summary = SafeFileOutput.fastSummaryForFiles(files)
        viewModel.slices = currentSlices
        viewModel.hoveredIndex = nil
        viewModel.bulgeAmount = 0.0
        viewModel.centerTitle = summary.title
        viewModel.centerSubtitle = summary.subtitle
        viewModel.isSubring = false
        viewModel.isStarter = (category == .starter)
        viewModel.style = appState.ringStyle
        viewModel.material = appState.ringMaterial
        viewModel.accentColor = appState.accentColor
        viewModel.showOuterLabels = appState.showOuterLabels
        viewModel.isPresented = false

        if summary.needsAsyncSize {
            let targetFiles = files
            sizeCalculationTask = Task { [weak self] in
                let totalBytes = await SafeFileOutput.computeTotalSizeAsync(targetFiles)
                guard !Task.isCancelled else { return }
                await MainActor.run {
                    guard let self, self.isVisible, self.currentFiles == targetFiles else { return }
                    self.viewModel.centerSubtitle = SafeFileOutput.formattedByteCount(totalBytes)
                }
            }
        }

        let mouse = screenPoint ?? NSEvent.mouseLocation
        let targetFrame = clampedFrame(centeredAt: mouse)

        ensurePanelCreated(frame: targetFrame)

        panel?.setFrame(targetFrame, display: true)
        panel?.alphaValue = 0
        panel?.orderFrontRegardless()
        isVisible = true

        DispatchQueue.main.async { [weak self] in
            guard let self, self.isVisible else { return }
            self.viewModel.isPresented = true
        }

        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.14
            ctx.timingFunction = CAMediaTimingFunction(name: .easeOut)
            panel?.animator().alphaValue = 1.0
        }

        installMonitors()
    }

    func hide() {
        guard isVisible else { return }
        centerLeaveWorkItem?.cancel()
        sizeCalculationTask?.cancel()
        lastPointerPoint = nil
        isVisible = false
        viewModel.isPresented = false
        SoundEngine.shared.endSession()
        removeMonitors()
        let p = panel
        NSAnimationContext.runAnimationGroup({ ctx in
            ctx.duration = 0.11
            p?.animator().alphaValue = 0
        }, completionHandler: {
            Task { @MainActor in
                if !self.isVisible {
                    p?.orderOut(nil)
                }
            }
        })
    }

    func commitCurrentHoverIfAny() {
        guard isVisible else { return }
        guard let idx = viewModel.hoveredIndex, idx >= 0 && idx < currentSlices.count else {
            hide()
            return
        }
        activateSlice(at: idx, overrideFiles: nil)
    }

    private func handlePointer(localPoint: CGPoint) {
        guard isVisible, let container = hostingContainer else { return }
        if let prev = lastPointerPoint, hypot(localPoint.x - prev.x, localPoint.y - prev.y) < 0.75 {
            return
        }
        lastPointerPoint = localPoint
        let center = CGPoint(x: container.bounds.midX, y: container.bounds.midY)
        let flipped = CGPoint(x: localPoint.x, y: container.bounds.height - localPoint.y)

        let newIdx = RingAngleMath.sectorIndexWithHysteresis(
            point: flipped,
            center: center,
            count: currentSlices.count,
            currentIndex: viewModel.hoveredIndex,
            innerDeadEnter: 36,
            innerDeadExit: 46,
            maxRadius: 320,
            edgeHysteresisDegrees: 3.5
        )

        if let idx = newIdx {
            centerLeaveWorkItem?.cancel()
            if idx != viewModel.hoveredIndex {
                let targetRad = RingAngleMath.midAngleDegrees(index: idx, count: max(1, currentSlices.count)) * .pi / 180.0
                if viewModel.hoveredIndex == nil && viewModel.bulgeAmount < 0.05 {
                    // Coming fresh from rest: jump angle silently before expanding bulge
                    viewModel.continuousBulgeAngle = targetRad
                } else {
                    // Smooth shortest-arc unwrap (never spins 315°!)
                    viewModel.continuousBulgeAngle = RingAngleMath.shortestUnwrappedAngle(
                        from: viewModel.continuousBulgeAngle,
                        to: targetRad
                    )
                }
                viewModel.bulgeAmount = 1.0
                viewModel.hoveredIndex = idx
                SoundEngine.shared.playHover(AppState.shared.hoverSound)
            }
        } else if viewModel.hoveredIndex != nil {
            // 65ms grace period when passing quickly through the center hub so fast mouse sweeps never flicker
            if centerLeaveWorkItem == nil || centerLeaveWorkItem?.isCancelled == true {
                let item = DispatchWorkItem { [weak self] in
                    guard let self, self.isVisible else { return }
                    self.viewModel.hoveredIndex = nil
                    self.viewModel.bulgeAmount = 0.0
                    // Keep continuousBulgeAngle unchanged so the bulge retracts cleanly in place!
                    self.centerLeaveWorkItem = nil
                }
                centerLeaveWorkItem = item
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.065, execute: item)
            }
        }
    }

    private func handleClick(localPoint: CGPoint) {
        handlePointer(localPoint: localPoint)
        if let idx = viewModel.hoveredIndex {
            activateSlice(at: idx, overrideFiles: nil)
        } else if !subringStack.isEmpty {
            popSubring()
        } else {
            hide()
        }
    }

    private func handleDrop(urls: [URL], at localPoint: CGPoint) {
        handlePointer(localPoint: localPoint)
        let effectiveURLs = urls.isEmpty ? currentFiles : urls
        if let idx = viewModel.hoveredIndex {
            activateSlice(at: idx, overrideFiles: effectiveURLs)
        } else {
            hide()
        }
    }

    private func activateSlice(at index: Int, overrideFiles: [URL]?) {
        guard index >= 0 && index < currentSlices.count else { return }
        let slice = currentSlices[index]
        if let overrideFiles = overrideFiles, !overrideFiles.isEmpty {
            currentFiles = overrideFiles
        }

        if slice.kind == .subring, let subID = slice.subringID {
            centerLeaveWorkItem?.cancel()
            subringStack.append(currentSlices)
            currentSlices = DefaultRings.subringSlices(for: subID)
            viewModel.slices = currentSlices
            viewModel.hoveredIndex = nil
            viewModel.bulgeAmount = 0.0
            viewModel.isSubring = true
            SoundEngine.shared.playHover(AppState.shared.hoverSound)
            return
        }

        if slice.action == .back {
            popSubring()
            return
        }

        let filesToPass = currentFiles
        hide()
        onExecuteSlice?(slice, filesToPass)
    }

    private func popSubring() {
        guard let prev = subringStack.popLast() else {
            hide()
            return
        }
        centerLeaveWorkItem?.cancel()
        currentSlices = prev
        viewModel.slices = prev
        viewModel.hoveredIndex = nil
        viewModel.bulgeAmount = 0.0
        viewModel.isSubring = !subringStack.isEmpty
    }

    private func clampedFrame(centeredAt mouse: CGPoint) -> NSRect {
        let screen = NSScreen.screens.first(where: { $0.frame.contains(mouse) }) ?? NSScreen.main
        let vis = screen?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        var x = mouse.x - panelSize / 2
        var y = mouse.y - panelSize / 2
        x = max(vis.minX + 8, min(vis.maxX - panelSize - 8, x))
        y = max(vis.minY + 8, min(vis.maxY - panelSize - 8, y))
        return NSRect(x: x, y: y, width: panelSize, height: panelSize)
    }

    private func installMonitors() {
        removeMonitors()
        globalMouseMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.mouseMoved, .leftMouseDragged, .leftMouseDown]) { [weak self] event in
            MainActor.assumeIsolated {
                self?.handleGlobalMouseEvent(event)
            }
        }
        localMouseMonitor = NSEvent.addLocalMonitorForEvents(matching: [.mouseMoved, .leftMouseDragged, .keyDown]) { [weak self] event in
            if event.type == .keyDown && event.keyCode == 53 { // Escape
                self?.hide()
                return nil
            }
            self?.handleGlobalMouseEvent(event)
            return event
        }
        keyMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.keyDown]) { [weak self] event in
            if event.keyCode == 53 {
                MainActor.assumeIsolated { self?.hide() }
            }
        }
    }

    private func handleGlobalMouseEvent(_ event: NSEvent) {
        guard isVisible, let panel = panel else { return }
        let screenPt = NSEvent.mouseLocation
        if event.type == .leftMouseDown && !panel.frame.contains(screenPt) {
            hide()
            return
        }
        let localPt = CGPoint(x: screenPt.x - panel.frame.minX, y: screenPt.y - panel.frame.minY)
        handlePointer(localPoint: localPt)
    }

    private func removeMonitors() {
        if let m = globalMouseMonitor { NSEvent.removeMonitor(m); globalMouseMonitor = nil }
        if let m = localMouseMonitor { NSEvent.removeMonitor(m); localMouseMonitor = nil }
        if let m = keyMonitor { NSEvent.removeMonitor(m); keyMonitor = nil }
    }
}

final class RingPanel: NSPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

final class RingDropHostingView: NSView {
    private var hostingView: NSHostingView<AnyView>?
    var onHoverPoint: ((CGPoint) -> Void)?
    var onDropFiles: (([URL], CGPoint) -> Void)?
    var onClickPoint: ((CGPoint) -> Void)?

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layer?.backgroundColor = NSColor.clear.cgColor
        registerForDraggedTypes([.fileURL, .URL, .string])
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func setRootViewOnce<V: View>(_ view: V) {
        guard hostingView == nil else { return }
        let hv = NSHostingView(rootView: AnyView(view))
        hv.frame = bounds
        hv.autoresizingMask = [.width, .height]
        hv.layer?.backgroundColor = NSColor.clear.cgColor
        addSubview(hv)
        hostingView = hv
    }

    override func mouseDown(with event: NSEvent) {
        let pt = convert(event.locationInWindow, from: nil)
        onClickPoint?(pt)
    }

    override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation {
        let pt = convert(sender.draggingLocation, from: nil)
        onHoverPoint?(pt)
        return .generic
    }

    override func draggingUpdated(_ sender: NSDraggingInfo) -> NSDragOperation {
        let pt = convert(sender.draggingLocation, from: nil)
        onHoverPoint?(pt)
        return .generic
    }

    override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        let pt = convert(sender.draggingLocation, from: nil)
        let urls = extractURLs(from: sender.draggingPasteboard)
        onDropFiles?(urls, pt)
        return true
    }

    private func extractURLs(from pb: NSPasteboard) -> [URL] {
        if let items = pb.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL] {
            return items
        }
        return []
    }
}
