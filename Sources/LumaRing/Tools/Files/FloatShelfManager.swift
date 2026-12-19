import AppKit
import QuickLookThumbnailing
import QuickLookUI
import SwiftUI

struct FloatedFile: Identifiable, Equatable {
    let id = UUID()
    let url: URL
    var thumbnail: NSImage?

    static func == (lhs: FloatedFile, rhs: FloatedFile) -> Bool {
        lhs.id == rhs.id && lhs.url == rhs.url
    }
}

@MainActor
final class FloatShelfManager: NSObject, ObservableObject {
    static let shared = FloatShelfManager()

    @Published var files: [FloatedFile] = []
    @Published var isExpanded: Bool = false
    @Published var isPresented: Bool = false

    private var panel: FloatingVisualPanel?
    private var dragContainer: ClickOrDragContainerView?
    private var moveObserver: NSObjectProtocol?
    private var collapseWorkItem: DispatchWorkItem?
    private var hideWorkItem: DispatchWorkItem?
    private var quickLookURL: URL?

    private var savedCenter: CGPoint?

    var onOpenInRing: (([URL]) -> Void)?

    private let collapsedPanelSize = CGSize(width: 156, height: 170)
    private let expandedPanelSize = CGSize(width: 414, height: 344)

    func addFiles(_ urls: [URL]) {
        for url in urls where !files.contains(where: { $0.url == url }) {
            let item = FloatedFile(url: url, thumbnail: NSWorkspace.shared.icon(forFile: url.path))
            files.append(item)
            loadThumbnail(for: url)
        }
        if !files.isEmpty {
            showPanel()
        }
    }

    func removeFile(_ item: FloatedFile) {
        files.removeAll { $0.id == item.id }
        if files.isEmpty {
            hidePanel()
        }
    }

    func clearAll() {
        files.removeAll()
        hidePanel()
    }

    func showPanel() {
        hideWorkItem?.cancel()
        let size = isExpanded ? expandedPanelSize : collapsedPanelSize
        if panel == nil {
            let screen = NSScreen.main?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
            let defaultCenter = CGPoint(x: screen.maxX - size.width / 2 - 20, y: screen.midY)
            let center = savedCenter ?? defaultCenter
            let origin = clampPanelOrigin(CGPoint(x: center.x - size.width / 2, y: center.y - size.height / 2), size: size, margin: 4)

            let p = FloatingVisualPanel(contentRect: NSRect(origin: origin, size: size), level: .floating, hasShadow: false)
            p.isMovableByWindowBackground = isExpanded

            let container = ClickOrDragContainerView(frame: NSRect(origin: .zero, size: size))
            container.interceptDrag = !isExpanded
            container.onTap = { [weak self] in
                self?.toggleExpanded()
            }
            container.onDragEnded = { [weak self] newOrigin in
                guard let self, let panel = self.panel else { return }
                self.savedCenter = CGPoint(x: newOrigin.x + panel.frame.width / 2, y: newOrigin.y + panel.frame.height / 2)
            }

            let hosting = NSHostingView(rootView: FloatShelfView(manager: self))
            hosting.frame = container.bounds
            hosting.autoresizingMask = [.width, .height]
            container.addSubview(hosting)

            p.contentView = container
            panel = p
            dragContainer = container

            moveObserver = NotificationCenter.default.addObserver(
                forName: NSWindow.didMoveNotification,
                object: p,
                queue: .main
            ) { [weak self] _ in
                Task { @MainActor [weak self] in
                    guard let self, self.isExpanded, let panel = self.panel else { return }
                    self.savedCenter = CGPoint(x: panel.frame.midX, y: panel.frame.midY)
                }
            }
        }

        if !isPresented {
            panel?.orderFrontRegardless()
            DispatchQueue.main.async { [weak self] in
                self?.isPresented = true
            }
        } else {
            panel?.orderFrontRegardless()
        }
    }

    func hidePanel() {
        hideWorkItem?.cancel()
        collapseWorkItem?.cancel()
        isPresented = false
        let item = DispatchWorkItem { [weak self] in
            guard let self, !self.isPresented else { return }
            self.panel?.orderOut(nil)
        }
        hideWorkItem = item
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.19, execute: item)
    }

    func toggleExpanded() {
        collapseWorkItem?.cancel()
        guard let p = panel else {
            isExpanded.toggle()
            return
        }
        let currentCenter = CGPoint(x: p.frame.midX, y: p.frame.midY)
        savedCenter = currentCenter

        if !isExpanded {
            let targetSize = expandedPanelSize
            let origin = clampPanelOrigin(
                CGPoint(x: currentCenter.x - targetSize.width / 2, y: currentCenter.y - targetSize.height / 2),
                size: targetSize,
                margin: 4
            )
            dragContainer?.interceptDrag = false
            p.isMovableByWindowBackground = true
            p.setFrame(NSRect(origin: origin, size: targetSize), display: true, animate: false)
            withAnimation(.spring(response: 0.30, dampingFraction: 0.80)) {
                isExpanded = true
            }
        } else {
            withAnimation(.spring(response: 0.24, dampingFraction: 0.85)) {
                isExpanded = false
            }
            let item = DispatchWorkItem { [weak self] in
                guard let self, !self.isExpanded, let panel = self.panel else { return }
                let targetSize = self.collapsedPanelSize
                let center = self.savedCenter ?? currentCenter
                let origin = clampPanelOrigin(
                    CGPoint(x: center.x - targetSize.width / 2, y: center.y - targetSize.height / 2),
                    size: targetSize,
                    margin: 4
                )
                panel.isMovableByWindowBackground = false
                self.dragContainer?.interceptDrag = true
                panel.setFrame(NSRect(origin: origin, size: targetSize), display: true, animate: false)
            }
            collapseWorkItem = item
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.25, execute: item)
        }
    }

    func previewWithQuickLook(_ url: URL) {
        quickLookURL = url
        NSApp.activate(ignoringOtherApps: true)
        if let ql = QLPreviewPanel.shared() {
            ql.dataSource = self
            ql.makeKeyAndOrderFront(nil)
            ql.reloadData()
        }
    }

    private func loadThumbnail(for url: URL) {
        let req = QLThumbnailGenerator.Request(fileAt: url, size: CGSize(width: 160, height: 160), scale: 2.0, representationTypes: .all)
        QLThumbnailGenerator.shared.generateBestRepresentation(for: req) { [weak self] rep, _ in
            guard let img = rep?.nsImage else { return }
            Task { @MainActor in
                if let idx = self?.files.firstIndex(where: { $0.url == url }) {
                    self?.files[idx].thumbnail = img
                }
            }
        }
    }
}

extension FloatShelfManager: QLPreviewPanelDataSource {
    nonisolated func numberOfPreviewItems(in panel: QLPreviewPanel!) -> Int { 1 }
    nonisolated func previewPanel(_ panel: QLPreviewPanel!, previewItemAt index: Int) -> (any QLPreviewItem)! {
        MainActor.assumeIsolated {
            (quickLookURL ?? files.first?.url ?? URL(fileURLWithPath: "/")) as NSURL
        }
    }
}

struct FloatShelfView: View {
    @ObservedObject var manager: FloatShelfManager
    @State private var isHovered = false
    @State private var isDropTargeted = false

    var body: some View {
        ZStack {
            if manager.isExpanded {
                expandedGridView
                    .transition(.asymmetric(
                        insertion: .scale(scale: 0.78).combined(with: .opacity),
                        removal: .scale(scale: 0.78).combined(with: .opacity)
                    ))
            } else {
                collapsedStackView
                    .transition(.asymmetric(
                        insertion: .scale(scale: 0.80).combined(with: .opacity),
                        removal: .scale(scale: 0.80).combined(with: .opacity)
                    ))
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .floatingSpringAppear(isPresented: manager.isPresented, slideOffsetY: 8, collapsedScale: 0.82)
        .onDrop(of: [.fileURL], isTargeted: $isDropTargeted) { providers in
            for provider in providers {
                _ = provider.loadObject(ofClass: URL.self) { url, _ in
                    if let url {
                        Task { @MainActor in manager.addFiles([url]) }
                    }
                }
            }
            return true
        }
    }

    private var collapsedStackView: some View {
        VStack(spacing: 6) {
            ZStack {
                ForEach(Array(manager.files.prefix(3).enumerated().reversed()), id: \.element.id) { idx, item in
                    let angle: Double = isHovered ? Double(idx - 1) * 10.0 : Double(idx - 1) * 4.5
                    let xOff: CGFloat = isHovered ? CGFloat(idx - 1) * 10 : CGFloat(idx - 1) * 4
                    Group {
                        if let thumb = item.thumbnail {
                            Image(nsImage: thumb)
                                .resizable()
                                .scaledToFill()
                        } else {
                            Color.gray.opacity(0.3)
                        }
                    }
                    .frame(width: 72, height: 72)
                    .clipShape(RoundedRectangle(cornerRadius: 12))
                    .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.white.opacity(0.6), lineWidth: 1.5))
                    .shadow(color: .black.opacity(0.28), radius: 6, y: 3)
                    .rotationEffect(.degrees(angle))
                    .offset(x: xOff)
                }
            }
            .frame(width: 108, height: 92)
            .animation(.spring(response: 0.25, dampingFraction: 0.72), value: isHovered)

            HStack(spacing: 4) {
                Image(systemName: "pin.fill").font(.system(size: 9))
                Text("\(manager.files.count) ф.")
                    .font(.system(size: 11, weight: .semibold))
            }
            .foregroundStyle(.white)
            .padding(.horizontal, 10)
            .padding(.vertical, 4)
            .background(Capsule().fill(Color.black.opacity(0.76)))
        }
        .padding(10)
        .background(
            RoundedRectangle(cornerRadius: 20)
                .fill(Color(red: 0.14, green: 0.14, blue: 0.16).opacity(isDropTargeted ? 0.92 : 0.78))
                .overlay(RoundedRectangle(cornerRadius: 20).stroke(isDropTargeted ? Color.accentColor : Color.white.opacity(0.2), lineWidth: 1.2))
                .shadow(color: .black.opacity(0.32), radius: 10, y: 4)
        )
        .onHover { isHovered = $0 }
    }

    private var expandedGridView: some View {
        VStack(spacing: 10) {
            HStack {
                Label("Полка файлов (\(manager.files.count))", systemImage: "pin.fill")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.white)
                Spacer()
                Button("Кольцо") {
                    manager.onOpenInRing?(manager.files.map(\.url))
                }
                .buttonStyle(.bordered)
                .controlSize(.small)

                Button("Очистить") { manager.clearAll() }
                    .buttonStyle(.bordered)
                    .controlSize(.small)

                Button { manager.toggleExpanded() } label: {
                    Image(systemName: "chevron.down.circle.fill")
                        .foregroundStyle(.white.opacity(0.8))
                }
                .buttonStyle(.plain)
            }

            ScrollView {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 94))], spacing: 12) {
                    ForEach(manager.files) { item in
                        VStack(spacing: 5) {
                            ZStack(alignment: .topTrailing) {
                                Group {
                                    if let thumb = item.thumbnail {
                                        Image(nsImage: thumb).resizable().scaledToFill()
                                    } else {
                                        Color.gray.opacity(0.25)
                                    }
                                }
                                .frame(width: 82, height: 82)
                                .clipShape(RoundedRectangle(cornerRadius: 12))
                                .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.white.opacity(0.25), lineWidth: 1))
                                .onTapGesture { manager.previewWithQuickLook(item.url) }
                                .onDrag { NSItemProvider(contentsOf: item.url) ?? NSItemProvider() }

                                Button {
                                    manager.removeFile(item)
                                } label: {
                                    Image(systemName: "xmark.circle.fill")
                                        .font(.system(size: 14))
                                        .foregroundStyle(.white, .black.opacity(0.75))
                                }
                                .buttonStyle(.plain)
                                .offset(x: 4, y: -4)
                            }
                            Text(item.url.lastPathComponent)
                                .font(.system(size: 10.5))
                                .foregroundStyle(.white.opacity(0.9))
                                .lineLimit(1)
                                .truncationMode(.middle)
                                .frame(width: 86)
                        }
                    }
                }
                .padding(4)
            }

            Text("Клик — Quick Look · Перетяните файл в любое приложение · Кидайте новые сюда")
                .font(.system(size: 10.5))
                .foregroundStyle(.white.opacity(0.55))
        }
        .padding(14)
        .frame(width: 390, height: 320)
        .background(
            ZStack {
                RingVisualEffectView(material: .hudWindow, blendingMode: .behindWindow, state: .active)
                RoundedRectangle(cornerRadius: 20).fill(Color.black.opacity(0.52))
            }
            .clipShape(RoundedRectangle(cornerRadius: 20))
            .overlay(RoundedRectangle(cornerRadius: 20).stroke(Color.white.opacity(0.18), lineWidth: 1))
            .shadow(color: .black.opacity(0.38), radius: 14, y: 6)
        )
    }
}
