import AppKit
import SwiftUI

struct ImageCropView: View {
    let url: URL
    var onClose: () -> Void

    enum AspectPreset: String, CaseIterable, Identifiable {
        case free = "Свободно"
        case square = "1:1"
        case fourThree = "4:3"
        case sixteenNine = "16:9"
        case threeTwo = "3:2"
        case nineSixteen = "9:16"

        var id: String { rawValue }
        var ratio: CGFloat? {
            switch self {
            case .free: return nil
            case .square: return 1.0
            case .fourThree: return 4.0 / 3.0
            case .sixteenNine: return 16.0 / 9.0
            case .threeTwo: return 3.0 / 2.0
            case .nineSixteen: return 9.0 / 16.0
            }
        }
    }

    @State private var cgImage: CGImage? = nil
    @State private var cropRect: CGRect = CGRect(x: 0.1, y: 0.1, width: 0.8, height: 0.8)
    @State private var dragStartOrigin: CGPoint? = nil
    @State private var aspect: AspectPreset = .free
    @State private var rotation: Int = 0
    @State private var flipH: Bool = false
    @State private var isSaving: Bool = false
    @State private var statusMessage: String? = nil

    var body: some View {
        VStack(spacing: 14) {
            HStack {
                ForEach(AspectPreset.allCases) { p in
                    Button(p.rawValue) {
                        aspect = p
                        applyAspect(p)
                    }
                    .buttonStyle(.bordered)
                    .tint(aspect == p ? .accentColor : .secondary)
                    .controlSize(.small)
                }
                Spacer()
                Button { rotation = (rotation + 90) % 360 } label: { Image(systemName: "rotate.right") }
                    .help("Повернуть на 90°")
                Button { flipH.toggle() } label: { Image(systemName: "arrow.left.and.right.righttriangle.left.righttriangle.right") }
                    .help("Отразить по горизонтали")
            }

            GeometryReader { geo in
                ZStack {
                    Color.black.opacity(0.85)
                    if let cg = cgImage {
                        let fitted = aspectFitRect(imageSize: CGSize(width: cg.width, height: cg.height), in: geo.size)
                        Image(nsImage: NSImage(cgImage: cg, size: NSSize(width: cg.width, height: cg.height)))
                            .resizable()
                            .scaledToFit()
                            .rotationEffect(.degrees(Double(rotation)))
                            .scaleEffect(x: flipH ? -1 : 1, y: 1)
                            .frame(width: fitted.width, height: fitted.height)
                            .position(x: fitted.midX, y: fitted.midY)

                        let cr = CGRect(
                            x: fitted.minX + cropRect.minX * fitted.width,
                            y: fitted.minY + cropRect.minY * fitted.height,
                            width: cropRect.width * fitted.width,
                            height: cropRect.height * fitted.height
                        )

                        Rectangle()
                            .strokeBorder(Color.white, lineWidth: 2)
                            .background(Color.white.opacity(0.05))
                            .frame(width: max(20, cr.width), height: max(20, cr.height))
                            .position(x: cr.midX, y: cr.midY)
                            .gesture(
                                DragGesture()
                                    .onChanged { val in
                                        let startOrigin = dragStartOrigin ?? cropRect.origin
                                        if dragStartOrigin == nil {
                                            dragStartOrigin = cropRect.origin
                                        }
                                        let dx = val.translation.width / max(1, fitted.width)
                                        let dy = val.translation.height / max(1, fitted.height)
                                        let nx = max(0, min(1 - cropRect.width, startOrigin.x + dx))
                                        let ny = max(0, min(1 - cropRect.height, startOrigin.y + dy))
                                        cropRect.origin = CGPoint(x: nx, y: ny)
                                    }
                                    .onEnded { _ in
                                        dragStartOrigin = nil
                                    }
                            )

                        Circle()
                            .fill(Color.accentColor)
                            .frame(width: 16, height: 16)
                            .overlay(Circle().stroke(.white, lineWidth: 2))
                            .position(x: cr.maxX, y: cr.maxY)
                            .gesture(
                                DragGesture()
                                    .onChanged { val in
                                        var newW = max(0.1, min(1.0 - cropRect.minX, (val.location.x - fitted.minX) / max(1, fitted.width) - cropRect.minX))
                                        var newH = max(0.1, min(1.0 - cropRect.minY, (val.location.y - fitted.minY) / max(1, fitted.height) - cropRect.minY))
                                        if let targetRatio = aspect.ratio {
                                            let imgRatio = CGFloat(cg.width) / CGFloat(max(1, cg.height))
                                            newH = newW * imgRatio / targetRatio
                                            if cropRect.minY + newH > 1.0 {
                                                newH = 1.0 - cropRect.minY
                                                newW = newH * targetRatio / imgRatio
                                            }
                                        }
                                        cropRect.size = CGSize(width: max(0.08, newW), height: max(0.08, newH))
                                    }
                            )
                    } else {
                        ProgressView("Загрузка...")
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: 12))
            }
            .frame(height: 320)

            HStack {
                if let cg = cgImage {
                    let outW = Int(CGFloat(cg.width) * cropRect.width)
                    let outH = Int(CGFloat(cg.height) * cropRect.height)
                    Text("Размер: \(outW) × \(outH) px")
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                }
                Spacer()
                if let msg = statusMessage {
                    Text(msg).font(.system(size: 12)).foregroundStyle(.green)
                }
                Button("Закрыть") { onClose() }
                Button(isSaving ? "Сохранение..." : "Сохранить копию") { saveCropped() }
                    .buttonStyle(.borderedProminent)
                    .disabled(cgImage == nil || isSaving)
            }
        }
        .padding(18)
        .frame(width: 560)
        .task {
            let loaded = await Task.detached(priority: .userInitiated) {
                ImageProcessor.loadCGImage(from: url)
            }.value
            cgImage = loaded
        }
    }

    private func applyAspect(_ preset: AspectPreset) {
        guard let ratio = preset.ratio, let cg = cgImage else { return }
        let imgRatio = CGFloat(cg.width) / CGFloat(max(1, cg.height))
        var w: CGFloat = 0.8
        var h = w * imgRatio / ratio
        if h > 0.85 {
            h = 0.85
            w = h * ratio / imgRatio
        }
        cropRect = CGRect(x: (1 - w) / 2, y: (1 - h) / 2, width: w, height: h)
    }

    private func aspectFitRect(imageSize: CGSize, in container: CGSize) -> CGRect {
        let scale = min(container.width / max(1, imageSize.width), container.height / max(1, imageSize.height))
        let w = imageSize.width * scale
        let h = imageSize.height * scale
        return CGRect(x: (container.width - w) / 2, y: (container.height - h) / 2, width: w, height: h)
    }

    private func saveCropped() {
        guard let cg = cgImage else { return }
        isSaving = true
        let rect = cropRect
        let rot = rotation
        let flip = flipH
        let srcURL = url
        Task.detached(priority: .userInitiated) {
            let savedName: String?
            if let outCG = ImageProcessor.crop(cg, normalizedRect: rect, rotationDegrees: rot, flipH: flip, flipV: false),
               let data = ImageProcessor.encode(outCG, format: .png) {
                let out = SafeFileOutput.uniqueURL(near: srcURL, suffix: "cropped", newExtension: "png")
                try? data.write(to: out)
                savedName = out.lastPathComponent
            } else {
                savedName = nil
            }
            await MainActor.run {
                isSaving = false
                if let name = savedName {
                    statusMessage = "Сохранено: \(name)"
                }
            }
        }
    }
}
