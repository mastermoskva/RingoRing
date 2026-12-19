import AppKit
import CoreGraphics
import Foundation
import PDFKit
import Vision

enum PDFCompressionPreset: String, CaseIterable, Identifiable {
    case light = "Лёгкое (высокое качество)"
    case medium = "Среднее (баланс)"
    case strong = "Сильное (мин. размер)"

    var id: String { rawValue }

    var dpi: CGFloat {
        switch self {
        case .light: return 180
        case .medium: return 130
        case .strong: return 90
        }
    }

    var jpegQuality: Double {
        switch self {
        case .light: return 0.78
        case .medium: return 0.55
        case .strong: return 0.35
        }
    }
}

enum PageNumberPosition: String, CaseIterable, Identifiable {
    case bottomCenter = "Снизу по центру"
    case bottomRight = "Снизу справа"
    case bottomLeft = "Снизу слева"
    case topRight = "Сверху справа"

    var id: String { rawValue }
}

enum PageNumberFormat: String, CaseIterable, Identifiable {
    case numberOnly = "1"
    case ofTotal = "1 / N"
    case pageWord = "Стр. 1"

    var id: String { rawValue }
}

enum PDFProcessor {
    static func merge(urls: [URL], output: URL) throws {
        let outDoc = PDFDocument()
        for url in urls {
            guard let doc = PDFDocument(url: url) else { continue }
            for i in 0..<doc.pageCount {
                if let page = doc.page(at: i) {
                    outDoc.insert(page, at: outDoc.pageCount)
                }
            }
        }
        guard outDoc.pageCount > 0, outDoc.write(to: output) else {
            throw NSError(domain: "LumaRing.PDF", code: 1, userInfo: [NSLocalizedDescriptionKey: "Failed to merge PDFs"])
        }
    }

    static func split(url: URL, pageIndices: [Int], separateFiles: Bool) throws -> [URL] {
        guard let doc = PDFDocument(url: url) else {
            throw NSError(domain: "LumaRing.PDF", code: 2, userInfo: [NSLocalizedDescriptionKey: "Unable to open PDF"])
        }
        let valid = pageIndices.filter { $0 >= 0 && $0 < doc.pageCount }
        guard !valid.isEmpty else { return [] }

        if separateFiles {
            var outputs: [URL] = []
            for idx in valid {
                let single = PDFDocument()
                if let p = doc.page(at: idx) {
                    single.insert(p, at: 0)
                    let out = SafeFileOutput.uniqueURL(near: url, suffix: "page_\(idx + 1)", newExtension: "pdf")
                    if single.write(to: out) { outputs.append(out) }
                }
            }
            return outputs
        } else {
            let subset = PDFDocument()
            for idx in valid {
                if let p = doc.page(at: idx) {
                    subset.insert(p, at: subset.pageCount)
                }
            }
            let out = SafeFileOutput.uniqueURL(near: url, suffix: "extracted", newExtension: "pdf")
            guard subset.write(to: out) else {
                throw NSError(domain: "LumaRing.PDF", code: 3, userInfo: [NSLocalizedDescriptionKey: "Failed to write split PDF"])
            }
            return [out]
        }
    }

    static func organize(url: URL, operations: [(pageIndex: Int, rotationDelta: Int)], output: URL) throws {
        guard let doc = PDFDocument(url: url) else {
            throw NSError(domain: "LumaRing.PDF", code: 4, userInfo: [NSLocalizedDescriptionKey: "Unable to open PDF"])
        }
        let outDoc = PDFDocument()
        for op in operations {
            if let page = doc.page(at: op.pageIndex), let copy = page.copy() as? PDFPage {
                copy.rotation = (copy.rotation + op.rotationDelta) % 360
                outDoc.insert(copy, at: outDoc.pageCount)
            }
        }
        guard outDoc.write(to: output) else {
            throw NSError(domain: "LumaRing.PDF", code: 5, userInfo: [NSLocalizedDescriptionKey: "Failed to save organized PDF"])
        }
    }

    static func compress(url: URL, preset: PDFCompressionPreset, output: URL) throws {
        guard let doc = PDFDocument(url: url), doc.pageCount > 0 else {
            throw NSError(domain: "LumaRing.PDF", code: 6, userInfo: [NSLocalizedDescriptionKey: "Unable to open PDF"])
        }
        let scale = preset.dpi / 72.0
        guard let consumer = CGDataConsumer(url: output as CFURL) else {
            throw NSError(domain: "LumaRing.PDF", code: 7, userInfo: [NSLocalizedDescriptionKey: "Cannot create output PDF"])
        }
        var mediaBox = doc.page(at: 0)?.bounds(for: .mediaBox) ?? CGRect(x: 0, y: 0, width: 612, height: 792)
        guard let pdfCtx = CGContext(consumer: consumer, mediaBox: &mediaBox, nil) else {
            throw NSError(domain: "LumaRing.PDF", code: 8, userInfo: [NSLocalizedDescriptionKey: "Cannot create PDF context"])
        }

        for i in 0..<doc.pageCount {
            guard let page = doc.page(at: i) else { continue }
            var box = page.bounds(for: .mediaBox)
            let pxW = max(1, Int(box.width * scale))
            let pxH = max(1, Int(box.height * scale))
            let cs = CGColorSpaceCreateDeviceRGB()
            if let bmp = CGContext(data: nil, width: pxW, height: pxH, bitsPerComponent: 8, bytesPerRow: 0, space: cs, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) {
                bmp.setFillColor(CGColor.white)
                bmp.fill(CGRect(x: 0, y: 0, width: pxW, height: pxH))
                bmp.scaleBy(x: scale, y: scale)
                page.draw(with: .mediaBox, to: bmp)
                if let cg = bmp.makeImage(),
                   let jpegData = ImageProcessor.encode(cg, format: .jpg, quality: preset.jpegQuality),
                   let provider = CGDataProvider(data: jpegData as CFData),
                   let recompressed = CGImage(jpegDataProviderSource: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent) {
                    pdfCtx.beginPage(mediaBox: &box)
                    pdfCtx.draw(recompressed, in: box)
                    pdfCtx.endPage()
                }
            }
        }
        pdfCtx.closePDF()
    }

    static func estimateCompressedSize(url: URL, preset: PDFCompressionPreset) -> Int64 {
        let tmp = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("luma_pdf_est_\(UUID().uuidString).pdf")
        defer { try? FileManager.default.removeItem(at: tmp) }
        do {
            try compress(url: url, preset: preset, output: tmp)
            return SafeFileOutput.fileSize(at: tmp)
        } catch {
            return SafeFileOutput.fileSize(at: url)
        }
    }

    static func addPassword(url: URL, password: String, output: URL) throws {
        guard let doc = PDFDocument(url: url) else {
            throw NSError(domain: "LumaRing.PDF", code: 9, userInfo: [NSLocalizedDescriptionKey: "Unable to open PDF"])
        }
        let options: [PDFDocumentWriteOption: Any] = [
            .userPasswordOption: password,
            .ownerPasswordOption: password
        ]
        guard doc.write(to: output, withOptions: options) else {
            throw NSError(domain: "LumaRing.PDF", code: 10, userInfo: [NSLocalizedDescriptionKey: "Failed to encrypt PDF"])
        }
    }

    static func removePassword(url: URL, password: String, output: URL) throws {
        guard let doc = PDFDocument(url: url) else {
            throw NSError(domain: "LumaRing.PDF", code: 11, userInfo: [NSLocalizedDescriptionKey: "Unable to open PDF"])
        }
        if doc.isLocked {
            guard doc.unlock(withPassword: password) else {
                throw NSError(domain: "LumaRing.PDF", code: 12, userInfo: [NSLocalizedDescriptionKey: "Incorrect password"])
            }
        }
        // Create a fresh unencrypted PDFDocument copying every page so encryption flags are cleared
        let cleanDoc = PDFDocument()
        for i in 0..<doc.pageCount {
            if let page = doc.page(at: i) {
                cleanDoc.insert(page, at: cleanDoc.pageCount)
            }
        }
        guard cleanDoc.write(to: output) else {
            throw NSError(domain: "LumaRing.PDF", code: 13, userInfo: [NSLocalizedDescriptionKey: "Failed to save unlocked PDF"])
        }
    }

    static func addPageNumbers(url: URL, position: PageNumberPosition, format: PageNumberFormat, output: URL) throws {
        guard let doc = PDFDocument(url: url), doc.pageCount > 0 else {
            throw NSError(domain: "LumaRing.PDF", code: 14, userInfo: [NSLocalizedDescriptionKey: "Unable to open PDF"])
        }
        guard let consumer = CGDataConsumer(url: output as CFURL) else { return }
        var firstBox = doc.page(at: 0)?.bounds(for: .mediaBox) ?? CGRect(x: 0, y: 0, width: 612, height: 792)
        guard let pdfCtx = CGContext(consumer: consumer, mediaBox: &firstBox, nil) else { return }

        let total = doc.pageCount
        for i in 0..<total {
            guard let page = doc.page(at: i) else { continue }
            var box = page.bounds(for: .mediaBox)
            pdfCtx.beginPage(mediaBox: &box)
            page.draw(with: .mediaBox, to: pdfCtx)

            let label: String
            switch format {
            case .numberOnly: label = "\(i + 1)"
            case .ofTotal: label = "\(i + 1) / \(total)"
            case .pageWord: label = "Стр. \(i + 1)"
            }

            let nsCtx = NSGraphicsContext(cgContext: pdfCtx, flipped: false)
            NSGraphicsContext.saveGraphicsState()
            NSGraphicsContext.current = nsCtx
            let attrs: [NSAttributedString.Key: Any] = [
                .font: NSFont.systemFont(ofSize: 11, weight: .medium),
                .foregroundColor: NSColor.darkGray
            ]
            let textSize = (label as NSString).size(withAttributes: attrs)
            let margin: CGFloat = 24
            let pt: CGPoint
            switch position {
            case .bottomCenter: pt = CGPoint(x: box.midX - textSize.width / 2, y: box.minY + margin)
            case .bottomRight: pt = CGPoint(x: box.maxX - textSize.width - margin, y: box.minY + margin)
            case .bottomLeft: pt = CGPoint(x: box.minX + margin, y: box.minY + margin)
            case .topRight: pt = CGPoint(x: box.maxX - textSize.width - margin, y: box.maxY - textSize.height - margin)
            }
            (label as NSString).draw(at: pt, withAttributes: attrs)
            NSGraphicsContext.restoreGraphicsState()
            pdfCtx.endPage()
        }
        pdfCtx.closePDF()
    }

    static func pagesToImages(url: URL, format: ImageFormat = .png, dpi: CGFloat = 150) throws -> [URL] {
        guard let doc = PDFDocument(url: url), doc.pageCount > 0 else { return [] }
        let scale = dpi / 72.0
        var outputs: [URL] = []
        for i in 0..<doc.pageCount {
            guard let page = doc.page(at: i) else { continue }
            let box = page.bounds(for: .mediaBox)
            let w = max(1, Int(box.width * scale))
            let h = max(1, Int(box.height * scale))
            let cs = CGColorSpaceCreateDeviceRGB()
            if let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0, space: cs, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) {
                ctx.setFillColor(CGColor.white)
                ctx.fill(CGRect(x: 0, y: 0, width: w, height: h))
                ctx.scaleBy(x: scale, y: scale)
                page.draw(with: .mediaBox, to: ctx)
                if let cg = ctx.makeImage(), let data = ImageProcessor.encode(cg, format: format, quality: 0.92) {
                    let out = SafeFileOutput.uniqueURL(near: url, suffix: "page_\(i + 1)", newExtension: format.fileExtension)
                    try data.write(to: out)
                    outputs.append(out)
                }
            }
        }
        return outputs
    }

    static func copyAllText(url: URL) -> (text: String, charCount: Int) {
        guard let doc = PDFDocument(url: url) else { return ("", 0) }
        let full = doc.string ?? ""
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(full, forType: .string)
        return (full, full.count)
    }

    static func makeSearchableOCR(url: URL, output: URL, progress: @escaping (Double) -> Void) async throws {
        guard let doc = PDFDocument(url: url), doc.pageCount > 0 else {
            throw NSError(domain: "LumaRing.PDF", code: 20, userInfo: [NSLocalizedDescriptionKey: "Unable to open PDF"])
        }
        guard let consumer = CGDataConsumer(url: output as CFURL) else { return }
        var firstBox = doc.page(at: 0)?.bounds(for: .mediaBox) ?? CGRect(x: 0, y: 0, width: 612, height: 792)
        guard let pdfCtx = CGContext(consumer: consumer, mediaBox: &firstBox, nil) else { return }

        let total = doc.pageCount
        let scale: CGFloat = 2.0

        for i in 0..<total {
            guard let page = doc.page(at: i) else { continue }
            var box = page.bounds(for: .mediaBox)
            let w = max(1, Int(box.width * scale))
            let h = max(1, Int(box.height * scale))
            let cs = CGColorSpaceCreateDeviceRGB()

            var observations: [VNRecognizedTextObservation] = []
            if let bmp = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0, space: cs, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) {
                bmp.setFillColor(CGColor.white)
                bmp.fill(CGRect(x: 0, y: 0, width: w, height: h))
                bmp.scaleBy(x: scale, y: scale)
                page.draw(with: .mediaBox, to: bmp)
                if let cg = bmp.makeImage() {
                    let req = VNRecognizeTextRequest()
                    req.recognitionLevel = .accurate
                    req.recognitionLanguages = ["en-US", "ru-RU"]
                    let handler = VNImageRequestHandler(cgImage: cg, options: [:])
                    try? handler.perform([req])
                    observations = req.results ?? []
                }
            }

            pdfCtx.beginPage(mediaBox: &box)
            page.draw(with: .mediaBox, to: pdfCtx)

            // Draw invisible searchable text layer matching Vision bounding boxes
            pdfCtx.saveGState()
            pdfCtx.setTextDrawingMode(.invisible)
            for obs in observations {
                guard let candidate = obs.topCandidates(1).first else { continue }
                let str = candidate.string
                let r = obs.boundingBox
                let x = box.origin.x + r.origin.x * box.width
                let y = box.origin.y + r.origin.y * box.height
                let fontSize = max(6, r.height * box.height * 0.85)
                let font = CTFontCreateWithName("Helvetica" as CFString, fontSize, nil)
                let attrs: [NSAttributedString.Key: Any] = [
                    NSAttributedString.Key(kCTFontAttributeName as String): font
                ]
                let attrStr = NSAttributedString(string: str, attributes: attrs)
                let line = CTLineCreateWithAttributedString(attrStr)
                pdfCtx.textPosition = CGPoint(x: x, y: y)
                CTLineDraw(line, pdfCtx)
            }
            pdfCtx.restoreGState()
            pdfCtx.endPage()

            progress(Double(i + 1) / Double(total))
        }
        pdfCtx.closePDF()
    }

    static func exportText(from url: URL, format: String) throws -> URL {
        guard let doc = PDFDocument(url: url) else {
            throw NSError(domain: "LumaRing.PDF", code: 21, userInfo: [NSLocalizedDescriptionKey: "Unable to open PDF"])
        }
        let text = doc.string ?? ""
        if format == "txt" {
            let out = SafeFileOutput.uniqueURL(near: url, suffix: "", newExtension: "txt")
            try text.write(to: out, atomically: true, encoding: .utf8)
            return out
        }
        let tmpTxt = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("luma_pdf_\(UUID().uuidString).txt")
        defer { try? FileManager.default.removeItem(at: tmpTxt) }
        try text.write(to: tmpTxt, atomically: true, encoding: .utf8)
        let out = SafeFileOutput.uniqueURL(near: url, suffix: "", newExtension: format)
        let res = SafeFileOutput.runProcess(executable: "/usr/bin/textutil", arguments: ["-convert", format, tmpTxt.path, "-output", out.path])
        if res.status != 0 {
            throw NSError(domain: "LumaRing.PDF", code: 22, userInfo: [NSLocalizedDescriptionKey: res.stderr.isEmpty ? "Conversion failed" : res.stderr])
        }
        return out
    }

    static func convertDocumentToPDF(url: URL) throws -> URL {
        let ext = url.pathExtension.lowercased()
        let out = SafeFileOutput.uniqueURL(near: url, suffix: "", newExtension: "pdf")

        let attrString: NSAttributedString
        if ["rtf", "rtfd", "doc", "docx", "html", "htm", "odt"].contains(ext) {
            attrString = try NSAttributedString(url: url, options: [:], documentAttributes: nil)
        } else {
            let raw = (try? String(contentsOf: url, encoding: .utf8)) ?? ""
            attrString = NSAttributedString(string: raw, attributes: [
                .font: NSFont.systemFont(ofSize: 12),
                .foregroundColor: NSColor.black
            ])
        }

        // Render attributed string to multi-page PDF via CoreText
        let pageRect = CGRect(x: 0, y: 0, width: 612, height: 792)
        let insetRect = pageRect.insetBy(dx: 48, dy: 54)
        let framesetter = CTFramesetterCreateWithAttributedString(attrString)
        guard let consumer = CGDataConsumer(url: out as CFURL) else {
            throw NSError(domain: "LumaRing.PDF", code: 23, userInfo: [NSLocalizedDescriptionKey: "Cannot create PDF output"])
        }
        var mediaBox = pageRect
        guard let ctx = CGContext(consumer: consumer, mediaBox: &mediaBox, nil) else {
            throw NSError(domain: "LumaRing.PDF", code: 24, userInfo: [NSLocalizedDescriptionKey: "Cannot create PDF context"])
        }

        var currentIndex = 0
        let length = attrString.length
        if length == 0 {
            ctx.beginPage(mediaBox: &mediaBox)
            ctx.endPage()
        } else {
            while currentIndex < length {
                ctx.beginPage(mediaBox: &mediaBox)
                let path = CGPath(rect: insetRect, transform: nil)
                let frame = CTFramesetterCreateFrame(framesetter, CFRangeMake(currentIndex, 0), path, nil)
                CTFrameDraw(frame, ctx)
                let visible = CTFrameGetVisibleStringRange(frame)
                ctx.endPage()
                if visible.length <= 0 { break }
                currentIndex += visible.length
            }
        }
        ctx.closePDF()
        return out
    }
}
