import AppKit
import PDFKit
import SwiftUI

struct PlacedPDFItem: Identifiable {
    let id = UUID()
    var pageIndex: Int
    var kind: ItemKind
    /// Normalized position on page (0...1, top-left origin)
    var position: CGPoint
    var widthRatio: CGFloat = 0.28

    enum ItemKind {
        case signature([[CGPoint]])
        case text(String)
        case date(String)
        case tick
    }
}

struct PDFSignView: View {
    let url: URL
    var onClose: () -> Void

    @State private var document: PDFDocument? = nil
    @State private var currentPage: Int = 0
    @State private var pageImage: NSImage? = nil
    @State private var placedItems: [PlacedPDFItem] = []
    @State private var savedSignatureStrokes: [[CGPoint]] = []
    @State private var showingDrawSheet: Bool = false
    @State private var customText: String = "Approved"
    @State private var statusMessage: String? = nil

    private let sigKey = "luma.savedSignatureStrokes.v1"

    var body: some View {
        VStack(spacing: 12) {
            HStack(spacing: 8) {
                Button {
                    showingDrawSheet = true
                } label: {
                    Label(savedSignatureStrokes.isEmpty ? "Нарисовать подпись" : "Изменить подпись", systemImage: "signature")
                }
                .buttonStyle(.borderedProminent)

                if !savedSignatureStrokes.isEmpty {
                    Button("Вставить подпись") {
                        placedItems.append(PlacedPDFItem(pageIndex: currentPage, kind: .signature(savedSignatureStrokes), position: CGPoint(x: 0.5, y: 0.72), widthRatio: 0.28))
                    }
                }

                Button("Дата") {
                    let df = DateFormatter()
                    df.dateStyle = .medium
                    placedItems.append(PlacedPDFItem(pageIndex: currentPage, kind: .date(df.string(from: Date())), position: CGPoint(x: 0.5, y: 0.55), widthRatio: 0.24))
                }

                Button("Галочка ✓") {
                    placedItems.append(PlacedPDFItem(pageIndex: currentPage, kind: .tick, position: CGPoint(x: 0.35, y: 0.5), widthRatio: 0.08))
                }

                TextField("Text", text: $customText)
                    .textFieldStyle(.roundedBorder)
                    .frame(width: 110)

                Button("Текст") {
                    placedItems.append(PlacedPDFItem(pageIndex: currentPage, kind: .text(customText), position: CGPoint(x: 0.5, y: 0.4), widthRatio: 0.28))
                }

                Spacer()
            }

            // Page canvas
            GeometryReader { geo in
                ZStack {
                    Color.black.opacity(0.08)
                    if let img = pageImage {
                        let fit = aspectFit(size: img.size, in: geo.size)
                        Image(nsImage: img)
                            .resizable()
                            .scaledToFit()
                            .frame(width: fit.width, height: fit.height)
                            .shadow(color: .black.opacity(0.18), radius: 8, y: 4)
                            .position(x: fit.midX, y: fit.midY)

                        ForEach($placedItems) { $item in
                            if item.pageIndex == currentPage {
                                placedOverlay(item: item, pageWidth: fit.width)
                                    .position(
                                        x: fit.minX + item.position.x * fit.width,
                                        y: fit.minY + item.position.y * fit.height
                                    )
                                    .gesture(
                                        DragGesture()
                                            .onChanged { val in
                                                item.position = CGPoint(
                                                    x: max(0.05, min(0.95, (val.location.x - fit.minX) / max(1, fit.width))),
                                                    y: max(0.05, min(0.95, (val.location.y - fit.minY) / max(1, fit.height)))
                                                )
                                            }
                                    )
                                    .contextMenu {
                                        Button("Remove", role: .destructive) {
                                            placedItems.removeAll { $0.id == item.id }
                                        }
                                    }
                            }
                        }
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: 12))
            }
            .frame(height: 420)

            HStack {
                if let doc = document {
                    Button {
                        if currentPage > 0 { currentPage -= 1; renderPage() }
                    } label: { Image(systemName: "chevron.left") }
                    .disabled(currentPage == 0)

                    Text("Page \(currentPage + 1) of \(doc.pageCount)")
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)

                    Button {
                        if currentPage + 1 < doc.pageCount { currentPage += 1; renderPage() }
                    } label: { Image(systemName: "chevron.right") }
                    .disabled(currentPage + 1 >= doc.pageCount)
                }

                Spacer()
                if let msg = statusMessage {
                    Text(msg).font(.system(size: 12)).foregroundStyle(.green)
                }
                Button("Закрыть") { onClose() }
                Button("Сохранить копию") { saveSignedPDF() }
                    .buttonStyle(.borderedProminent)
            }
        }
        .padding(18)
        .frame(width: 720)
        .onAppear {
            document = PDFDocument(url: url)
            loadSavedSignature()
            renderPage()
        }
        .sheet(isPresented: $showingDrawSheet) {
            SignaturePadSheet(initialStrokes: savedSignatureStrokes) { strokes in
                savedSignatureStrokes = strokes
                saveSignature(strokes)
                if !strokes.isEmpty {
                    placedItems.append(PlacedPDFItem(pageIndex: currentPage, kind: .signature(strokes), position: CGPoint(x: 0.5, y: 0.72), widthRatio: 0.28))
                }
                showingDrawSheet = false
            } onCancel: {
                showingDrawSheet = false
            }
        }
    }

    @ViewBuilder
    private func placedOverlay(item: PlacedPDFItem, pageWidth: CGFloat) -> some View {
        let w = pageWidth * item.widthRatio
        switch item.kind {
        case .signature(let strokes):
            Canvas { ctx, size in
                for stroke in strokes {
                    var path = Path()
                    for (i, pt) in stroke.enumerated() {
                        let p = CGPoint(x: pt.x * size.width, y: pt.y * size.height)
                        if i == 0 { path.move(to: p) } else { path.addLine(to: p) }
                    }
                    ctx.stroke(path, with: .color(.black), style: StrokeStyle(lineWidth: 2.2, lineCap: .round, lineJoin: .round))
                }
            }
            .frame(width: w, height: w * 0.45)
            .overlay(RoundedRectangle(cornerRadius: 4).stroke(Color.accentColor.opacity(0.6), style: StrokeStyle(lineWidth: 1, dash: [4])))
        case .text(let str), .date(let str):
            Text(str)
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(.black)
                .padding(.horizontal, 6)
                .padding(.vertical, 3)
                .background(RoundedRectangle(cornerRadius: 4).fill(Color.white.opacity(0.7)).overlay(RoundedRectangle(cornerRadius: 4).stroke(Color.accentColor.opacity(0.5), style: StrokeStyle(lineWidth: 1, dash: [3]))))
        case .tick:
            Text("✓")
                .font(.system(size: 20, weight: .bold))
                .foregroundStyle(.black)
                .padding(4)
                .overlay(RoundedRectangle(cornerRadius: 4).stroke(Color.accentColor.opacity(0.5), style: StrokeStyle(lineWidth: 1, dash: [3])))
        }
    }

    private func renderPage() {
        guard let page = document?.page(at: currentPage) else { return }
        let box = page.bounds(for: .mediaBox)
        pageImage = page.thumbnail(of: NSSize(width: box.width * 1.5, height: box.height * 1.5), for: .mediaBox)
    }

    private func saveSignedPDF() {
        guard let doc = document, doc.pageCount > 0 else { return }
        let out = SafeFileOutput.uniqueURL(near: url, suffix: "signed", newExtension: "pdf")
        guard let consumer = CGDataConsumer(url: out as CFURL) else { return }
        var firstBox = doc.page(at: 0)?.bounds(for: .mediaBox) ?? CGRect(x: 0, y: 0, width: 612, height: 792)
        guard let ctx = CGContext(consumer: consumer, mediaBox: &firstBox, nil) else { return }

        for i in 0..<doc.pageCount {
            guard let page = doc.page(at: i) else { continue }
            var box = page.bounds(for: .mediaBox)
            ctx.beginPage(mediaBox: &box)
            page.draw(with: .mediaBox, to: ctx)

            let items = placedItems.filter { $0.pageIndex == i }
            for item in items {
                let cx = box.minX + item.position.x * box.width
                let cy = box.minY + (1.0 - item.position.y) * box.height
                let w = box.width * item.widthRatio

                switch item.kind {
                case .signature(let strokes):
                    let h = w * 0.45
                    let originX = cx - w / 2
                    let originY = cy - h / 2
                    ctx.saveGState()
                    ctx.setStrokeColor(CGColor(red: 0.05, green: 0.07, blue: 0.14, alpha: 1))
                    ctx.setLineWidth(2.2)
                    ctx.setLineCap(.round)
                    ctx.setLineJoin(.round)
                    for stroke in strokes {
                        for (idx, pt) in stroke.enumerated() {
                            let gx = originX + pt.x * w
                            let gy = originY + (1.0 - pt.y) * h
                            if idx == 0 { ctx.move(to: CGPoint(x: gx, y: gy)) } else { ctx.addLine(to: CGPoint(x: gx, y: gy)) }
                        }
                        ctx.strokePath()
                    }
                    ctx.restoreGState()

                case .text(let str), .date(let str):
                    drawPDFText(str, fontSize: 13, center: CGPoint(x: cx, y: cy), in: ctx)
                case .tick:
                    drawPDFText("✓", fontSize: 22, center: CGPoint(x: cx, y: cy), in: ctx)
                }
            }
            ctx.endPage()
        }
        ctx.closePDF()
        statusMessage = "Saved \(out.lastPathComponent)"
    }

    private func drawPDFText(_ text: String, fontSize: CGFloat, center: CGPoint, in ctx: CGContext) {
        let nsCtx = NSGraphicsContext(cgContext: ctx, flipped: false)
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = nsCtx
        let attrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: fontSize, weight: .medium),
            .foregroundColor: NSColor.black
        ]
        let sz = (text as NSString).size(withAttributes: attrs)
        (text as NSString).draw(at: CGPoint(x: center.x - sz.width / 2, y: center.y - sz.height / 2), withAttributes: attrs)
        NSGraphicsContext.restoreGraphicsState()
    }

    private func aspectFit(size: CGSize, in container: CGSize) -> CGRect {
        let scale = min(container.width / max(1, size.width), container.height / max(1, size.height))
        let w = size.width * scale
        let h = size.height * scale
        return CGRect(x: (container.width - w) / 2, y: (container.height - h) / 2, width: w, height: h)
    }

    private func saveSignature(_ strokes: [[CGPoint]]) {
        let raw = strokes.map { $0.map { [$0.x, $0.y] } }
        if let data = try? JSONEncoder().encode(raw) {
            UserDefaults.standard.set(data, forKey: sigKey)
        }
    }

    private func loadSavedSignature() {
        if let data = UserDefaults.standard.data(forKey: sigKey),
           let raw = try? JSONDecoder().decode([[[CGFloat]]].self, from: data) {
            savedSignatureStrokes = raw.map { $0.compactMap { $0.count == 2 ? CGPoint(x: $0[0], y: $0[1]) : nil } }
        }
    }
}

private struct SignaturePadSheet: View {
    var initialStrokes: [[CGPoint]]
    var onSave: ([[CGPoint]]) -> Void
    var onCancel: () -> Void

    @State private var strokes: [[CGPoint]] = []
    @State private var current: [CGPoint] = []

    var body: some View {
        VStack(spacing: 12) {
            Text("Draw Your Signature")
                .font(.system(size: 15, weight: .bold))
            Text("Saved locally so you can reuse it on any PDF.")
                .font(.system(size: 12))
                .foregroundStyle(.secondary)

            GeometryReader { geo in
                ZStack {
                    RoundedRectangle(cornerRadius: 12)
                        .fill(Color.white)
                        .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.gray.opacity(0.3), lineWidth: 1))

                    Path { p in
                        let y = geo.size.height * 0.78
                        p.move(to: CGPoint(x: 24, y: y))
                        p.addLine(to: CGPoint(x: geo.size.width - 24, y: y))
                    }
                    .stroke(Color.gray.opacity(0.35), style: StrokeStyle(lineWidth: 1, dash: [4]))

                    Canvas { ctx, size in
                        for s in strokes + (current.isEmpty ? [] : [current]) {
                            var path = Path()
                            for (i, pt) in s.enumerated() {
                                let p = CGPoint(x: pt.x * size.width, y: pt.y * size.height)
                                if i == 0 { path.move(to: p) } else { path.addLine(to: p) }
                            }
                            ctx.stroke(path, with: .color(.black), style: StrokeStyle(lineWidth: 2.8, lineCap: .round, lineJoin: .round))
                        }
                    }
                    .gesture(
                        DragGesture(minimumDistance: 0)
                            .onChanged { val in
                                let norm = CGPoint(
                                    x: max(0, min(1, val.location.x / max(1, geo.size.width))),
                                    y: max(0, min(1, val.location.y / max(1, geo.size.height)))
                                )
                                current.append(norm)
                            }
                            .onEnded { _ in
                                if !current.isEmpty {
                                    strokes.append(current)
                                    current = []
                                }
                            }
                    )
                }
            }
            .frame(height: 180)

            HStack {
                Button("Clear") { strokes = []; current = [] }
                Spacer()
                Button("Cancel") { onCancel() }
                Button("Use Signature") { onSave(strokes) }
                    .buttonStyle(.borderedProminent)
                    .disabled(strokes.isEmpty)
            }
        }
        .padding(18)
        .frame(width: 420)
        .onAppear { strokes = initialStrokes }
    }
}
