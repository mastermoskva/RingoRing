import AppKit
import SwiftUI

/// Borderless, transparent, non-activating floating NSPanel shared across all RingoRing HUDs/widgets.
final class FloatingVisualPanel: NSPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }

    convenience init(contentRect: NSRect, level: NSWindow.Level = .floating, hasShadow: Bool = false) {
        self.init(
            contentRect: contentRect,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        self.level = level
        self.isOpaque = false
        self.backgroundColor = .clear
        self.hasShadow = hasShadow
        self.isFloatingPanel = true
        self.hidesOnDeactivate = false
        self.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
    }
}

/// Keeps a floating panel's origin within the visibleFrame of the screen containing its center/cursor.
@MainActor
func clampPanelOrigin(_ origin: CGPoint, size: CGSize, margin: CGFloat = 8) -> CGPoint {
    let center = CGPoint(x: origin.x + size.width / 2, y: origin.y + size.height / 2)
    let screen = NSScreen.screens.first(where: { $0.frame.contains(center) })
        ?? NSScreen.screens.first(where: { $0.frame.contains(NSEvent.mouseLocation) })
        ?? NSScreen.main
    let vis = screen?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
    let minX = vis.minX + margin
    let maxX = max(minX, vis.maxX - size.width - margin)
    let minY = vis.minY + margin
    let maxY = max(minY, vis.maxY - size.height - margin)
    return CGPoint(
        x: min(maxX, max(minX, origin.x)),
        y: min(maxY, max(minY, origin.y))
    )
}

/// Smooth spring appear & ease-out disappear modifier for all floating widgets, badges, and toasts.
struct FloatingSpringAppearModifier: ViewModifier {
    let isPresented: Bool
    var slideOffsetY: CGFloat = 8
    var collapsedScale: CGFloat = 0.86

    func body(content: Content) -> some View {
        content
            .scaleEffect(isPresented ? 1.0 : collapsedScale)
            .opacity(isPresented ? 1.0 : 0.0)
            .offset(y: isPresented ? 0 : slideOffsetY)
            .animation(
                isPresented
                    ? .spring(response: 0.30, dampingFraction: 0.78)
                    : .easeOut(duration: 0.16),
                value: isPresented
            )
    }
}

extension View {
    func floatingSpringAppear(
        isPresented: Bool,
        slideOffsetY: CGFloat = 8,
        collapsedScale: CGFloat = 0.86
    ) -> some View {
        modifier(FloatingSpringAppearModifier(
            isPresented: isPresented,
            slideOffsetY: slideOffsetY,
            collapsedScale: collapsedScale
        ))
    }
}

/// Native 120Hz AppKit click-vs-drag container view.
/// When `interceptDrag == true` (compact orb/stack), dragging moves the window freely anywhere on screen
/// without fighting SwiftUI DragGesture, while taps (< 4pt movement) fire `onTap`.
/// When `interceptDrag == false` (expanded card), events pass through to SwiftUI controls normally.
final class ClickOrDragContainerView: NSView {
    var interceptDrag: Bool = true
    var onTap: (() -> Void)?
    var onDragEnded: ((CGPoint) -> Void)?

    private var dragStartMouse: NSPoint = .zero
    private var dragStartOrigin: NSPoint = .zero
    private var didDrag: Bool = false

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layer?.backgroundColor = NSColor.clear.cgColor
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func hitTest(_ point: NSPoint) -> NSView? {
        guard bounds.contains(point) else { return nil }
        if interceptDrag {
            return self
        }
        return super.hitTest(point)
    }

    override func mouseDown(with event: NSEvent) {
        guard interceptDrag, let win = window else {
            super.mouseDown(with: event)
            return
        }
        dragStartMouse = NSEvent.mouseLocation
        dragStartOrigin = win.frame.origin
        didDrag = false
    }

    override func mouseDragged(with event: NSEvent) {
        guard interceptDrag, let win = window else {
            super.mouseDragged(with: event)
            return
        }
        let current = NSEvent.mouseLocation
        let dx = current.x - dragStartMouse.x
        let dy = current.y - dragStartMouse.y
        if !didDrag && hypot(dx, dy) >= 4.0 {
            didDrag = true
        }
        if didDrag {
            let rawOrigin = CGPoint(x: dragStartOrigin.x + dx, y: dragStartOrigin.y + dy)
            let clamped = clampPanelOrigin(rawOrigin, size: win.frame.size, margin: 4)
            win.setFrameOrigin(clamped)
        }
    }

    override func mouseUp(with event: NSEvent) {
        guard interceptDrag else {
            super.mouseUp(with: event)
            return
        }
        if didDrag {
            if let origin = window?.frame.origin {
                onDragEnded?(origin)
            }
        } else {
            onTap?()
        }
        didDrag = false
    }
}
