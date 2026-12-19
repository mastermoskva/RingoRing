import AppKit
import ApplicationServices
import Carbon
import Foundation
import os

/// Thread-safe lightweight boolean for zero-allocation filtering inside CGEventTap callback.
private final class LockedFlag: @unchecked Sendable {
    private let lock = OSAllocatedUnfairLock(initialState: false)

    var value: Bool {
        get { lock.withLock { $0 } }
        set { lock.withLock { $0 = newValue } }
    }
}

@MainActor
final class GlobalTriggerManager {
    private var eventTap: CFMachPort?
    private var runLoopSource: CFRunLoopSource?
    private var globalFlagsMonitor: Any?
    private var globalKeyMonitor: Any?
    private var localFlagsMonitor: Any?
    private var localKeyMonitor: Any?
    private var accessibilityRetryTimer: Timer?
    private var activeGestureWatchdogTimer: Timer?
    private var hotKeyRef: EventHotKeyRef?
    private var hotKeyHandlerRef: EventHandlerRef?

    private var starterDelayWorkItem: DispatchWorkItem?
    private var isStarterComboHeld = false
    private var starterPressedAt: Date? = nil
    private var starterOpenedDuringThisHold = false
    private var starterClosedExistingRing = false
    private var keyTypedDuringStarterCombo = false
    private var isDragOptionHeld = false

    // Zero-idle-wakeup tracking state
    private let trackKeyAndMouseUp = LockedFlag()
    private var lastIdleDragChangeCount: Int = NSPasteboard(name: .drag).changeCount
    private var finderQueryInFlight = false
    private var finderQueriedThisDrag = false
    private var finderQueryTask: Task<Void, Never>?

    var onOpenStarterRing: (() -> Void)?
    var onCloseRing: (() -> Void)?
    var onOpenFileRing: ((RingCategory, [URL]) -> Void)?
    var onReleaseTrigger: (() -> Void)?
    var isRingCurrentlyVisible: (() -> Bool)?
    var hasActiveHover: (() -> Bool)?

    func start() {
        lastIdleDragChangeCount = NSPasteboard(name: .drag).changeCount
        tryInstallEventTap()
        installNSEventMonitors()
        startAccessibilityRetryIfNeeded()
        registerCarbonFallbackHotkey()
    }

    func stop() {
        starterDelayWorkItem?.cancel()
        finderQueryTask?.cancel()
        accessibilityRetryTimer?.invalidate(); accessibilityRetryTimer = nil
        activeGestureWatchdogTimer?.invalidate(); activeGestureWatchdogTimer = nil
        trackKeyAndMouseUp.value = false
        if let tap = eventTap {
            CGEvent.tapEnable(tap: tap, enable: false)
            if let src = runLoopSource {
                CFRunLoopRemoveSource(CFRunLoopGetCurrent(), src, .commonModes)
            }
            eventTap = nil
            runLoopSource = nil
        }
        if let m = globalFlagsMonitor { NSEvent.removeMonitor(m); globalFlagsMonitor = nil }
        if let m = globalKeyMonitor { NSEvent.removeMonitor(m); globalKeyMonitor = nil }
        if let m = localFlagsMonitor { NSEvent.removeMonitor(m); localFlagsMonitor = nil }
        if let m = localKeyMonitor { NSEvent.removeMonitor(m); localKeyMonitor = nil }
        if let hk = hotKeyRef { UnregisterEventHotKey(hk); hotKeyRef = nil }
        if let h = hotKeyHandlerRef { RemoveEventHandler(h); hotKeyHandlerRef = nil }
    }

    private func tryInstallEventTap() {
        guard eventTap == nil else { return }
        // Only listen to flagsChanged, keyDown, and leftMouseUp (NO 120Hz leftMouseDragged!)
        let mask: CGEventMask =
            (1 << CGEventType.flagsChanged.rawValue) |
            (1 << CGEventType.keyDown.rawValue) |
            (1 << CGEventType.leftMouseUp.rawValue)

        let refcon = Unmanaged.passUnretained(self).toOpaque()
        if let tap = CGEvent.tapCreate(
            tap: .cgSessionEventTap,
            place: .headInsertEventTap,
            options: .listenOnly,
            eventsOfInterest: mask,
            callback: { _, type, event, userInfo in
                guard let userInfo else { return Unmanaged.passUnretained(event) }
                let mgr = Unmanaged<GlobalTriggerManager>.fromOpaque(userInfo).takeUnretainedValue()
                if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
                    Task { @MainActor in
                        if let t = mgr.eventTap {
                            CGEvent.tapEnable(tap: t, enable: true)
                        }
                    }
                    return Unmanaged.passUnretained(event)
                }
                // Zero-cost fast path: ignore all normal typing and clicks when no ring combo is active!
                if (type == .keyDown || type == .leftMouseUp) && !mgr.trackKeyAndMouseUp.value {
                    return Unmanaged.passUnretained(event)
                }
                let flags = event.flags
                Task { @MainActor in
                    mgr.handleCGEvent(type: type, flags: flags)
                }
                return Unmanaged.passUnretained(event)
            },
            userInfo: refcon
        ) {
            self.eventTap = tap
            let source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, tap, 0)
            self.runLoopSource = source
            CFRunLoopAddSource(CFRunLoopGetCurrent(), source, .commonModes)
            CGEvent.tapEnable(tap: tap, enable: true)
            // Stop retry timer immediately once tap is installed -> 0 timers in idle!
            accessibilityRetryTimer?.invalidate()
            accessibilityRetryTimer = nil
        }
    }

    private func installNSEventMonitors() {
        let trackFlag = self.trackKeyAndMouseUp

        globalFlagsMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.flagsChanged, .leftMouseUp]) { [weak self] ev in
            if ev.type == .leftMouseUp {
                guard trackFlag.value else { return }
                Task { @MainActor in self?.handleMouseUp() }
            } else {
                let flags = ev.modifierFlags
                Task { @MainActor in self?.handleModifierFlags(flags) }
            }
        }
        globalKeyMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.keyDown]) { [weak self] _ in
            guard trackFlag.value else { return }
            Task { @MainActor in self?.markKeyTypedDuringCombo() }
        }
        localFlagsMonitor = NSEvent.addLocalMonitorForEvents(matching: [.flagsChanged, .leftMouseUp]) { [weak self] ev in
            if ev.type == .leftMouseUp {
                if trackFlag.value { self?.handleMouseUp() }
            } else {
                self?.handleModifierFlags(ev.modifierFlags)
            }
            return ev
        }
        localKeyMonitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown]) { [weak self] ev in
            if trackFlag.value { self?.markKeyTypedDuringCombo() }
            return ev
        }
    }

    private func startAccessibilityRetryIfNeeded() {
        guard eventTap == nil else { return }
        accessibilityRetryTimer?.invalidate()
        let timer = Timer.scheduledTimer(withTimeInterval: 3.0, repeats: true) { [weak self] _ in
            Task { @MainActor in
                guard let self else { return }
                if self.eventTap != nil {
                    self.accessibilityRetryTimer?.invalidate()
                    self.accessibilityRetryTimer = nil
                    return
                }
                if AXIsProcessTrusted() {
                    self.tryInstallEventTap()
                }
            }
        }
        timer.tolerance = 1.0
        accessibilityRetryTimer = timer
    }

    /// Runs ONLY during an active modifier hold or drag-option gesture; stops immediately on release (0% idle CPU!).
    private func updateActiveGestureWatchdog(shouldRun: Bool) {
        trackKeyAndMouseUp.value = shouldRun
        if shouldRun {
            guard activeGestureWatchdogTimer == nil else { return }
            let timer = Timer.scheduledTimer(withTimeInterval: 0.09, repeats: true) { [weak self] _ in
                Task { @MainActor in
                    guard let self else { return }
                    let cgFlags = CGEventSource.flagsState(.combinedSessionState)
                    self.handleModifierFlags(Self.toNSModifierFlags(cgFlags))
                }
            }
            timer.tolerance = 0.03
            activeGestureWatchdogTimer = timer
        } else {
            activeGestureWatchdogTimer?.invalidate()
            activeGestureWatchdogTimer = nil
        }
    }

    private func handleCGEvent(type: CGEventType, flags: CGEventFlags) {
        if type == .keyDown {
            markKeyTypedDuringCombo()
            return
        }
        if type == .leftMouseUp {
            handleMouseUp()
            return
        }
        if type == .flagsChanged {
            handleModifierFlags(Self.toNSModifierFlags(flags))
        }
    }

    private func markKeyTypedDuringCombo() {
        if isStarterComboHeld {
            keyTypedDuringStarterCombo = true
            starterDelayWorkItem?.cancel()
        }
    }

    private func handleMouseUp() {
        finderQueriedThisDrag = false
        finderQueryTask?.cancel()
        lastIdleDragChangeCount = NSPasteboard(name: .drag).changeCount
        if isDragOptionHeld {
            isDragOptionHeld = false
            if AppState.shared.triggerMode == .hold {
                onReleaseTrigger?()
            }
        }
        syncWatchdogState(isOnlyOption: false, isMouseDown: false)
    }

    private static func toNSModifierFlags(_ flags: CGEventFlags) -> NSEvent.ModifierFlags {
        var ns: NSEvent.ModifierFlags = []
        if flags.contains(.maskAlternate) { ns.insert(.option) }
        if flags.contains(.maskCommand) { ns.insert(.command) }
        if flags.contains(.maskControl) { ns.insert(.control) }
        if flags.contains(.maskShift) { ns.insert(.shift) }
        return ns
    }

    private func syncWatchdogState(isOnlyOption: Bool, isMouseDown: Bool) {
        let active = isStarterComboHeld || isDragOptionHeld || (isOnlyOption && isMouseDown)
        updateActiveGestureWatchdog(shouldRun: active)
    }

    private func handleModifierFlags(_ flags: NSEvent.ModifierFlags) {
        if AppState.shared.isCleanKeyboardActive {
            updateActiveGestureWatchdog(shouldRun: false)
            return
        }

        let relevant = flags.intersection([.option, .command, .control, .shift])
        let isOptionAndCommand = relevant == [.option, .command]
        let isOnlyOption = relevant == [.option]

        // 1. Starter Ring: Option + Command (⌥ + ⌘)
        if isOptionAndCommand && !isStarterComboHeld {
            isStarterComboHeld = true
            starterPressedAt = Date()
            keyTypedDuringStarterCombo = false
            starterOpenedDuringThisHold = false
            starterClosedExistingRing = false
            starterDelayWorkItem?.cancel()

            if isRingCurrentlyVisible?() ?? false {
                starterClosedExistingRing = true
                onCloseRing?()
                syncWatchdogState(isOnlyOption: false, isMouseDown: false)
                return
            }

            let item = DispatchWorkItem { [weak self] in
                guard let self, self.isStarterComboHeld, !self.keyTypedDuringStarterCombo else { return }
                self.starterOpenedDuringThisHold = true
                self.onOpenStarterRing?()
            }
            starterDelayWorkItem = item
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.09, execute: item)
        } else if !isOptionAndCommand && isStarterComboHeld {
            let heldDuration = starterPressedAt.map { Date().timeIntervalSince($0) } ?? 0
            let wasShortTap = heldDuration < 0.35
            let typedKey = keyTypedDuringStarterCombo
            let closedExisting = starterClosedExistingRing
            let openedNow = starterOpenedDuringThisHold

            isStarterComboHeld = false
            starterPressedAt = nil
            starterDelayWorkItem?.cancel()

            if !typedKey && !closedExisting {
                if wasShortTap {
                    if !openedNow {
                        onOpenStarterRing?()
                    } else if hasActiveHover?() ?? false {
                        onReleaseTrigger?()
                    }
                } else {
                    if AppState.shared.triggerMode == .hold && (isRingCurrentlyVisible?() ?? false) {
                        onReleaseTrigger?()
                    }
                }
            }
        }

        // 2. Contextual File Ring: Drag file + Option (⌥) — ZERO MainActor blocking!
        let isMouseDown = (NSEvent.pressedMouseButtons & 1) != 0
        if !isMouseDown {
            lastIdleDragChangeCount = NSPasteboard(name: .drag).changeCount
            finderQueriedThisDrag = false
        }

        if isOnlyOption && !isDragOptionHeld && isMouseDown {
            let dragPB = NSPasteboard(name: .drag)
            if dragPB.changeCount != lastIdleDragChangeCount {
                let dragFiles = readDraggedFiles(from: dragPB)
                if !dragFiles.isEmpty {
                    isDragOptionHeld = true
                    let cat = FileClassifier.classify(urls: dragFiles)
                    onOpenFileRing?(cat, dragFiles)
                }
            } else if !finderQueryInFlight && !finderQueriedThisDrag,
                      NSWorkspace.shared.frontmostApplication?.bundleIdentifier == "com.apple.finder" {
                // Async non-blocking fallback if Finder hasn't populated .drag pasteboard yet
                finderQueryInFlight = true
                finderQueriedThisDrag = true
                finderQueryTask?.cancel()
                finderQueryTask = Task { [weak self] in
                    let finderFiles = await SafeFileOutput.frontmostFinderSelectionAsync()
                    guard !Task.isCancelled else { return }
                    await MainActor.run {
                        guard let self else { return }
                        self.finderQueryInFlight = false
                        let curFlags = Self.toNSModifierFlags(CGEventSource.flagsState(.combinedSessionState))
                        let stillOption = curFlags.intersection([.option, .command, .control, .shift]) == [.option]
                        let stillMouseDown = (NSEvent.pressedMouseButtons & 1) != 0
                        if stillOption && stillMouseDown && !self.isDragOptionHeld && !finderFiles.isEmpty {
                            self.isDragOptionHeld = true
                            let cat = FileClassifier.classify(urls: finderFiles)
                            self.onOpenFileRing?(cat, finderFiles)
                            self.syncWatchdogState(isOnlyOption: true, isMouseDown: true)
                        }
                    }
                }
            }
        } else if (!isOnlyOption || !isMouseDown) && isDragOptionHeld {
            isDragOptionHeld = false
            finderQueriedThisDrag = false
            finderQueryTask?.cancel()
            if AppState.shared.triggerMode == .hold && (isRingCurrentlyVisible?() ?? false) {
                onReleaseTrigger?()
            }
        }

        syncWatchdogState(isOnlyOption: isOnlyOption, isMouseDown: isMouseDown)
    }

    private func readDraggedFiles(from pb: NSPasteboard = NSPasteboard(name: .drag)) -> [URL] {
        // 1. Fast legacy Finder drag array (< 0.1ms)
        if let paths = pb.propertyList(forType: NSPasteboard.PasteboardType("NSFilenamesPboardType")) as? [String],
           !paths.isEmpty {
            return paths.map { URL(fileURLWithPath: $0) }
        }
        // 2. Standard file URL objects
        if let urls = pb.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL],
           !urls.isEmpty {
            return urls
        }
        // 3. Raw pasteboard items
        if let items = pb.pasteboardItems {
            let urls = items.compactMap { item -> URL? in
                guard let str = item.string(forType: .fileURL) else { return nil }
                return URL(string: str)
            }
            if !urls.isEmpty { return urls }
        }
        return []
    }

    /// Carbon fallback hotkey Ctrl+Option+Space (works everywhere, async Finder query).
    private func registerCarbonFallbackHotkey() {
        var eventType = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        let selfPtr = Unmanaged.passUnretained(self).toOpaque()
        InstallEventHandler(
            GetApplicationEventTarget(),
            { _, _, userData in
                guard let userData else { return noErr }
                let mgr = Unmanaged<GlobalTriggerManager>.fromOpaque(userData).takeUnretainedValue()
                Task { @MainActor in
                    if mgr.isRingCurrentlyVisible?() ?? false {
                        mgr.onCloseRing?()
                        return
                    }
                    let finderFiles = await SafeFileOutput.frontmostFinderSelectionAsync()
                    if !finderFiles.isEmpty {
                        mgr.onOpenFileRing?(FileClassifier.classify(urls: finderFiles), finderFiles)
                    } else {
                        mgr.onOpenStarterRing?()
                    }
                }
                return noErr
            },
            1,
            &eventType,
            selfPtr,
            &hotKeyHandlerRef
        )

        let hotKeyID = EventHotKeyID(signature: OSType(0x52494E47), id: 1) // 'RING'
        RegisterEventHotKey(
            UInt32(kVK_Space),
            UInt32(controlKey | optionKey),
            hotKeyID,
            GetApplicationEventTarget(),
            0,
            &hotKeyRef
        )
    }
}
