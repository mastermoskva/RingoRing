import AppKit
import CoreImage
import CoreImage.CIFilterBuiltins
import Foundation
import ImageIO
import PDFKit
import UniformTypeIdentifiers
import Vision

enum ImageFormat: String, CaseIterable, Identifiable {
    case jpg
    case png
    case heic
    case webp
    case tiff
    case pdf

    var id: String { rawValue }

    var displayName: String { rawValue.uppercased() }

    var fileExtension: String { rawValue }

    var utType: UTType {
        switch self {
        case .jpg: return .jpeg
        case .png: return .png
        case .heic: return .heic
        case .webp: return .webP
        case .tiff: return .tiff
        case .pdf: return .pdf
        }
    }
}

enum BackgroundFillStyle: Equatable {
    case transparent
    case solid(NSColor)
    case gradient(NSColor, NSColor)
}

enum CollageLayout: String, CaseIterable, Identifiable {
    case grid2x2 = "2×2 Grid"
    case horizontal = "Horizontal"
    case vertical = "Vertical"
    case grid3x2 = "3×2 Grid"

    var id: String { rawValue }
}

enum ImageProcessor {
    static let ciContext = CIContext(options: [.useSoftwareRenderer: false])

    static func loadCGImage(from url: URL) -> CGImage? {
        guard let src = CGImageSourceCreateWithURL(url as CFURL, nil),
              let raw = CGImageSourceCreateImageAtIndex(src, 0, nil) else { return nil }
        if let props = CGImageSourceCopyPropertiesAtIndex(src, 0, nil) as? [CFString: Any],
           let orientation = props[kCGImagePropertyOrientation] as? Int32,
           orientation != 1 {
            let orientedCI = CIImage(cgImage: raw).oriented(forExifOrientation: orientation)
            if let fixed = ciContext.createCGImage(orientedCI, from: orientedCI.extent) {
                return fixed
            }
        }
        return raw
    }

    static func encode(_ cgImage: CGImage, format: ImageFormat, quality: Double = 0.88) -> Data? {
        if format == .pdf {
            let doc = PDFDocument()
            let ns = NSImage(cgImage: cgImage, size: NSSize(width: cgImage.width, height: cgImage.height))
            if let page = PDFPage(image: ns) {
                doc.insert(page, at: 0)
                return doc.dataRepresentation()
            }
            return nil
        }

        if format == .webp {
            // Try ffmpeg fallback for WebP encoding
            if let ffmpeg = SafeFileOutput.ffmpegPath() {
                let tmpIn = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("luma_in_\(UUID().uuidString).png")
                let tmpOut = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("luma_out_\(UUID().uuidString).webp")
                defer {
                    try? FileManager.default.removeItem(at: tmpIn)
                    try? FileManager.default.removeItem(at: tmpOut)
                }
                if let pngData = encode(cgImage, format: .png, quality: 1.0) {
                    try? pngData.write(to: tmpIn)
                    let q = Int(max(10, min(100, quality * 100)))
                    let res = SafeFileOutput.runProcess(executable: ffmpeg, arguments: ["-y", "-i", tmpIn.path, "-quality", "\(q)", tmpOut.path])
                    if res.status == 0, let data = try? Data(contentsOf: tmpOut) {
                        return data
                    }
                }
            }
            // Fallback to ImageIO if supported on host macOS
        }

        let mutableData = NSMutableData()
        guard let dest = CGImageDestinationCreateWithData(mutableData, format.utType.identifier as CFString, 1, nil) else {
            return nil
        }
        let opts: [CFString: Any] = [
            kCGImageDestinationLossyCompressionQuality: max(0.05, min(1.0, quality))
        ]
        CGImageDestinationAddImage(dest, cgImage, opts as CFDictionary)
        guard CGImageDestinationFinalize(dest) else { return nil }
        return mutableData as Data
    }

    static func convert(urls: [URL], to format: ImageFormat, quality: Double = 0.9) throws -> [URL] {
        if format == .pdf && urls.count > 1 {
            let out = try imagesToPDF(urls: urls)
            return [out]
        }
        var outputs: [URL] = []
        for url in urls {
            guard let cg = loadCGImage(from: url) else { continue }
            guard let data = encode(cg, format: format, quality: quality) else { continue }
            let outURL = SafeFileOutput.uniqueURL(near: url, suffix: "", newExtension: format.fileExtension)
            try data.write(to: outURL)
            outputs.append(outURL)
        }
        return outputs
    }

    static func imagesToPDF(urls: [URL]) throws -> URL {
        guard let first = urls.first else {
            throw NSError(domain: "LumaRing", code: 1, userInfo: [NSLocalizedDescriptionKey: "No images selected"])
        }
        let doc = PDFDocument()
        for url in urls {
            if let img = NSImage(contentsOf: url), let page = PDFPage(image: img) {
                doc.insert(page, at: doc.pageCount)
            }
        }
        let outURL = SafeFileOutput.uniqueURL(near: first, suffix: urls.count > 1 ? "combined" : "", newExtension: "pdf")
        guard doc.write(to: outURL) else {
            throw NSError(domain: "LumaRing", code: 2, userInfo: [NSLocalizedDescriptionKey: "Could not write PDF"])
        }
        return outURL
    }

    static func resizeCGImage(_ image: CGImage, width: Int, height: Int) -> CGImage? {
        let w = max(1, width)
        let h = max(1, height)
        let cs = image.colorSpace ?? CGColorSpaceCreateDeviceRGB()
        guard let ctx = CGContext(
            data: nil,
            width: w,
            height: h,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: cs,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return nil }
        ctx.interpolationQuality = .high
        ctx.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
        return ctx.makeImage()
    }

    static func compress(url: URL, quality: Double, format: ImageFormat, maxDimension: CGFloat? = nil) -> Data? {
        guard var cg = loadCGImage(from: url) else { return nil }
        if let maxDim = maxDimension {
            let maxSide = CGFloat(max(cg.width, cg.height))
            if maxSide > maxDim {
                let scale = maxDim / maxSide
                if let resized = resizeCGImage(cg, width: Int(CGFloat(cg.width) * scale), height: Int(CGFloat(cg.height) * scale)) {
                    cg = resized
                }
            }
        }
        return encode(cg, format: format, quality: quality)
    }

    static func shrinkToTargetSize(url: URL, targetBytes: Int, format: ImageFormat = .jpg) -> (data: Data, quality: Double, scale: Double)? {
        guard let original = loadCGImage(from: url) else { return nil }
        let effectiveFormat: ImageFormat = (format == .png) ? .jpg : format
        let scales: [Double] = [1.0, 0.85, 0.70, 0.55, 0.40, 0.25]

        var bestFallback: (Data, Double, Double)? = nil

        for scale in scales {
            let img: CGImage
            if scale < 0.99 {
                let w = max(64, Int(Double(original.width) * scale))
                let h = max(64, Int(Double(original.height) * scale))
                img = resizeCGImage(original, width: w, height: h) ?? original
            } else {
                img = original
            }

            // Binary search quality between 0.08 and 0.95
            var lo = 0.08
            var hi = 0.95
            var bestForScale: (Data, Double)? = nil
            for _ in 0..<7 {
                let mid = (lo + hi) / 2.0
                guard let data = encode(img, format: effectiveFormat, quality: mid) else { break }
                if bestFallback == nil || data.count < bestFallback!.0.count {
                    bestFallback = (data, mid, scale)
                }
                if data.count <= targetBytes {
                    bestForScale = (data, mid)
                    lo = mid
                } else {
                    hi = mid
                }
            }
            if let found = bestForScale {
                return (found.0, found.1, scale)
            }
        }
        return bestFallback
    }

    static func crop(_ cgImage: CGImage, normalizedRect: CGRect, rotationDegrees: Int, flipH: Bool, flipV: Bool) -> CGImage? {
        var ci = CIImage(cgImage: cgImage)
        if flipH {
            ci = ci.transformed(by: CGAffineTransform(scaleX: -1, y: 1).translatedBy(x: -ci.extent.width, y: 0))
        }
        if flipV {
            ci = ci.transformed(by: CGAffineTransform(scaleX: 1, y: -1).translatedBy(x: 0, y: -ci.extent.height))
        }
        let rot = ((rotationDegrees % 360) + 360) % 360
        if rot != 0 {
            let radians = -CGFloat(rot) * .pi / 180.0
            ci = ci.transformed(by: CGAffineTransform(rotationAngle: radians))
            ci = ci.transformed(by: CGAffineTransform(translationX: -ci.extent.origin.x, y: -ci.extent.origin.y))
        }

        let extent = ci.extent
        let cropX = extent.origin.x + normalizedRect.origin.x * extent.width
        // SwiftUI normalizedRect has origin at top-left; CIImage has origin at bottom-left
        let cropY = extent.origin.y + (1.0 - normalizedRect.origin.y - normalizedRect.height) * extent.height
        let cropW = max(1, normalizedRect.width * extent.width)
        let cropH = max(1, normalizedRect.height * extent.height)
        let cropRect = CGRect(x: cropX, y: cropY, width: cropW, height: cropH).intersection(extent)
        let cropped = ci.cropped(to: cropRect)
        return ciContext.createCGImage(cropped, from: cropped.extent)
    }

    static func removeBackground(url: URL) async throws -> CGImage {
        guard let cgImage = loadCGImage(from: url) else {
            throw NSError(domain: "LumaRing", code: 10, userInfo: [NSLocalizedDescriptionKey: "Unable to load image"])
        }
        return try await removeBackground(cgImage: cgImage)
    }

    static func removeBackground(cgImage: CGImage) async throws -> CGImage {
        let inputCI = CIImage(cgImage: cgImage)
        let request = VNGenerateForegroundInstanceMaskRequest()
        let handler = VNImageRequestHandler(ciImage: inputCI, options: [:])
        try handler.perform([request])
        guard let result = request.results?.first else {
            throw NSError(domain: "LumaRing", code: 11, userInfo: [NSLocalizedDescriptionKey: "No foreground subject detected"])
        }
        let maskPixelBuffer = try result.generateScaledMaskForImage(forInstances: result.allInstances, from: handler)
        let maskCI = CIImage(cvPixelBuffer: maskPixelBuffer)
        let blend = CIFilter.blendWithMask()
        blend.inputImage = inputCI
        blend.maskImage = maskCI
        blend.backgroundImage = CIImage.empty()
        guard let outCI = blend.outputImage,
              let outCG = ciContext.createCGImage(outCI, from: inputCI.extent) else {
            throw NSError(domain: "LumaRing", code: 12, userInfo: [NSLocalizedDescriptionKey: "Mask compositing failed"])
        }
        return outCG
    }

    static func composeWithBackground(
        foreground: CGImage,
        style: BackgroundFillStyle,
        paddingRatio: CGFloat = 0.06,
        shadowRadius: CGFloat = 0
    ) -> CGImage? {
        let pad = Int(CGFloat(max(foreground.width, foreground.height)) * paddingRatio)
        let w = foreground.width + pad * 2
        let h = foreground.height + pad * 2
        let cs = CGColorSpaceCreateDeviceRGB()
        guard let ctx = CGContext(
            data: nil,
            width: w,
            height: h,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: cs,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return nil }

        let fullRect = CGRect(x: 0, y: 0, width: w, height: h)
        switch style {
        case .transparent:
            ctx.clear(fullRect)
        case .solid(let color):
            ctx.setFillColor(color.cgColor)
            ctx.fill(fullRect)
        case .gradient(let c1, let c2):
            if let grad = CGGradient(colorsSpace: cs, colors: [c1.cgColor, c2.cgColor] as CFArray, locations: [0, 1]) {
                ctx.drawLinearGradient(grad, start: CGPoint(x: 0, y: h), end: CGPoint(x: w, y: 0), options: [])
            }
        }

        if shadowRadius > 0 {
            ctx.setShadow(
                offset: CGSize(width: 0, height: -shadowRadius * 0.4),
                blur: shadowRadius,
                color: CGColor(red: 0, green: 0, blue: 0, alpha: 0.38)
            )
        }
        ctx.draw(foreground, in: CGRect(x: pad, y: pad, width: foreground.width, height: foreground.height))
        return ctx.makeImage()
    }

    static func createCollage(
        urls: [URL],
        layout: CollageLayout,
        spacing: CGFloat = 16,
        cornerRadius: CGFloat = 18,
        backgroundColor: NSColor = .white
    ) -> CGImage? {
        let images = urls.compactMap { loadCGImage(from: $0) }
        guard !images.isEmpty else { return nil }

        let cellW: CGFloat = 640
        let cellH: CGFloat = 640
        let cols: Int
        let rows: Int
        switch layout {
        case .horizontal:
            cols = images.count; rows = 1
        case .vertical:
            cols = 1; rows = images.count
        case .grid2x2:
            cols = min(2, images.count)
            rows = Int(ceil(Double(images.count) / Double(max(1, cols))))
        case .grid3x2:
            cols = min(3, images.count)
            rows = Int(ceil(Double(images.count) / Double(max(1, cols))))
        }

        let totalW = Int(CGFloat(cols) * cellW + CGFloat(cols + 1) * spacing)
        let totalH = Int(CGFloat(rows) * cellH + CGFloat(rows + 1) * spacing)
        let cs = CGColorSpaceCreateDeviceRGB()
        guard let ctx = CGContext(
            data: nil,
            width: totalW,
            height: totalH,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: cs,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return nil }

        ctx.setFillColor(backgroundColor.cgColor)
        ctx.fill(CGRect(x: 0, y: 0, width: totalW, height: totalH))

        for (idx, img) in images.enumerated() {
            let r = idx / cols
            let c = idx % cols
            let x = spacing + CGFloat(c) * (cellW + spacing)
            let y = CGFloat(totalH) - spacing - CGFloat(r + 1) * cellH - CGFloat(r) * spacing
            let cellRect = CGRect(x: x, y: y, width: cellW, height: cellH)

            ctx.saveGState()
            let clip = CGPath(roundedRect: cellRect, cornerWidth: cornerRadius, cornerHeight: cornerRadius, transform: nil)
            ctx.addPath(clip)
            ctx.clip()

            // Aspect fill into cellRect
            let imgAspect = CGFloat(img.width) / CGFloat(max(1, img.height))
            let cellAspect = cellRect.width / cellRect.height
            var drawRect = cellRect
            if imgAspect > cellAspect {
                let newW = cellRect.height * imgAspect
                drawRect = CGRect(x: cellRect.midX - newW / 2, y: cellRect.minY, width: newW, height: cellRect.height)
            } else {
                let newH = cellRect.width / imgAspect
                drawRect = CGRect(x: cellRect.minX, y: cellRect.midY - newH / 2, width: cellRect.width, height: newH)
            }
            ctx.draw(img, in: drawRect)
            ctx.restoreGState()
        }
        return ctx.makeImage()
    }

    static func readQRCodes(url: URL) async throws -> [String] {
        guard let cg = loadCGImage(from: url) else { return [] }
        let request = VNDetectBarcodesRequest()
        let handler = VNImageRequestHandler(cgImage: cg, options: [:])
        try handler.perform([request])
        return (request.results ?? []).compactMap { $0.payloadStringValue }
    }
}
