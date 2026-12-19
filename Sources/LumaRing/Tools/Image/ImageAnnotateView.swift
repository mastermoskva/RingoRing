import AppKit
import SwiftUI

enum AnnotateTool: String, CaseIterable, Identifiable {
    case arrow = "Arrow"
    case circle = "Circle"
    case rect = "Rect"
    case pen = "Pen"
    case text = "Text"
    case redact = "Redact"

    var id: String { rawValue }
    var symbol: String {
        switch self {
        case .arrow: return "arrow.up.right"
        case .circle: return "circle"
        case .rect: return "rectangle"
        case .pen: return "pencil.tip"
        case .text: return "textformat"
        case .redact: return "eye.slash.fill"
        }
    }
}

struct AnnotationStroke: Identifiable {
    let id = UUID()
    var tool: AnnotateTool
    var points: [CGPoint] // normalized 0...1
    var color: Color
    var lineWidth: CGFloat
    var text: String = ""
}

struct ImageAnnotateView: View {
    let url: URL
    var initialTool: AnnotateTool = .arrow
    var onClose: () -> Void

    @State private var cgImage: CGImage? = nil
    @State private var selectedTool: AnnotateTool = .arrow
    @State private var color: Color = .red
    @State private var lineWidth: CGFloat = 4
    @State private var textInput: String = "Note"
    @State private var strokes: [AnnotationStroke] = []
    @State private var activeStroke: AnnotationStroke? = nil
    @State private var statusMessage: String? = nil

    var body: some View {
        VStack(spacing: 12) {
            HStack(spacing: 8) {
                ForEach(AnnotateTool.allCases) { tool in
                    Button {
                        selectedTool = tool
                    } label: {
                        Label(tool.rawValue, systemImage: tool.symbol)
                            .font(.system(size: 11.5, weight: .medium))
                    }
                    .buttonStyle(.bordered)
                    .tint(selectedTool == tool ? .accentColor : .secondary)
                    .controlSize(.small)
                }
                Spacer()
                ColorPicker("", selection: $color).labelsHidden()
                Button("Undo") {
                    if !strokes.isEmpty { strokes.removeLast() }
                }
                .disabled(strokes.isEmpty)
            }

            if selectedTool == .text {
                HStack {
                    Text("Label:")
                    TextField("Enter note text...", text: $textInput)
                        .textFieldStyle(.roundedBorder)
                }
            }

            GeometryReader { geo in
                ZStack {
                    Color.black.opacity(0.85)
                    if let cg = cgImage {
                        let fit = aspectFit(size: CGSize(width: cg.width, height: cg.height), in: geo.size)
                        Image(nsImage: NSImage(cgImage: cg, size: NSSize(width: cg.width, height: cg.height)))
                            .resizable()
                            .scaledToFit()
                            .frame(width: fit.width, height: fit.height)
                            .position(x: fit.midX, y: fit.midY)

                        Canvas { ctx, _ in
                            let all = strokes + (activeStroke.map { [$0] } ?? [])
                            for s in all {
                                drawStroke(s, in: fit, ctx: &ctx)
                            }
                        }
                        .gesture(
                            DragGesture(minimumDistance: 0)
                                .onChanged { val in
                                    let norm = CGPoint(
                                        x: max(0, min(1, (val.location.x - fit.minX) / max(1, fit.width))),
                                        y: max(0, min(1, (val.location.y - fit.minY) / max(1, fit.height)))
                                    )
                                    if activeStroke == nil {
                                        activeStroke = AnnotationStroke(
                                            tool: selectedTool,
                                            points: [norm],
                                            color: selectedTool == .redact ? .black : color,
                                            lineWidth: lineWidth,
                                            text: textInput
                                        )
                                    } else {
                                        if selectedTool == .pen {
                                            activeStroke?.points.append(norm)
                                        } else {
                                            if activeStroke!.points.count == 1 {
                                                activeStroke?.points.append(norm)
                                            } else {
                                                activeStroke?.points[1] = norm
                                            }
                                        }
                                    }
                                }
                                .onEnded { _ in
                                    if let s = activeStroke {
                                        strokes.append(s)
                                        activeStroke = nil
                                    }
                                }
                        )
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: 12))
            }
            .frame(height: 360)

            HStack {
                if let msg = statusMessage {
                    Text(msg).font(.system(size: 12)).foregroundStyle(.green)
                }
                Spacer()
                Button("Close") { onClose() }
                Button("Copy") { copyAnnotated() }
                Button("Save Copy") { saveAnnotated() }
                    .buttonStyle(.borderedProminent)
            }
        }
        .padding(18)
        .frame(width: 620)
        .onAppear {
            selectedTool = initialTool
            cgImage = ImageProcessor.loadCGImage(from: url)
        }
    }

    private func drawStroke(_ s: AnnotationStroke, in fit: CGRect, ctx: inout GraphicsContext) {
        guard let p0 = s.points.first else { return }
        let a = CGPoint(x: fit.minX + p0.x * fit.width, y: fit.minY + p0.y * fit.height)
        let p1 = s.points.last ?? p0
        let b = CGPoint(x: fit.minX + p1.x * fit.width, y: fit.minY + p1.y * fit.height)
        let rect = CGRect(x: min(a.x, b.x), y: min(a.y, b.y), width: abs(b.x - a.x), height: abs(b.y - a.y))

        switch s.tool {
        case .pen:
            var path = Path()
            for (i, pt) in s.points.enumerated() {
                let g = CGPoint(x: fit.minX + pt.x * fit.width, y: fit.minY + pt.y * fit.height)
                if i == 0 { path.move(to: g) } else { path.addLine(to: g) }
            }
            ctx.stroke(path, with: .color(s.color), style: StrokeStyle(lineWidth: s.lineWidth, lineCap: .round, lineJoin: .round))
        case .rect:
            ctx.stroke(Path(rect), with: .color(s.color), lineWidth: s.lineWidth)
        case .circle:
            ctx.stroke(Path(ellipseIn: rect), with: .color(s.color), lineWidth: s.lineWidth)
        case .redact:
            ctx.fill(Path(roundedRect: rect, cornerRadius: 4), with: .color(.black))
        case .arrow:
            var path = Path()
            path.move(to: a)
            path.addLine(to: b)
            let angle = atan2(b.y - a.y, b.x - a.x)
            let headLen: CGFloat = 14
            path.move(to: b)
            path.addLine(to: CGPoint(x: b.x - headLen * cos(angle - .pi / 6), y: b.y - headLen * sin(angle - .pi / 6)))
            path.move(to: b)
            path.addLine(to: CGPoint(x: b.x - headLen * cos(angle + .pi / 6), y: b.y - headLen * sin(angle + .pi / 6)))
            ctx.stroke(path, with: .color(s.color), style: StrokeStyle(lineWidth: s.lineWidth, lineCap: .round, lineJoin: .round))
        case .text:
            let resolved = ctx.resolve(Text(s.text).font(.system(size: 16, weight: .bold)).foregroundColor(s.color))
            ctx.draw(resolved, at: a)
        }
    }

    private func renderHighRes() -> CGImage? {
        guard let cg = cgImage else { return nil }
        let w = CGFloat(cg.width)
        let h = CGFloat(cg.height)
        let cs = CGColorSpaceCreateDeviceRGB()
        guard let ctx = CGContext(data: nil, width: cg.width, height: cg.height, bitsPerComponent: 8, bytesPerRow: 0, space: cs, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }

        ctx.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: h))
        let scale = max(1.0, w / 560.0)

        for s in strokes {
            guard let p0 = s.points.first else { continue }
            let p1 = s.points.last ?? p0
            let a = CGPoint(x: p0.x * w, y: (1 - p0.y) * h)
            let b = CGPoint(x: p1.x * w, y: (1 - p1.y) * h)
            let rect = CGRect(x: min(a.x, b.x), y: min(a.y, b.y), width: abs(b.x - a.x), height: abs(b.y - a.y))
            let nsColor = NSColor(s.color)
            ctx.setStrokeColor(nsColor.cgColor)
            ctx.setFillColor(nsColor.cgColor)
            ctx.setLineWidth(s.lineWidth * scale)
            ctx.setLineCap(.round)
            ctx.setLineJoin(.round)

            switch s.tool {
            case .pen:
                for (i, pt) in s.points.enumerated() {
                    let g = CGPoint(x: pt.x * w, y: (1 - pt.y) * h)
                    if i == 0 { ctx.move(to: g) } else { ctx.addLine(to: g) }
                }
                ctx.strokePath()
            case .rect:
                ctx.stroke(rect)
            case .circle:
                ctx.strokeEllipse(in: rect)
            case .redact:
                ctx.setFillColor(CGColor.black)
                ctx.fill(rect)
            case .arrow:
                ctx.move(to: a)
                ctx.addLine(to: b)
                let angle = atan2(b.y - a.y, b.x - a.x)
                let headLen = 16 * scale
                ctx.move(to: b)
                ctx.addLine(to: CGPoint(x: b.x - headLen * cos(angle - .pi / 6), y: b.y - headLen * sin(angle - .pi / 6)))
                ctx.move(to: b)
                ctx.addLine(to: CGPoint(x: b.x - headLen * cos(angle + .pi / 6), y: b.y - headLen * sin(angle + .pi / 6)))
                ctx.strokePath()
            case .text:
                let nsCtx = NSGraphicsContext(cgContext: ctx, flipped: false)
                NSGraphicsContext.saveGraphicsState()
                NSGraphicsContext.current = nsCtx
                let attrs: [NSAttributedString.Key: Any] = [
                    .font: NSFont.boldSystemFont(ofSize: 18 * scale),
                    .foregroundColor: nsColor
                ]
                (s.text as NSString).draw(at: a, withAttributes: attrs)
                NSGraphicsContext.restoreGraphicsState()
            }
        }
        return ctx.makeImage()
    }

    private func copyAnnotated() {
        guard let out = renderHighRes() else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.writeObjects([NSImage(cgImage: out, size: NSSize(width: out.width, height: out.height))])
        statusMessage = "Copied to clipboard"
    }

    private func saveAnnotated() {
        guard let out = renderHighRes(),
              let data = ImageProcessor.encode(out, format: .png) else { return }
        let dest = SafeFileOutput.uniqueURL(near: url, suffix: "annotated", newExtension: "png")
        try? data.write(to: dest)
        statusMessage = "Saved \(dest.lastPathComponent)"
    }

    private func aspectFit(size: CGSize, in container: CGSize) -> CGRect {
        let scale = min(container.width / max(1, size.width), container.height / max(1, size.height))
        let w = size.width * scale
        let h = size.height * scale
        return CGRect(x: (container.width - w) / 2, y: (container.height - h) / 2, width: w, height: h)
    }
}
