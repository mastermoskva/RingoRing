import AppKit
import CoreImage
import CoreImage.CIFilterBuiltins
import Foundation
import NaturalLanguage
import Vision

enum SensitiveKind: String, CaseIterable, Identifiable {
    case face = "Лица"
    case name = "Имена"
    case phone = "Телефоны"
    case address = "Адреса"
    case card = "Карты"

    var id: String { rawValue }

    var sfSymbol: String {
        switch self {
        case .face: return "face.smiling"
        case .name: return "person.text.rectangle"
        case .phone: return "phone"
        case .address: return "mappin.and.ellipse"
        case .card: return "creditcard"
        }
    }
}

enum RedactionStyle: String, CaseIterable, Identifiable {
    case blur = "Размытие"
    case blackBar = "Чёрный блок"
    case pixelate = "Пиксели"

    var id: String { rawValue }
}

struct SensitiveDetection: Identifiable, Equatable {
    let id: UUID = UUID()
    let kind: SensitiveKind
    /// Normalized rect in SwiftUI top-left coordinates (0...1)
    let normalizedRect: CGRect
    let label: String
    var isEnabled: Bool = true
}

enum ShareSafelyEngine {
    static func scan(cgImage: CGImage) async throws -> [SensitiveDetection] {
        var found: [SensitiveDetection] = []

        // 1. Face detection
        let faceRequest = VNDetectFaceRectanglesRequest()
        let textRequest = VNRecognizeTextRequest()
        textRequest.recognitionLevel = .accurate
        textRequest.recognitionLanguages = ["en-US", "ru-RU"]
        textRequest.usesLanguageCorrection = true

        let handler = VNImageRequestHandler(cgImage: cgImage, options: [:])
        try handler.perform([faceRequest, textRequest])

        for face in faceRequest.results ?? [] {
            let box = flipVisionBox(face.boundingBox).insetBy(dx: -0.008, dy: -0.008)
            found.append(SensitiveDetection(kind: .face, normalizedRect: clampNormalized(box), label: "Face"))
        }

        // 2. Text entity detection
        let phoneAndAddressDetector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.phoneNumber.rawValue | NSTextCheckingResult.CheckingType.address.rawValue)
        let cardRegex = try? NSRegularExpression(pattern: #"(?:\d[ -]*?){13,19}"#)
        let emailRegex = try? NSRegularExpression(pattern: #"[A-Z0-9._%+-]+@[A-Z0-9.-]+\.[A-Z]{2,}"#, options: [.caseInsensitive])
        let phoneFallbackRegex = try? NSRegularExpression(pattern: #"(?:\+?\d{1,3}[\s.-]?)?(?:\(?\d{3}\)?[\s.-]?)\d{3}[\s.-]?\d{2,4}(?:[\s.-]?\d{2})?"#)

        for obs in textRequest.results ?? [] {
            guard let top = obs.topCandidates(1).first else { continue }
            let str = top.string
            let fullNSRange = NSRange(str.startIndex..<str.endIndex, in: str)

            func addRange(_ nsRange: NSRange, kind: SensitiveKind) {
                guard let swiftRange = Range(nsRange, in: str) else { return }
                let snippet = String(str[swiftRange]).trimmingCharacters(in: .whitespacesAndNewlines)
                guard !snippet.isEmpty else { return }
                if let box = try? top.boundingBox(for: swiftRange)?.boundingBox {
                    let flipped = clampNormalized(flipVisionBox(box).insetBy(dx: -0.005, dy: -0.004))
                    if !found.contains(where: { $0.kind == kind && $0.normalizedRect.intersects(flipped) && $0.label == snippet }) {
                        found.append(SensitiveDetection(kind: kind, normalizedRect: flipped, label: snippet))
                    }
                }
            }

            // Bank cards (Luhn verified or 16-digit grouped)
            if let matches = cardRegex?.matches(in: str, range: fullNSRange) {
                for m in matches {
                    if let r = Range(m.range, in: str) {
                        let digits = str[r].filter(\.isNumber)
                        if digits.count >= 13 && digits.count <= 19 && (passesLuhn(digits) || digits.count == 16) {
                            addRange(m.range, kind: .card)
                        }
                    }
                }
            }

            // Phones & Addresses via NSDataDetector
            if let matches = phoneAndAddressDetector?.matches(in: str, range: fullNSRange) {
                for m in matches {
                    if m.resultType == .phoneNumber {
                        addRange(m.range, kind: .phone)
                    } else if m.resultType == .address {
                        addRange(m.range, kind: .address)
                    }
                }
            }

            // Fallback phone pattern
            if let matches = phoneFallbackRegex?.matches(in: str, range: fullNSRange) {
                for m in matches {
                    if let r = Range(m.range, in: str) {
                        let digits = str[r].filter(\.isNumber)
                        if digits.count >= 10 && digits.count <= 12 {
                            addRange(m.range, kind: .phone)
                        }
                    }
                }
            }

            // Emails (treated as address/contact)
            if let matches = emailRegex?.matches(in: str, range: fullNSRange) {
                for m in matches {
                    addRange(m.range, kind: .address)
                }
            }

            // Personal names via NaturalLanguage
            let tagger = NLTagger(tagSchemes: [.nameType])
            tagger.string = str
            tagger.enumerateTags(in: str.startIndex..<str.endIndex, unit: .word, scheme: .nameType, options: [.omitWhitespace, .omitPunctuation, .joinNames]) { tag, range in
                if tag == .personalName {
                    let word = String(str[range])
                    if word.count >= 3 {
                        addRange(NSRange(range, in: str), kind: .name)
                    }
                }
                return true
            }
        }

        return found
    }

    static func renderSafeImage(source: CGImage, detections: [SensitiveDetection], style: RedactionStyle) -> CGImage? {
        let active = detections.filter(\.isEnabled)
        if active.isEmpty { return source }

        let w = CGFloat(source.width)
        let h = CGFloat(source.height)
        let cs = CGColorSpaceCreateDeviceRGB()

        guard let ctx = CGContext(
            data: nil,
            width: source.width,
            height: source.height,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: cs,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return nil }

        ctx.draw(source, in: CGRect(x: 0, y: 0, width: w, height: h))

        let baseCI = CIImage(cgImage: source)
        let filteredCG: CGImage?
        switch style {
        case .blur:
            let filter = CIFilter.gaussianBlur()
            filter.inputImage = baseCI.clampedToExtent()
            filter.radius = Float(max(12, min(w, h) * 0.022))
            filteredCG = filter.outputImage.flatMap { ImageProcessor.ciContext.createCGImage($0, from: baseCI.extent) }
        case .pixelate:
            let filter = CIFilter.pixellate()
            filter.inputImage = baseCI
            filter.scale = Float(max(14, min(w, h) * 0.024))
            filteredCG = filter.outputImage.flatMap { ImageProcessor.ciContext.createCGImage($0, from: baseCI.extent) }
        case .blackBar:
            filteredCG = nil
        }

        for item in active {
            let rx = item.normalizedRect.origin.x * w
            let ry = (1.0 - item.normalizedRect.origin.y - item.normalizedRect.height) * h
            let rw = item.normalizedRect.width * w
            let rh = item.normalizedRect.height * h
            let rect = CGRect(x: rx, y: ry, width: rw, height: rh)
            let corner = item.kind == .face ? min(rw, rh) * 0.35 : min(rw, rh) * 0.18

            ctx.saveGState()
            let clip = CGPath(roundedRect: rect, cornerWidth: corner, cornerHeight: corner, transform: nil)
            ctx.addPath(clip)
            ctx.clip()

            if style == .blackBar {
                ctx.setFillColor(CGColor(red: 0.07, green: 0.07, blue: 0.08, alpha: 1.0))
                ctx.fill(rect)
            } else if let fcg = filteredCG {
                ctx.draw(fcg, in: CGRect(x: 0, y: 0, width: w, height: h))
            }
            ctx.restoreGState()
        }

        return ctx.makeImage()
    }

    static func passesLuhn(_ digits: String) -> Bool {
        var sum = 0
        let reversed = digits.reversed().compactMap { Int(String($0)) }
        guard reversed.count == digits.count else { return false }
        for (idx, d) in reversed.enumerated() {
            if idx % 2 == 1 {
                let doubled = d * 2
                sum += doubled > 9 ? doubled - 9 : doubled
            } else {
                sum += d
            }
        }
        return sum % 10 == 0
    }

    private static func flipVisionBox(_ box: CGRect) -> CGRect {
        CGRect(x: box.origin.x, y: 1.0 - box.origin.y - box.height, width: box.width, height: box.height)
    }

    private static func clampNormalized(_ rect: CGRect) -> CGRect {
        let x = max(0, min(1, rect.origin.x))
        let y = max(0, min(1, rect.origin.y))
        let w = max(0.01, min(1 - x, rect.width))
        let h = max(0.01, min(1 - y, rect.height))
        return CGRect(x: x, y: y, width: w, height: h)
    }
}
