import AppKit
import Foundation
import SwiftUI

/// Renders a dark-mode, seamless-looping 60fps showcase motion animation tailored
/// for the dark landing page (`#08090c`), featuring 8 rich real-world use cases,
/// centered-to-split choreography, Bezier energy tethers, 3D glass perspective,
/// specular sweeps, completion particle bursts, and 100% seamless loop math.
@MainActor
enum WebMotionRenderer {
    static let width: Int = 1440
    static let height: Int = 810
    static let fps: Int = 60
    static let durationSeconds: Double = 30.0

    // Scene boundaries (8 scenes, total 30.0s):
    // 0: 0.0  ..< 3.8  (3.8s) Photo Conversion (HEIC -> WebP)
    // 1: 3.8  ..< 7.4  (3.6s) AI Background Removal (Vision)
    // 2: 7.4  ..< 11.2 (3.8s) Video Compression & 2x Speed (HEVC hvc1)
    // 3: 11.2 ..< 15.0 (3.8s) PDF Calligraphic Signature + Vision OCR
    // 4: 15.0 ..< 18.6 (3.6s) Share Safely Privacy Redaction (hand.raised)
    // 5: 18.6 ..< 22.0 (3.4s) Smart Folder Organize & ZIP Archive
    // 6: 22.0 ..< 25.8 (3.8s) Starter Ring ⌥⌘ + Floating Mac Utilities
    // 7: 25.8 ..< 30.0 (4.2s) 5 Ring Styles Showcase + Clean Mascot Finale
    static let sceneStarts: [Double] = [0.0, 3.8, 7.4, 11.2, 15.0, 18.6, 22.0, 25.8, 30.0]

    /// Renders 16 representative keyframes (2 per scene) for rapid visual QA.
    static func renderKeyframes(to dirPath: String) {
        let fm = FileManager.default
        try? fm.createDirectory(atPath: dirPath, withIntermediateDirectories: true)

        let timestamps: [(String, Double)] = [
            ("kf_01_s1_hover", 0.95),
            ("kf_02_s1_done", 3.10),
            ("kf_03_s2_scan", 5.85),
            ("kf_04_s2_done", 6.75),
            ("kf_05_s3_hover", 8.20),
            ("kf_06_s3_proc", 10.35),
            ("kf_07_s4_draw", 13.05),
            ("kf_08_s4_ocr", 14.25),
            ("kf_09_s5_hover", 15.85),
            ("kf_10_s5_redact", 17.65),
            ("kf_11_s6_sort", 20.85),
            ("kf_12_s7_utils1", 23.45),
            ("kf_13_s7_utils2", 24.95),
            ("kf_14_s8_styles", 27.25),
            ("kf_15_s8_clean_gap", 28.30),
            ("kf_16_s8_finale", 29.15)
        ]

        for (name, t) in timestamps {
            let view = WebMotionStageView(t: t)
                .frame(width: CGFloat(width), height: CGFloat(height))
            let renderer = ImageRenderer(content: view)
            renderer.scale = 1.0
            renderer.proposedSize = ProposedViewSize(width: CGFloat(width), height: CGFloat(height))
            guard let cgImg = renderer.cgImage else { continue }
            let rep = NSBitmapImageRep(cgImage: cgImg)
            if let png = rep.representation(using: .png, properties: [:]) {
                let outURL = URL(fileURLWithPath: dirPath).appendingPathComponent("\(name).png")
                try? png.write(to: outURL)
            }
        }
        print("Rendered \(timestamps.count) keyframes to \(dirPath)")
    }

    /// Streams all 1,800 raw BGRA frames into ffmpeg for a sharp 60fps web MP4 + poster JPG.
    static func render(to outputMP4Path: String, posterPath: String? = nil) {
        let totalFrames = Int(durationSeconds * Double(fps))
        let bytesPerFrame = width * height * 4
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        let bitmapInfo = CGBitmapInfo.byteOrder32Little.rawValue | CGImageAlphaInfo.premultipliedFirst.rawValue

        if let posterPath {
            let posterView = WebMotionStageView(t: 3.10)
                .frame(width: CGFloat(width), height: CGFloat(height))
            let posterRenderer = ImageRenderer(content: posterView)
            posterRenderer.scale = 1.0
            posterRenderer.proposedSize = ProposedViewSize(width: CGFloat(width), height: CGFloat(height))
            if let cgImg = posterRenderer.cgImage {
                let rep = NSBitmapImageRep(cgImage: cgImg)
                if let jpg = rep.representation(using: .jpeg, properties: [.compressionFactor: 0.90]) {
                    try? jpg.write(to: URL(fileURLWithPath: posterPath))
                }
            }
        }

        let ffmpegPath = "/opt/homebrew/bin/ffmpeg"
        let process = Process()
        process.executableURL = URL(fileURLWithPath: ffmpegPath)
        process.arguments = [
            "-y",
            "-f", "rawvideo",
            "-vcodec", "rawvideo",
            "-pix_fmt", "bgra",
            "-s", "\(width)x\(height)",
            "-r", "\(fps)",
            "-i", "pipe:0",
            "-c:v", "libx264",
            "-preset", "slow",
            "-crf", "21",
            "-pix_fmt", "yuv420p",
            "-profile:v", "high",
            "-level", "4.1",
            "-tag:v", "avc1",
            "-an",
            "-movflags", "+faststart",
            outputMP4Path
        ]

        let pipe = Pipe()
        process.standardInput = pipe
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice

        do {
            try process.run()
        } catch {
            fputs("Failed to launch ffmpeg: \(error)\n", stderr)
            exit(1)
        }

        let stdinHandle = pipe.fileHandleForWriting
        let buffer = UnsafeMutableRawPointer.allocate(byteCount: bytesPerFrame, alignment: 64)
        defer { buffer.deallocate() }

        guard let ctx = CGContext(
            data: buffer,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: width * 4,
            space: colorSpace,
            bitmapInfo: bitmapInfo
        ) else {
            fputs("Failed to create CGContext\n", stderr)
            exit(1)
        }

        let startWall = Date()
        for frame in 0..<totalFrames {
            let t = Double(frame) / Double(fps)
            autoreleasepool {
                let view = WebMotionStageView(t: t)
                    .frame(width: CGFloat(width), height: CGFloat(height))
                let renderer = ImageRenderer(content: view)
                renderer.scale = 1.0
                renderer.proposedSize = ProposedViewSize(width: CGFloat(width), height: CGFloat(height))

                if let cgImage = renderer.cgImage {
                    ctx.clear(CGRect(x: 0, y: 0, width: width, height: height))
                    ctx.draw(cgImage, in: CGRect(x: 0, y: 0, width: width, height: height))
                    let data = Data(bytesNoCopy: buffer, count: bytesPerFrame, deallocator: .none)
                    try? stdinHandle.write(contentsOf: data)
                }
            }

            if frame % 120 == 0 || frame == totalFrames - 1 {
                let elapsed = Date().timeIntervalSince(startWall)
                let pct = Int(Double(frame + 1) / Double(totalFrames) * 100)
                print(String(format: "[WebMotion] Frame %d/%d (%d%%) — %.1fs", frame + 1, totalFrames, pct, elapsed))
                fflush(stdout)
            }
        }

        try? stdinHandle.close()
        process.waitUntilExit()
        print("[WebMotion] Done -> \(outputMP4Path) (exit=\(process.terminationStatus))")
    }
}

// MARK: - Math, Curves & Exact Ring Geometry

private enum WebEase {
    static func clamp(_ x: Double, _ lo: Double = 0, _ hi: Double = 1) -> Double {
        max(lo, min(hi, x))
    }

    static func progress(_ t: Double, from a: Double, to b: Double) -> Double {
        guard b > a else { return t >= b ? 1 : 0 }
        return clamp((t - a) / (b - a))
    }

    static func outCubic(_ x: Double) -> Double {
        let p = clamp(x)
        return 1 - pow(1 - p, 3)
    }

    static func inOutCubic(_ x: Double) -> Double {
        let p = clamp(x)
        return p < 0.5 ? 4 * p * p * p : 1 - pow(-2 * p + 2, 3) / 2
    }

    static func outExpo(_ x: Double) -> Double {
        let p = clamp(x)
        return p >= 1 ? 1 : 1 - pow(2, -10 * p)
    }

    static func spring(_ x: Double) -> Double {
        let p = clamp(x)
        if p <= 0 { return 0 }
        if p >= 1 { return 1 }
        return 1 - exp(-6.8 * p) * cos(11.5 * p)
    }

    static func smoothstep(_ t: Double, from a: Double, to b: Double) -> Double {
        let p = progress(t, from: a, to: b)
        return p * p * (3 - 2 * p)
    }

    static func quadBezier(p0: CGPoint, p1: CGPoint, p2: CGPoint, u: Double) -> CGPoint {
        let t = CGFloat(clamp(u))
        let inv = 1 - t
        return CGPoint(
            x: inv * inv * p0.x + 2 * inv * t * p1.x + t * t * p2.x,
            y: inv * inv * p0.y + 2 * inv * t * p1.y + t * t * p2.y
        )
    }

    static func lerp(_ a: Double, _ b: Double, _ u: Double) -> Double {
        a + (b - a) * clamp(u)
    }

    /// Exact unscaled icon orbit radius matching RingOverlayView.swift
    static func iconRadius(for style: RingStyle, isHovered: Bool = true) -> CGFloat {
        switch style {
        case .ring: return 86
        case .solar: return 94
        case .glass: return 88
        case .liquid: return isHovered ? 92 : 86
        case .mono: return 90
        }
    }

    /// Exact canvas coordinate of slice icon center after scaling RingOverlayView
    static func iconWorldPoint(
        style: RingStyle,
        index: Int,
        count: Int,
        ringCenter: CGPoint,
        scale: CGFloat,
        isHovered: Bool = true
    ) -> CGPoint {
        let r = iconRadius(for: style, isHovered: isHovered) * scale
        return RingAngleMath.iconPosition(index: index, count: count, radius: r, center: ringCenter)
    }
}

private struct RGBTriple {
    let r: Double
    let g: Double
    let b: Double

    var color: Color { Color(red: r, green: g, blue: b) }

    static func lerp(_ a: RGBTriple, _ b: RGBTriple, _ u: Double) -> RGBTriple {
        let p = WebEase.clamp(u)
        return RGBTriple(
            r: a.r + (b.r - a.r) * p,
            g: a.g + (b.g - a.g) * p,
            b: a.b + (b.b - a.b) * p
        )
    }
}

// MARK: - Main Stage View (1440 × 810, Seamless 30.0s Loop)

private struct WebMotionStageView: View {
    let t: Double

    private static let sceneTitles: [String] = [
        "Конвертация фото",
        "Удаление фона AI",
        "Сжатие видео HEVC",
        "Подпись PDF и OCR",
        "Поделиться безопасно",
        "Порядок и ZIP-архив",
        "Быстрые утилиты Mac",
        "5 стилей кольца"
    ]

    private static let primaryRGBs: [RGBTriple] = [
        RGBTriple(r: 1.00, g: 0.62, b: 0.04), // 0: Photo Orange
        RGBTriple(r: 0.16, g: 0.85, b: 0.68), // 1: BG Remove Mint/Emerald
        RGBTriple(r: 0.45, g: 0.65, b: 1.00), // 2: Video Sky Blue
        RGBTriple(r: 0.96, g: 0.78, b: 0.34), // 3: PDF Gold
        RGBTriple(r: 0.22, g: 0.74, b: 0.98), // 4: Privacy Cyan
        RGBTriple(r: 0.68, g: 0.52, b: 1.00), // 5: Organize Violet
        RGBTriple(r: 0.62, g: 0.90, b: 0.24), // 6: Starter Lime
        RGBTriple(r: 1.00, g: 0.66, b: 0.16)  // 7: Styles Amber -> loops to 0
    ]

    private static let secondaryRGBs: [RGBTriple] = [
        RGBTriple(r: 0.98, g: 0.44, b: 0.52), // 0: Coral
        RGBTriple(r: 0.22, g: 0.58, b: 0.98), // 1: Blue
        RGBTriple(r: 0.20, g: 0.84, b: 0.56), // 2: Emerald
        RGBTriple(r: 0.44, g: 0.56, b: 0.98), // 3: Indigo
        RGBTriple(r: 0.52, g: 0.42, b: 0.98), // 4: Purple
        RGBTriple(r: 0.26, g: 0.78, b: 0.92), // 5: Cyan
        RGBTriple(r: 0.72, g: 0.45, b: 0.98), // 6: Violet
        RGBTriple(r: 0.98, g: 0.44, b: 0.52)  // 7: Coral -> seamless loop to 0!
    ]

    private var sceneIndex: Int {
        let starts = WebMotionRenderer.sceneStarts
        for i in 0..<(starts.count - 1) {
            if t < starts[i + 1] { return i }
        }
        return starts.count - 2
    }

    private var sceneLocalT: Double {
        t - WebMotionRenderer.sceneStarts[sceneIndex]
    }

    private var sceneDuration: Double {
        let starts = WebMotionRenderer.sceneStarts
        return starts[sceneIndex + 1] - starts[sceneIndex]
    }

    /// Smooth crossfaded RGB glow colors across every scene boundary & 30.0s -> 0.0s loop
    private var smoothGlows: (Color, Color) {
        let idx = sceneIndex
        let starts = WebMotionRenderer.sceneStarts
        let dur = starts[idx + 1] - starts[idx]
        let localT = t - starts[idx]
        let blendWindow = 0.65

        let curP = Self.primaryRGBs[idx]
        let curS = Self.secondaryRGBs[idx]

        if localT > dur - blendWindow {
            let nextIdx = (idx + 1) % Self.primaryRGBs.count
            let u = WebEase.smoothstep(localT, from: dur - blendWindow, to: dur)
            return (
                RGBTriple.lerp(curP, Self.primaryRGBs[nextIdx], u).color,
                RGBTriple.lerp(curS, Self.secondaryRGBs[nextIdx], u).color
            )
        }
        return (curP.color, curS.color)
    }

    var body: some View {
        let (pGlow, sGlow) = smoothGlows

        ZStack {
            // 1. Deep studio dark background matching #08090c
            Color(red: 0.031, green: 0.035, blue: 0.047)

            // 2. Seamless periodic volumetric glow orbs (exact 2π periodicity over 30s)
            seamlessAmbientBackdrop(primary: pGlow, secondary: sGlow)

            // 3. Subtle architectural dot grid + periodic drifting luminous motes
            seamlessGridAndMotes

            // 4. Active scene content (8 showcase scenes)
            Group {
                switch sceneIndex {
                case 0:
                    WebScene1PhotoConvert(localT: sceneLocalT, duration: sceneDuration)
                case 1:
                    WebScene2RemoveBg(localT: sceneLocalT, duration: sceneDuration)
                case 2:
                    WebScene3VideoCompress(localT: sceneLocalT, duration: sceneDuration)
                case 3:
                    WebScene4PDFSignOCR(localT: sceneLocalT, duration: sceneDuration)
                case 4:
                    WebScene5ShareSafely(localT: sceneLocalT, duration: sceneDuration)
                case 5:
                    WebScene6OrganizeZip(localT: sceneLocalT, duration: sceneDuration)
                case 6:
                    WebScene7StarterUtilities(localT: sceneLocalT, duration: sceneDuration)
                default:
                    WebScene8StylesAndLoop(localT: sceneLocalT, duration: sceneDuration)
                }
            }

            // 5. Persistent Dynamic-Island top progress pill (fixed-width label slot, no width jump)
            VStack {
                topStatusPill(accent: pGlow)
                    .padding(.top, 26)
                Spacer()
            }
        }
        .clipped()
    }

    private func seamlessAmbientBackdrop(primary: Color, secondary: Color) -> some View {
        let normT = t / WebMotionRenderer.durationSeconds
        let phase = normT * 2.0 * .pi
        let orb1X = 720.0 + cos(phase) * 340.0
        let orb1Y = 395.0 + sin(phase * 2.0) * 120.0
        let orb2X = 720.0 - cos(phase) * 360.0
        let orb2Y = 445.0 - sin(phase) * 130.0

        return ZStack {
            Circle()
                .fill(
                    RadialGradient(
                        colors: [primary.opacity(0.20), primary.opacity(0.06), .clear],
                        center: .center,
                        startRadius: 20,
                        endRadius: 540
                    )
                )
                .frame(width: 1080, height: 1080)
                .position(x: orb1X, y: orb1Y)

            Circle()
                .fill(
                    RadialGradient(
                        colors: [secondary.opacity(0.14), secondary.opacity(0.04), .clear],
                        center: .center,
                        startRadius: 15,
                        endRadius: 480
                    )
                )
                .frame(width: 960, height: 960)
                .position(x: orb2X, y: orb2Y)

            // Soft vignette grounding the frame into #08090c
            RadialGradient(
                colors: [.clear, Color(red: 0.031, green: 0.035, blue: 0.047).opacity(0.72)],
                center: .center,
                startRadius: 340,
                endRadius: 840
            )
        }
    }

    private var seamlessGridAndMotes: some View {
        let normT = t / WebMotionRenderer.durationSeconds
        let twoPi = 2.0 * .pi

        return Canvas { ctx, size in
            // Subtle architectural dot grid
            let step: CGFloat = 46
            var x: CGFloat = 24
            while x < size.width {
                var y: CGFloat = 24
                while y < size.height {
                    let dx = (x - size.width * 0.5) / (size.width * 0.55)
                    let dy = (y - size.height * 0.5) / (size.height * 0.55)
                    let dist = sqrt(dx * dx + dy * dy)
                    let alpha = max(0, (1.0 - dist * 0.92)) * 0.06
                    if alpha > 0.005 {
                        ctx.fill(
                            Path(ellipseIn: CGRect(x: x - 0.9, y: y - 0.9, width: 1.8, height: 1.8)),
                            with: .color(Color.white.opacity(alpha))
                        )
                    }
                    y += step
                }
                x += step
            }

            // 22 floating luminous motes with EXACT integer periodicity over durationSeconds
            for i in 0..<22 {
                let seed = Double(i) * 1.6180339887
                let wrapMult = Double(1 + (i % 2)) // wraps exactly 1x or 2x over 30s
                let baseX = (seed * 413.7).truncatingRemainder(dividingBy: Double(size.width))
                let px = (baseX + normT * Double(size.width) * wrapMult)
                    .truncatingRemainder(dividingBy: Double(size.width))
                let pyBase = (seed * 271.3).truncatingRemainder(dividingBy: Double(size.height))
                let py = pyBase + sin(normT * twoPi * Double(1 + i % 3) + seed * 3.0) * 26.0
                let r = 1.3 + Double(i % 3) * 0.85
                let alpha = 0.08 + 0.14 * (0.5 + 0.5 * sin(normT * twoPi * Double(2 + i % 2) + seed * 5.0))
                ctx.fill(
                    Path(ellipseIn: CGRect(x: px - r, y: py - r, width: r * 2, height: r * 2)),
                    with: .color(Color.white.opacity(alpha))
                )
            }
        }
    }

    private func topStatusPill(accent: Color) -> some View {
        let localP = WebEase.clamp(sceneLocalT / max(0.1, sceneDuration))
        let titleOpacity = WebEase.smoothstep(sceneLocalT, from: 0.0, to: 0.22)
            * (1.0 - WebEase.smoothstep(sceneLocalT, from: sceneDuration - 0.22, to: sceneDuration))

        return HStack(spacing: 14) {
            Circle()
                .fill(accent)
                .frame(width: 9, height: 9)
                .shadow(color: accent.opacity(0.9), radius: 7)

            Text(Self.sceneTitles[sceneIndex])
                .font(.system(size: 15.5, weight: .semibold, design: .rounded))
                .foregroundStyle(Color.white.opacity(0.94))
                .frame(width: 205, alignment: .leading)
                .opacity(0.35 + 0.65 * titleOpacity)

            HStack(spacing: 5) {
                ForEach(0..<8, id: \.self) { idx in
                    let isActive = idx == sceneIndex
                    let isPast = idx < sceneIndex
                    ZStack(alignment: .leading) {
                        Capsule()
                            .fill(Color.white.opacity(isPast ? 0.42 : 0.15))
                            .frame(width: isActive ? 32 : 8, height: 4.5)
                        if isActive {
                            Capsule()
                                .fill(accent)
                                .frame(width: max(5, 32 * localP), height: 4.5)
                        }
                    }
                }
            }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 10)
        .background(
            Capsule()
                .fill(Color(red: 0.09, green: 0.10, blue: 0.13).opacity(0.90))
                .overlay(
                    Capsule()
                        .stroke(
                            LinearGradient(
                                colors: [Color.white.opacity(0.22), Color.white.opacity(0.06)],
                                startPoint: .top,
                                endPoint: .bottom
                            ),
                            lineWidth: 1
                        )
                )
                .shadow(color: Color.black.opacity(0.48), radius: 18, x: 0, y: 8)
        )
    }
}

// MARK: - Scene 1: Photo Conversion (HEIC -> WebP) [0.0s .. 3.8s]

private struct WebScene1PhotoConvert: View {
    let localT: Double
    let duration: Double

    private let slices = DefaultRings.defaultSlices(for: .images)
    private let accent = Color(red: 1.0, green: 0.62, blue: 0.04)
    private let lime = Color(red: 0.56, green: 0.94, blue: 0.36)
    private let ringScale: CGFloat = 1.28

    var body: some View {
        let fadeIn = WebEase.smoothstep(localT, from: 0.0, to: 0.28)
        let fadeOut = 1.0 - WebEase.smoothstep(localT, from: duration - 0.34, to: duration)
        let alpha = fadeIn * fadeOut

        let ringIn = WebEase.spring(WebEase.progress(localT, from: 0.16, to: 0.72))
        // Starts centered (720), slides smoothly left (375) upon click!
        let splitP = WebEase.inOutCubic(WebEase.progress(localT, from: 1.30, to: 1.92))
        let ringCenter = CGPoint(x: WebEase.lerp(720, 375, splitP), y: 425)

        let targetPt = WebEase.iconWorldPoint(
            style: .liquid,
            index: 0,
            count: slices.count,
            ringCenter: ringCenter,
            scale: ringScale
        )
        let isHovered = localT >= 0.85 && localT < 3.55
        let clickPulse = WebEase.progress(localT, from: 1.22, to: 1.65)

        let cardIn = WebEase.spring(WebEase.progress(localT, from: 1.48, to: 2.08))
        let tetherP = WebEase.outCubic(WebEase.progress(localT, from: 1.32, to: 1.98))
        let webpSelected = localT >= 1.92
        let convertP = WebEase.inOutCubic(WebEase.progress(localT, from: 2.02, to: 2.86))
        let doneP = WebEase.spring(WebEase.progress(localT, from: 2.84, to: 3.22))
        let burstP = WebEase.progress(localT, from: 2.86, to: 3.45)

        let liveMB = WebEase.lerp(4.20, 0.38, convertP)

        let cursorPos: CGPoint = {
            let startPt = CGPoint(x: 560, y: 550)
            let preRingPt = CGPoint(x: 720, y: 495)
            let webpChipPt = CGPoint(x: 1098, y: 420)
            if localT < 0.72 {
                let u = WebEase.outCubic(WebEase.progress(localT, from: 0.0, to: 0.72))
                return WebEase.quadBezier(p0: startPt, p1: CGPoint(x: 630, y: 545), p2: preRingPt, u: u)
            } else if localT < 1.22 {
                let u = WebEase.inOutCubic(WebEase.progress(localT, from: 0.72, to: 1.18))
                return WebEase.quadBezier(p0: preRingPt, p1: CGPoint(x: 740, y: 375), p2: targetPt, u: u)
            } else if localT < 1.95 {
                let u = WebEase.inOutCubic(WebEase.progress(localT, from: 1.42, to: 1.90))
                return WebEase.quadBezier(p0: targetPt, p1: CGPoint(x: 740, y: 300), p2: webpChipPt, u: u)
            } else {
                let u = WebEase.outCubic(WebEase.progress(localT, from: 2.05, to: 2.55))
                return WebEase.quadBezier(p0: webpChipPt, p1: CGPoint(x: 1175, y: 465), p2: CGPoint(x: 1210, y: 560), u: u)
            }
        }()

        let cursorOpacity = WebEase.smoothstep(localT, from: 0.05, to: 0.25)
            * (1.0 - WebEase.smoothstep(localT, from: 2.35, to: 2.75))

        let bulgeAngle: Double = {
            let a = RingAngleMath.midAngleDegrees(index: 0, count: slices.count)
            return a * .pi / 180.0
        }()

        return ZStack {
            // Luminous Bezier energy tether connecting active sector -> right glass card
            if tetherP > 0.01 {
                EnergyTetherView(
                    from: targetPt,
                    to: CGPoint(x: 722, y: 425),
                    color: doneP > 0.5 ? lime : accent,
                    progress: tetherP,
                    pulsePhase: localT * 1.4
                )
                .opacity(cardIn * 0.92)
            }

            // Production RingoRing (Liquid style)
            VStack(spacing: 24) {
                RingOverlayView(
                    slices: slices,
                    hoveredIndex: isHovered ? 0 : nil,
                    style: .liquid,
                    material: .solid,
                    accentColor: accent,
                    centerTitle: "photo.heic",
                    centerSubtitle: "4.2 МБ",
                    isSubring: false,
                    isStarter: false,
                    useOfflineMaterialFallback: true,
                    continuousBulgeAngle: bulgeAngle,
                    bulgeAmountOverride: isHovered ? 1.0 : 0.0
                )
                .scaleEffect(ringScale * (0.78 + 0.22 * ringIn))
                .opacity(ringIn)

                KeycapHUD(
                    label: "⌥ Option",
                    isPressed: localT >= 0.14 && localT < 1.38,
                    accent: accent
                )
                .opacity(ringIn)
            }
            .position(x: ringCenter.x, y: ringCenter.y + 38)

            // Click ripple on sector
            if clickPulse > 0 && clickPulse < 1 {
                ClickRipple(progress: clickPulse, color: accent, maxRadius: 56)
                    .position(targetPt)
            }

            // Right 3D Glass Card: Photo Conversion (550px wide for crisp 960px/360px legibility)
            if cardIn > 0.01 {
                ZStack {
                    VStack(alignment: .leading, spacing: 20) {
                        // Header with rich stylized landscape photo thumbnail
                        HStack(spacing: 16) {
                            StylizedPhotoThumb(accent: accent)
                                .frame(width: 72, height: 56)

                            VStack(alignment: .leading, spacing: 4) {
                                Text("Конвертация фото")
                                    .font(.system(size: 22, weight: .bold))
                                    .foregroundStyle(.white)
                                Text("4032 × 3024 · Качество 85%")
                                    .font(.system(size: 13.5, weight: .medium))
                                    .foregroundStyle(Color.white.opacity(0.64))
                            }
                            Spacer()

                            VStack(alignment: .trailing, spacing: 2) {
                                Text(String(format: "%.2f МБ", liveMB))
                                    .font(.system(size: 22, weight: .bold, design: .rounded))
                                    .monospacedDigit()
                                    .foregroundStyle(convertP > 0.65 ? lime : .white)
                                Text(convertP > 0.1 ? "−\(Int(convertP * 91))% от 4.2 МБ" : "Исходник 4.2 МБ")
                                    .font(.system(size: 13, weight: .semibold))
                                    .foregroundStyle(convertP > 0.65 ? lime.opacity(0.85) : Color.white.opacity(0.55))
                            }
                        }

                        // Format pills
                        HStack(spacing: 10) {
                            ForEach(["JPG", "PNG", "HEIC", "WebP", "TIFF"], id: \.self) { fmt in
                                let active = fmt == "WebP" && webpSelected
                                Text(fmt)
                                    .font(.system(size: 14.5, weight: .semibold, design: .rounded))
                                    .foregroundStyle(active ? Color.black : Color.white.opacity(0.76))
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 10)
                                    .background(
                                        RoundedRectangle(cornerRadius: 11, style: .continuous)
                                            .fill(active ? accent : Color.white.opacity(0.075))
                                            .overlay(
                                                RoundedRectangle(cornerRadius: 11, style: .continuous)
                                                    .stroke(active ? Color.white.opacity(0.45) : Color.white.opacity(0.08), lineWidth: 1)
                                            )
                                    )
                                    .shadow(color: active ? accent.opacity(0.55) : .clear, radius: 12, x: 0, y: 4)
                                    .scaleEffect(active && localT < 2.15 ? 1.06 : 1.0)
                            }
                        }

                        // Progress rail
                        VStack(alignment: .leading, spacing: 10) {
                            HStack {
                                Text("photo.heic")
                                    .font(.system(size: 14, weight: .medium, design: .monospaced))
                                    .foregroundStyle(Color.white.opacity(0.68))
                                Spacer()
                                Image(systemName: "arrow.right")
                                    .font(.system(size: 13, weight: .bold))
                                    .foregroundStyle(accent)
                                Spacer()
                                Text("photo.webp")
                                    .font(.system(size: 14, weight: .semibold, design: .monospaced))
                                    .foregroundStyle(.white)
                            }

                            ZStack(alignment: .leading) {
                                Capsule()
                                    .fill(Color.white.opacity(0.10))
                                    .frame(height: 9)
                                Capsule()
                                    .fill(LinearGradient(colors: [accent, lime], startPoint: .leading, endPoint: .trailing))
                                    .frame(width: max(12, 494 * convertP), height: 9)
                                    .shadow(color: accent.opacity(0.55), radius: 8)
                            }
                        }

                        // Bottom live status slot -> crossfades cleanly to green success (zero dead space!)
                        ZStack {
                            HStack(spacing: 10) {
                                Circle()
                                    .fill(accent)
                                    .frame(width: 8, height: 8)
                                Text(webpSelected ? "Кодирование WebP локально на твоём Mac..." : "Выбери формат для мгновенной конвертации")
                                    .font(.system(size: 14, weight: .medium))
                                    .foregroundStyle(Color.white.opacity(0.72))
                                Spacer()
                                Text("\(Int(convertP * 100))%")
                                    .font(.system(size: 14, weight: .bold, design: .monospaced))
                                    .foregroundStyle(accent)
                            }
                            .padding(.horizontal, 16)
                            .padding(.vertical, 12)
                            .background(
                                RoundedRectangle(cornerRadius: 13, style: .continuous)
                                    .fill(Color.white.opacity(0.05))
                            )
                            .opacity(WebEase.clamp(1.0 - doneP * 2.8))

                            HStack(spacing: 12) {
                                Image(systemName: "checkmark.circle.fill")
                                    .font(.system(size: 20))
                                    .foregroundStyle(lime)
                                Text("Сохранено рядом с оригиналом")
                                    .font(.system(size: 15, weight: .semibold))
                                    .foregroundStyle(.white)
                                Spacer()
                                Text("−91%")
                                    .font(.system(size: 14.5, weight: .bold, design: .rounded))
                                    .foregroundStyle(Color.black)
                                    .padding(.horizontal, 11)
                                    .padding(.vertical, 5)
                                    .background(Capsule().fill(lime))
                            }
                            .padding(.horizontal, 16)
                            .padding(.vertical, 11)
                            .background(
                                RoundedRectangle(cornerRadius: 13, style: .continuous)
                                    .fill(lime.opacity(0.14))
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 13, style: .continuous)
                                            .stroke(lime.opacity(0.38), lineWidth: 1)
                                    )
                            )
                            .opacity(WebEase.clamp((doneP - 0.32) * 1.6))
                            .scaleEffect(0.95 + 0.05 * doneP)
                        }
                    }
                    .padding(28)
                    .frame(width: 550)
                    .background(
                        DarkGlassCardBackdrop(
                            accent: doneP > 0.5 ? lime : accent,
                            sheenProgress: WebEase.progress(localT, from: 1.55, to: 2.55) + WebEase.progress(localT, from: 2.85, to: 3.45)
                        )
                    )

                    if burstP > 0 && burstP < 1 {
                        ParticleBurstView(progress: burstP, color: lime, seed: 11)
                            .offset(x: -222, y: 103)
                    }
                }
                .position(x: 998 + (1 - cardIn) * 65, y: 425)
                .rotation3DEffect(
                    .degrees((1 - cardIn) * -14 + sin(localT * 1.8) * 1.2),
                    axis: (x: 0.1, y: 1, z: 0),
                    perspective: 0.55
                )
                .opacity(cardIn)
                .scaleEffect(0.94 + 0.06 * cardIn)
            }

            if cursorOpacity > 0.01 {
                MotionCursor(pressed: (localT >= 1.20 && localT <= 1.36) || (localT >= 1.90 && localT <= 2.04))
                    .position(cursorPos)
                    .opacity(cursorOpacity)
            }
        }
        .opacity(alpha)
    }
}

// MARK: - Scene 2: AI Background Removal (Vision) [3.8s .. 7.4s]

private struct WebScene2RemoveBg: View {
    let localT: Double
    let duration: Double

    private let slices = DefaultRings.defaultSlices(for: .images)
    private let mint = Color(red: 0.16, green: 0.88, blue: 0.70)
    private let sky = Color(red: 0.34, green: 0.68, blue: 1.0)
    private let ringScale: CGFloat = 1.28

    var body: some View {
        let fadeIn = WebEase.smoothstep(localT, from: 0.0, to: 0.28)
        let fadeOut = 1.0 - WebEase.smoothstep(localT, from: duration - 0.34, to: duration)
        let alpha = fadeIn * fadeOut

        let ringIn = WebEase.spring(WebEase.progress(localT, from: 0.12, to: 0.66))
        let splitP = WebEase.inOutCubic(WebEase.progress(localT, from: 1.08, to: 1.66))
        let ringCenter = CGPoint(x: WebEase.lerp(720, 375, splitP), y: 425)

        // index 2 = .imageBackground (Удаление фона)
        let targetPt = WebEase.iconWorldPoint(
            style: .glass,
            index: 2,
            count: slices.count,
            ringCenter: ringCenter,
            scale: ringScale
        )
        let isHovered = localT >= 0.70 && localT < 3.45
        let clickPulse = WebEase.progress(localT, from: 1.02, to: 1.45)

        let cardIn = WebEase.spring(WebEase.progress(localT, from: 1.24, to: 1.82))
        let tetherP = WebEase.outCubic(WebEase.progress(localT, from: 1.10, to: 1.72))
        // Laser sweeps horizontally across portrait, revealing PNG alpha checkerboard!
        let sweepP = WebEase.inOutCubic(WebEase.progress(localT, from: 1.72, to: 2.68))
        let doneP = WebEase.spring(WebEase.progress(localT, from: 2.66, to: 3.04))
        let burstP = WebEase.progress(localT, from: 2.68, to: 3.25)

        let cursorPos: CGPoint = {
            let startPt = CGPoint(x: 690, y: 520)
            if localT < 1.02 {
                let u = WebEase.inOutCubic(WebEase.progress(localT, from: 0.15, to: 0.96))
                return WebEase.quadBezier(p0: startPt, p1: CGPoint(x: 780, y: 495), p2: targetPt, u: u)
            } else {
                let u = WebEase.outCubic(WebEase.progress(localT, from: 1.25, to: 1.75))
                return WebEase.quadBezier(p0: targetPt, p1: CGPoint(x: 560, y: 465), p2: CGPoint(x: 650, y: 550), u: u)
            }
        }()
        let cursorOpacity = WebEase.smoothstep(localT, from: 0.05, to: 0.22)
            * (1.0 - WebEase.smoothstep(localT, from: 1.45, to: 1.85))

        return ZStack {
            if tetherP > 0.01 {
                EnergyTetherView(
                    from: targetPt,
                    to: CGPoint(x: 722, y: 425),
                    color: mint,
                    progress: tetherP,
                    pulsePhase: localT * 1.6
                )
                .opacity(cardIn * 0.92)
            }

            VStack(spacing: 24) {
                RingOverlayView(
                    slices: slices,
                    hoveredIndex: isHovered ? 2 : nil,
                    style: .glass,
                    material: .solid,
                    accentColor: mint,
                    centerTitle: "portrait.jpg",
                    centerSubtitle: "AI Фон",
                    isSubring: false,
                    isStarter: false,
                    useOfflineMaterialFallback: true
                )
                .scaleEffect(ringScale * (0.78 + 0.22 * ringIn))
                .opacity(ringIn)

                KeycapHUD(
                    label: "Фото + ⌥",
                    isPressed: localT >= 0.12 && localT < 1.20,
                    accent: mint
                )
                .opacity(ringIn)
            }
            .position(x: ringCenter.x, y: ringCenter.y + 38)

            if clickPulse > 0 && clickPulse < 1 {
                ClickRipple(progress: clickPulse, color: mint, maxRadius: 56)
                    .position(targetPt)
            }

            if cardIn > 0.01 {
                ZStack {
                    VStack(alignment: .leading, spacing: 18) {
                        HStack {
                            HStack(spacing: 10) {
                                Image(systemName: "person.crop.square.filled.and.at.rectangle")
                                    .font(.system(size: 19, weight: .semibold))
                                    .foregroundStyle(mint)
                                Text("Удаление фона · Vision AI")
                                    .font(.system(size: 21, weight: .bold))
                                    .foregroundStyle(.white)
                            }
                            Spacer()
                            Text("PNG · Alpha")
                                .font(.system(size: 13, weight: .bold, design: .monospaced))
                                .foregroundStyle(mint)
                                .padding(.horizontal, 11)
                                .padding(.vertical, 5)
                                .background(Capsule().fill(mint.opacity(0.16)))
                        }

                        // Before / After AI Masking Canvas
                        GeometryReader { geo in
                            let w = geo.size.width
                            let h = geo.size.height
                            let splitX = w * sweepP

                            ZStack {
                                // Left revealed side: crisp dark PNG transparency checkerboard
                                AlphaCheckerboard(tileSize: 14)

                                // Right un-swept side: rich warm studio photo backdrop
                                LinearGradient(
                                    colors: [
                                        Color(red: 0.28, green: 0.22, blue: 0.44),
                                        Color(red: 0.56, green: 0.26, blue: 0.38),
                                        Color(red: 0.20, green: 0.16, blue: 0.30)
                                    ],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                )
                                .overlay(
                                    Circle()
                                        .fill(Color.orange.opacity(0.32))
                                        .frame(width: 140, height: 140)
                                        .blur(radius: 26)
                                        .offset(x: 95, y: -35)
                                )
                                .mask(
                                    HStack(spacing: 0) {
                                        Color.clear.frame(width: max(0, splitX))
                                        Color.black
                                    }
                                )

                                // Stylized foreground subject (clean Apple-style geometric silhouette + headphones)
                                ForegroundSubjectIllustration(rimGlow: sweepP > 0.35 ? mint : .clear)
                                    .frame(width: 170, height: 156)
                                    .offset(y: 12)

                                // Scanning laser bar with cyan/mint glow
                                if sweepP > 0.01 && sweepP < 0.99 {
                                    ZStack {
                                        Rectangle()
                                            .fill(
                                                LinearGradient(
                                                    colors: [.clear, mint.opacity(0.45), .clear],
                                                    startPoint: .leading,
                                                    endPoint: .trailing
                                                )
                                            )
                                            .frame(width: 34, height: h)
                                        Rectangle()
                                            .fill(Color.white)
                                            .frame(width: 2.5, height: h)
                                            .shadow(color: mint, radius: 10)
                                    }
                                    .position(x: splitX, y: h / 2)
                                }

                                // Corner labels inside preview
                                VStack {
                                    HStack {
                                        Text(sweepP > 0.08 ? "Прозрачный PNG" : "Оригинал")
                                            .font(.system(size: 12.5, weight: .semibold))
                                            .foregroundStyle(.white)
                                            .padding(.horizontal, 10)
                                            .padding(.vertical, 4)
                                            .background(Capsule().fill(Color.black.opacity(0.55)))
                                        Spacer()
                                        Text("portrait_nobg.png")
                                            .font(.system(size: 12.5, weight: .medium, design: .monospaced))
                                            .foregroundStyle(Color.white.opacity(0.86))
                                            .padding(.horizontal, 10)
                                            .padding(.vertical, 4)
                                            .background(Capsule().fill(Color.black.opacity(0.55)))
                                    }
                                    Spacer()
                                }
                                .padding(12)
                            }
                            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 16, style: .continuous)
                                    .stroke(Color.white.opacity(0.14), lineWidth: 1)
                            )
                        }
                        .frame(height: 172)

                        // Bottom status slot -> morphs cleanly into success
                        ZStack {
                            HStack(spacing: 10) {
                                Image(systemName: "sparkles")
                                    .font(.system(size: 15, weight: .semibold))
                                    .foregroundStyle(mint)
                                Text("Сегментация объекта · Neural Engine...")
                                    .font(.system(size: 14, weight: .medium))
                                    .foregroundStyle(Color.white.opacity(0.72))
                                Spacer()
                                Text("\(Int(sweepP * 100))%")
                                    .font(.system(size: 14, weight: .bold, design: .monospaced))
                                    .foregroundStyle(mint)
                            }
                            .padding(.horizontal, 16)
                            .padding(.vertical, 12)
                            .background(RoundedRectangle(cornerRadius: 13).fill(Color.white.opacity(0.05)))
                            .opacity(WebEase.clamp(1.0 - doneP * 2.8))

                            HStack(spacing: 12) {
                                Image(systemName: "checkmark.circle.fill")
                                    .font(.system(size: 20))
                                    .foregroundStyle(mint)
                                Text("Фон удалён локально за 0.4 сек")
                                    .font(.system(size: 15, weight: .semibold))
                                    .foregroundStyle(.white)
                                Spacer()
                                Text("Без облака")
                                    .font(.system(size: 13, weight: .bold))
                                    .foregroundStyle(Color.black)
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 5)
                                    .background(Capsule().fill(mint))
                            }
                            .padding(.horizontal, 16)
                            .padding(.vertical, 11)
                            .background(
                                RoundedRectangle(cornerRadius: 13, style: .continuous)
                                    .fill(mint.opacity(0.14))
                                    .overlay(RoundedRectangle(cornerRadius: 13).stroke(mint.opacity(0.38), lineWidth: 1))
                            )
                            .opacity(WebEase.clamp((doneP - 0.32) * 1.6))
                            .scaleEffect(0.95 + 0.05 * doneP)
                        }
                    }
                    .padding(28)
                    .frame(width: 550)
                    .background(
                        DarkGlassCardBackdrop(
                            accent: mint,
                            sheenProgress: WebEase.progress(localT, from: 1.35, to: 2.35) + WebEase.progress(localT, from: 2.66, to: 3.30)
                        )
                    )

                    if burstP > 0 && burstP < 1 {
                        ParticleBurstView(progress: burstP, color: mint, seed: 23)
                            .offset(x: -222, y: 108)
                    }
                }
                .position(x: 998 + (1 - cardIn) * 65, y: 425)
                .rotation3DEffect(
                    .degrees((1 - cardIn) * -14 + sin(localT * 1.9) * 1.2),
                    axis: (x: 0.1, y: 1, z: 0),
                    perspective: 0.55
                )
                .opacity(cardIn)
                .scaleEffect(0.94 + 0.06 * cardIn)
            }

            if cursorOpacity > 0.01 {
                MotionCursor(pressed: localT >= 0.98 && localT <= 1.15)
                    .position(cursorPos)
                    .opacity(cursorOpacity)
            }
        }
        .opacity(alpha)
    }
}

// MARK: - Scene 3: Video Compression & 2x Speed (HEVC hvc1) [7.4s .. 11.2s]

private struct WebScene3VideoCompress: View {
    let localT: Double
    let duration: Double

    private let slices = DefaultRings.defaultSlices(for: .video)
    private let blue = Color(red: 0.45, green: 0.66, blue: 1.0)
    private let lime = Color(red: 0.54, green: 0.94, blue: 0.42)
    private let ringScale: CGFloat = 1.28

    var body: some View {
        let fadeIn = WebEase.smoothstep(localT, from: 0.0, to: 0.28)
        let fadeOut = 1.0 - WebEase.smoothstep(localT, from: duration - 0.34, to: duration)
        let alpha = fadeIn * fadeOut

        let ringIn = WebEase.spring(WebEase.progress(localT, from: 0.12, to: 0.66))
        let splitP = WebEase.inOutCubic(WebEase.progress(localT, from: 1.10, to: 1.68))
        let ringCenter = CGPoint(x: WebEase.lerp(720, 375, splitP), y: 425)

        // index 1 = .videoCompress
        let targetPt = WebEase.iconWorldPoint(
            style: .solar,
            index: 1,
            count: slices.count,
            ringCenter: ringCenter,
            scale: ringScale
        )
        let isHovered = localT >= 0.72 && localT < 3.60
        let clickPulse = WebEase.progress(localT, from: 1.04, to: 1.48)

        let cardIn = WebEase.spring(WebEase.progress(localT, from: 1.28, to: 1.88))
        let tetherP = WebEase.outCubic(WebEase.progress(localT, from: 1.12, to: 1.76))
        let compP = WebEase.inOutCubic(WebEase.progress(localT, from: 1.78, to: 2.84))
        let doneP = WebEase.spring(WebEase.progress(localT, from: 2.82, to: 3.20))
        let burstP = WebEase.progress(localT, from: 2.84, to: 3.45)

        let currentMB = WebEase.lerp(248.0, 38.4, compP)

        let cursorPos: CGPoint = {
            let startPt = CGPoint(x: 680, y: 500)
            if localT < 1.05 {
                let u = WebEase.inOutCubic(WebEase.progress(localT, from: 0.15, to: 0.98))
                return WebEase.quadBezier(p0: startPt, p1: CGPoint(x: 745, y: 380), p2: targetPt, u: u)
            } else {
                let u = WebEase.outCubic(WebEase.progress(localT, from: 1.25, to: 1.75))
                return WebEase.quadBezier(p0: targetPt, p1: CGPoint(x: 560, y: 360), p2: CGPoint(x: 650, y: 480), u: u)
            }
        }()
        let cursorOpacity = WebEase.smoothstep(localT, from: 0.05, to: 0.22)
            * (1.0 - WebEase.smoothstep(localT, from: 1.48, to: 1.88))

        return ZStack {
            if tetherP > 0.01 {
                EnergyTetherView(
                    from: targetPt,
                    to: CGPoint(x: 722, y: 425),
                    color: doneP > 0.5 ? lime : blue,
                    progress: tetherP,
                    pulsePhase: localT * 1.5
                )
                .opacity(cardIn * 0.92)
            }

            VStack(spacing: 24) {
                RingOverlayView(
                    slices: slices,
                    hoveredIndex: isHovered ? 1 : nil,
                    style: .solar,
                    material: .solid,
                    accentColor: blue,
                    centerTitle: "clip_4k.mov",
                    centerSubtitle: "248 МБ",
                    isSubring: false,
                    isStarter: false,
                    useOfflineMaterialFallback: true
                )
                .scaleEffect(ringScale * (0.78 + 0.22 * ringIn))
                .opacity(ringIn)

                KeycapHUD(
                    label: "Видео + ⌥",
                    isPressed: localT >= 0.12 && localT < 1.22,
                    accent: blue
                )
                .opacity(ringIn)
            }
            .position(x: ringCenter.x, y: ringCenter.y + 38)

            if clickPulse > 0 && clickPulse < 1 {
                ClickRipple(progress: clickPulse, color: blue, maxRadius: 56)
                    .position(targetPt)
            }

            if cardIn > 0.01 {
                ZStack {
                    VStack(alignment: .leading, spacing: 18) {
                        // Top metadata row
                        HStack(spacing: 14) {
                            VStack(alignment: .leading, spacing: 4) {
                                Text("clip_4k.mov")
                                    .font(.system(size: 22, weight: .bold))
                                    .foregroundStyle(.white)
                                Text("3840 × 2160 · 60 fps · Кодек HEVC hvc1")
                                    .font(.system(size: 13.5, weight: .medium))
                                    .foregroundStyle(Color.white.opacity(0.64))
                            }
                            Spacer()
                            VStack(alignment: .trailing, spacing: 2) {
                                Text(String(format: "%.1f МБ", currentMB))
                                    .font(.system(size: 23, weight: .bold, design: .rounded))
                                    .monospacedDigit()
                                    .foregroundStyle(compP > 0.65 ? lime : .white)
                                Text("было 248 МБ · −\(Int(compP * 84))%")
                                    .font(.system(size: 13, weight: .semibold))
                                    .foregroundStyle(compP > 0.65 ? lime.opacity(0.85) : Color.white.opacity(0.56))
                            }
                        }

                        // Animated 5-frame filmstrip + live audio waveform + moving playhead!
                        FilmstripTimelineView(progress: compP, time: localT, accent: blue, lime: lime)
                            .frame(height: 82)

                        // Rich video tools & presets bar
                        HStack(spacing: 8) {
                            videoChip("1080p", active: true, color: blue)
                            videoChip("HEVC · hvc1", active: false, color: blue)
                            videoChip("2× скорость", active: localT > 2.25, color: Color(red: 0.72, green: 0.56, blue: 1.0))
                            videoChip("Звук MP3", active: false, color: lime)
                            Spacer()
                        }

                        // Bottom live progress -> green success
                        ZStack {
                            VStack(alignment: .leading, spacing: 8) {
                                HStack {
                                    Text("Аппаратное сжатие · VideoToolbox")
                                        .font(.system(size: 14, weight: .medium))
                                        .foregroundStyle(Color.white.opacity(0.74))
                                    Spacer()
                                    Text("\(Int(compP * 100))%")
                                        .font(.system(size: 14, weight: .bold, design: .monospaced))
                                        .foregroundStyle(blue)
                                }
                                ZStack(alignment: .leading) {
                                    Capsule().fill(Color.white.opacity(0.10)).frame(height: 8)
                                    Capsule()
                                        .fill(LinearGradient(colors: [blue, lime], startPoint: .leading, endPoint: .trailing))
                                        .frame(width: max(12, 494 * compP), height: 8)
                                        .shadow(color: blue.opacity(0.5), radius: 8)
                                }
                            }
                            .opacity(WebEase.clamp(1.0 - doneP * 2.8))

                            HStack(spacing: 12) {
                                Image(systemName: "checkmark.circle.fill")
                                    .font(.system(size: 20))
                                    .foregroundStyle(lime)
                                Text("Открывается в QuickTime · −84% веса")
                                    .font(.system(size: 15, weight: .semibold))
                                    .foregroundStyle(.white)
                                Spacer()
                                Text("60 fps")
                                    .font(.system(size: 13.5, weight: .bold, design: .rounded))
                                    .foregroundStyle(Color.black)
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 5)
                                    .background(Capsule().fill(lime))
                            }
                            .padding(.horizontal, 16)
                            .padding(.vertical, 11)
                            .background(
                                RoundedRectangle(cornerRadius: 13, style: .continuous)
                                    .fill(lime.opacity(0.14))
                                    .overlay(RoundedRectangle(cornerRadius: 13).stroke(lime.opacity(0.38), lineWidth: 1))
                            )
                            .opacity(WebEase.clamp((doneP - 0.32) * 1.6))
                            .scaleEffect(0.95 + 0.05 * doneP)
                        }
                    }
                    .padding(28)
                    .frame(width: 550)
                    .background(
                        DarkGlassCardBackdrop(
                            accent: doneP > 0.5 ? lime : blue,
                            sheenProgress: WebEase.progress(localT, from: 1.38, to: 2.35) + WebEase.progress(localT, from: 2.82, to: 3.45)
                        )
                    )

                    if burstP > 0 && burstP < 1 {
                        ParticleBurstView(progress: burstP, color: lime, seed: 37)
                            .offset(x: -222, y: 108)
                    }
                }
                .position(x: 998 + (1 - cardIn) * 65, y: 425)
                .rotation3DEffect(
                    .degrees((1 - cardIn) * -14 + sin(localT * 1.7) * 1.2),
                    axis: (x: 0.1, y: 1, z: 0),
                    perspective: 0.55
                )
                .opacity(cardIn)
                .scaleEffect(0.94 + 0.06 * cardIn)
            }

            if cursorOpacity > 0.01 {
                MotionCursor(pressed: localT >= 1.00 && localT <= 1.18)
                    .position(cursorPos)
                    .opacity(cursorOpacity)
            }
        }
        .opacity(alpha)
    }

    private func videoChip(_ title: String, active: Bool, color: Color) -> some View {
        Text(title)
            .font(.system(size: 13.5, weight: .semibold))
            .foregroundStyle(active ? Color.black : Color.white.opacity(0.80))
            .padding(.horizontal, 12)
            .padding(.vertical, 7)
            .background(
                Capsule()
                    .fill(active ? color : Color.white.opacity(0.08))
                    .overlay(Capsule().stroke(active ? Color.white.opacity(0.4) : Color.white.opacity(0.08), lineWidth: 1))
            )
            .shadow(color: active ? color.opacity(0.45) : .clear, radius: 8)
    }
}

// MARK: - Scene 4: PDF Calligraphic Signature + Vision OCR [11.2s .. 15.0s]

private struct WebScene4PDFSignOCR: View {
    let localT: Double
    let duration: Double

    private let slices = DefaultRings.defaultSlices(for: .pdf)
    private let gold = Color(red: 0.96, green: 0.78, blue: 0.34)
    private let ocrBlue = Color(red: 0.44, green: 0.68, blue: 1.0)
    private let lime = Color(red: 0.54, green: 0.94, blue: 0.42)
    private let ringScale: CGFloat = 1.28

    var body: some View {
        let fadeIn = WebEase.smoothstep(localT, from: 0.0, to: 0.28)
        let fadeOut = 1.0 - WebEase.smoothstep(localT, from: duration - 0.34, to: duration)
        let alpha = fadeIn * fadeOut

        let ringIn = WebEase.spring(WebEase.progress(localT, from: 0.12, to: 0.66))
        let splitP = WebEase.inOutCubic(WebEase.progress(localT, from: 1.02, to: 1.56))
        let ringCenter = CGPoint(x: WebEase.lerp(720, 375, splitP), y: 425)

        // index 4 = .pdfSign
        let targetPt = WebEase.iconWorldPoint(
            style: .ring,
            index: 4,
            count: slices.count,
            ringCenter: ringCenter,
            scale: ringScale
        )
        let isHovered = localT >= 0.68 && localT < 3.60
        let clickPulse = WebEase.progress(localT, from: 0.96, to: 1.38)

        let cardIn = WebEase.spring(WebEase.progress(localT, from: 1.18, to: 1.72))
        let tetherP = WebEase.outCubic(WebEase.progress(localT, from: 1.04, to: 1.62))

        // Cursor literally traces the signature stroke from 1.75s to 2.55s!
        let signP = WebEase.inOutCubic(WebEase.progress(localT, from: 1.75, to: 2.55))
        let scanP = WebEase.inOutCubic(WebEase.progress(localT, from: 2.38, to: 3.05))
        let doneP = WebEase.spring(WebEase.progress(localT, from: 2.98, to: 3.34))
        let burstP = WebEase.progress(localT, from: 3.00, to: 3.55)

        // Signature box world origin inside the 550px card centered at (998, 425)
        let sigOrigin = CGPoint(x: 780, y: 446)
        let sigSize = CGSize(width: 430, height: 64)
        let liveSigPoint = CalligraphicSignatureShape.point(at: signP, in: CGRect(origin: sigOrigin, size: sigSize))

        let cursorPos: CGPoint = {
            let startPt = CGPoint(x: 740, y: 380)
            if localT < 0.98 {
                let u = WebEase.inOutCubic(WebEase.progress(localT, from: 0.14, to: 0.92))
                return WebEase.quadBezier(p0: startPt, p1: CGPoint(x: 710, y: 500), p2: targetPt, u: u)
            } else if localT < 1.75 {
                let u = WebEase.inOutCubic(WebEase.progress(localT, from: 1.18, to: 1.74))
                let firstSigPt = CalligraphicSignatureShape.point(at: 0, in: CGRect(origin: sigOrigin, size: sigSize))
                return WebEase.quadBezier(p0: targetPt, p1: CGPoint(x: 610, y: 520), p2: firstSigPt, u: u)
            } else if localT < 2.58 {
                return liveSigPoint
            } else {
                let u = WebEase.outCubic(WebEase.progress(localT, from: 2.58, to: 3.00))
                let lastSigPt = CalligraphicSignatureShape.point(at: 1, in: CGRect(origin: sigOrigin, size: sigSize))
                return WebEase.quadBezier(p0: lastSigPt, p1: CGPoint(x: 1180, y: 500), p2: CGPoint(x: 1215, y: 560), u: u)
            }
        }()
        let cursorOpacity = WebEase.smoothstep(localT, from: 0.05, to: 0.22)
            * (1.0 - WebEase.smoothstep(localT, from: 2.70, to: 3.05))

        return ZStack {
            if tetherP > 0.01 {
                EnergyTetherView(
                    from: targetPt,
                    to: CGPoint(x: 722, y: 425),
                    color: scanP > 0.2 ? ocrBlue : gold,
                    progress: tetherP,
                    pulsePhase: localT * 1.4
                )
                .opacity(cardIn * 0.92)
            }

            VStack(spacing: 24) {
                RingOverlayView(
                    slices: slices,
                    hoveredIndex: isHovered ? 4 : nil,
                    style: .ring,
                    material: .solid,
                    accentColor: gold,
                    centerTitle: "dogovor.pdf",
                    centerSubtitle: "3 стр.",
                    isSubring: false,
                    isStarter: false,
                    useOfflineMaterialFallback: true
                )
                .scaleEffect(ringScale * (0.78 + 0.22 * ringIn))
                .opacity(ringIn)

                KeycapHUD(
                    label: "PDF + ⌥",
                    isPressed: localT >= 0.12 && localT < 1.12,
                    accent: gold
                )
                .opacity(ringIn)
            }
            .position(x: ringCenter.x, y: ringCenter.y + 38)

            if clickPulse > 0 && clickPulse < 1 {
                ClickRipple(progress: clickPulse, color: gold, maxRadius: 56)
                    .position(targetPt)
            }

            if cardIn > 0.01 {
                ZStack {
                    VStack(alignment: .leading, spacing: 16) {
                        HStack {
                            HStack(spacing: 10) {
                                Image(systemName: "doc.text.viewfinder")
                                    .font(.system(size: 20, weight: .semibold))
                                    .foregroundStyle(gold)
                                Text("dogovor.pdf")
                                    .font(.system(size: 21, weight: .bold))
                                    .foregroundStyle(.white)
                            }
                            Spacer()
                            HStack(spacing: 6) {
                                Circle().fill(ocrBlue).frame(width: 7, height: 7)
                                Text("OCR · Apple Vision")
                                    .font(.system(size: 13, weight: .bold, design: .monospaced))
                                    .foregroundStyle(ocrBlue)
                            }
                            .padding(.horizontal, 11)
                            .padding(.vertical, 5)
                            .background(Capsule().fill(ocrBlue.opacity(0.16)))
                        }

                        // Real-looking dark document preview lines that highlight when OCR beam passes!
                        VStack(alignment: .leading, spacing: 9) {
                            Text("ДОГОВОР ОКАЗАНИЯ УСЛУГ № 24-А")
                                .font(.system(size: 13.5, weight: .bold, design: .monospaced))
                                .foregroundStyle(scanP > 0.18 ? Color.white : Color.white.opacity(0.70))
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(
                                    RoundedRectangle(cornerRadius: 4)
                                        .fill(ocrBlue.opacity(scanP > 0.18 ? 0.24 : 0.0))
                                )

                            docOCRLine("Исполнитель передаёт готовое приложение", highlighted: scanP > 0.34)
                            docOCRLine("в нативном формате macOS без подписок.", highlighted: scanP > 0.48)
                            docOCRLine("Все файлы обрабатываются 100% локально.", highlighted: scanP > 0.62)
                        }
                        .padding(14)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(
                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .fill(Color.white.opacity(0.045))
                                .overlay(RoundedRectangle(cornerRadius: 14).stroke(Color.white.opacity(0.08), lineWidth: 1))
                        )

                        // Signature canvas with calligraphic vector stroke
                        VStack(alignment: .leading, spacing: 6) {
                            HStack {
                                Text("Твоя подпись (векторный PDF-слой)")
                                    .font(.system(size: 13, weight: .medium))
                                    .foregroundStyle(Color.white.opacity(0.62))
                                Spacer()
                                if signP > 0.92 {
                                    Text("Встроена ✓")
                                        .font(.system(size: 12.5, weight: .bold))
                                        .foregroundStyle(gold)
                                }
                            }

                            ZStack {
                                RoundedRectangle(cornerRadius: 13, style: .continuous)
                                    .fill(Color.white.opacity(0.04))
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 13, style: .continuous)
                                            .stroke(signP > 0.05 ? gold.opacity(0.40) : Color.white.opacity(0.10), lineWidth: 1)
                                    )

                                CalligraphicSignatureShape()
                                    .trim(from: 0, to: signP)
                                    .stroke(
                                        LinearGradient(colors: [gold, Color.white, gold], startPoint: .leading, endPoint: .trailing),
                                        style: StrokeStyle(lineWidth: 3.8, lineCap: .round, lineJoin: .round)
                                    )
                                    .shadow(color: gold.opacity(0.65), radius: 8)
                                    .padding(.horizontal, 28)
                                    .padding(.vertical, 10)
                            }
                            .frame(height: 76)
                        }

                        // Bottom status slot -> morphs cleanly into success
                        ZStack {
                            HStack(spacing: 10) {
                                Image(systemName: scanP > 0.05 ? "text.viewfinder" : "signature")
                                    .font(.system(size: 15, weight: .semibold))
                                    .foregroundStyle(scanP > 0.05 ? ocrBlue : gold)
                                Text(scanP > 0.05 ? "Vision OCR · распознавание текста документа..." : "Отрисовка каллиграфической подписи...")
                                    .font(.system(size: 14, weight: .medium))
                                    .foregroundStyle(Color.white.opacity(0.74))
                                Spacer()
                            }
                            .padding(.horizontal, 16)
                            .padding(.vertical, 11)
                            .background(RoundedRectangle(cornerRadius: 13).fill(Color.white.opacity(0.05)))
                            .opacity(WebEase.clamp(1.0 - doneP * 2.8))

                            HStack(spacing: 12) {
                                Image(systemName: "checkmark.circle.fill")
                                    .font(.system(size: 20))
                                    .foregroundStyle(lime)
                                Text("Подписано · Текст скопирован в буфер")
                                    .font(.system(size: 15, weight: .semibold))
                                    .foregroundStyle(.white)
                                Spacer()
                                Text("OCR 100%")
                                    .font(.system(size: 13, weight: .bold))
                                    .foregroundStyle(Color.black)
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 5)
                                    .background(Capsule().fill(lime))
                            }
                            .padding(.horizontal, 16)
                            .padding(.vertical, 11)
                            .background(
                                RoundedRectangle(cornerRadius: 13, style: .continuous)
                                    .fill(lime.opacity(0.14))
                                    .overlay(RoundedRectangle(cornerRadius: 13).stroke(lime.opacity(0.38), lineWidth: 1))
                            )
                            .opacity(WebEase.clamp((doneP - 0.32) * 1.6))
                            .scaleEffect(0.95 + 0.05 * doneP)
                        }
                    }
                    .padding(28)
                    .frame(width: 550)
                    .background(
                        DarkGlassCardBackdrop(
                            accent: scanP > 0.2 ? ocrBlue : gold,
                            sheenProgress: WebEase.progress(localT, from: 1.25, to: 2.25)
                        )
                    )
                    .overlay {
                        if scanP > 0.01 && scanP < 0.99 {
                            GeometryReader { geo in
                                ZStack {
                                    Rectangle()
                                        .fill(
                                            LinearGradient(
                                                colors: [.clear, ocrBlue.opacity(0.55), .clear],
                                                startPoint: .top,
                                                endPoint: .bottom
                                            )
                                        )
                                        .frame(height: 28)
                                    Rectangle()
                                        .fill(Color.white)
                                        .frame(height: 2)
                                        .shadow(color: ocrBlue, radius: 10)
                                }
                                .position(x: geo.size.width / 2, y: 24 + (geo.size.height - 48) * scanP)
                            }
                            .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
                        }
                    }

                    if burstP > 0 && burstP < 1 {
                        ParticleBurstView(progress: burstP, color: lime, seed: 49)
                            .offset(x: -215, y: 155)
                    }
                }
                .position(x: 998 + (1 - cardIn) * 65, y: 425)
                .rotation3DEffect(
                    .degrees((1 - cardIn) * -14 + sin(localT * 1.7) * 1.1),
                    axis: (x: 0.1, y: 1, z: 0),
                    perspective: 0.55
                )
                .opacity(cardIn)
                .scaleEffect(0.94 + 0.06 * cardIn)
            }

            if cursorOpacity > 0.01 {
                MotionCursor(pressed: (localT >= 0.94 && localT <= 1.10) || (localT >= 1.75 && localT <= 2.55))
                    .position(cursorPos)
                    .opacity(cursorOpacity)
            }
        }
        .opacity(alpha)
    }

    private func docOCRLine(_ text: String, highlighted: Bool) -> some View {
        Text(text)
            .font(.system(size: 13.5, weight: .regular))
            .foregroundStyle(highlighted ? Color.white.opacity(0.95) : Color.white.opacity(0.56))
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(
                RoundedRectangle(cornerRadius: 4)
                    .fill(ocrBlue.opacity(highlighted ? 0.22 : 0.0))
            )
    }
}

// MARK: - Scene 5: Share Safely (Dark Privacy Redaction) [15.0s .. 18.6s]

private struct WebScene5ShareSafely: View {
    let localT: Double
    let duration: Double

    private let slices = DefaultRings.defaultSlices(for: .images)
    private let cyan = Color(red: 0.24, green: 0.78, blue: 0.99)
    private let purple = Color(red: 0.56, green: 0.48, blue: 1.0)
    private let lime = Color(red: 0.54, green: 0.94, blue: 0.42)
    private let ringScale: CGFloat = 1.28

    var body: some View {
        let fadeIn = WebEase.smoothstep(localT, from: 0.0, to: 0.28)
        let fadeOut = 1.0 - WebEase.smoothstep(localT, from: duration - 0.34, to: duration)
        let alpha = fadeIn * fadeOut

        let ringIn = WebEase.spring(WebEase.progress(localT, from: 0.12, to: 0.64))
        let splitP = WebEase.inOutCubic(WebEase.progress(localT, from: 1.04, to: 1.58))
        let ringCenter = CGPoint(x: WebEase.lerp(720, 375, splitP), y: 425)

        // FIXED! index 6 = .imageShareSafely (hand.raised «Безопасно»)
        let targetPt = WebEase.iconWorldPoint(
            style: .mono,
            index: 6,
            count: slices.count,
            ringCenter: ringCenter,
            scale: ringScale
        )
        let isHovered = localT >= 0.68 && localT < 3.45
        let clickPulse = WebEase.progress(localT, from: 0.98, to: 1.40)

        let cardIn = WebEase.spring(WebEase.progress(localT, from: 1.18, to: 1.72))
        let tetherP = WebEase.outCubic(WebEase.progress(localT, from: 1.06, to: 1.64))
        let scanP = WebEase.inOutCubic(WebEase.progress(localT, from: 1.68, to: 2.66))
        let doneP = WebEase.spring(WebEase.progress(localT, from: 2.64, to: 3.00))
        let burstP = WebEase.progress(localT, from: 2.66, to: 3.22)

        let faceBlur = WebEase.smoothstep(scanP, from: 0.10, to: 0.28)
        let phoneBlur = WebEase.smoothstep(scanP, from: 0.36, to: 0.56)
        let cardBlur = WebEase.smoothstep(scanP, from: 0.62, to: 0.84)

        let cursorPos: CGPoint = {
            let startPt = CGPoint(x: 750, y: 480)
            if localT < 1.00 {
                let u = WebEase.inOutCubic(WebEase.progress(localT, from: 0.14, to: 0.94))
                return WebEase.quadBezier(p0: startPt, p1: CGPoint(x: 615, y: 460), p2: targetPt, u: u)
            } else {
                let u = WebEase.outCubic(WebEase.progress(localT, from: 1.20, to: 1.65))
                return WebEase.quadBezier(p0: targetPt, p1: CGPoint(x: 420, y: 520), p2: CGPoint(x: 520, y: 580), u: u)
            }
        }()
        let cursorOpacity = WebEase.smoothstep(localT, from: 0.05, to: 0.22)
            * (1.0 - WebEase.smoothstep(localT, from: 1.38, to: 1.78))

        return ZStack {
            if tetherP > 0.01 {
                EnergyTetherView(
                    from: targetPt,
                    to: CGPoint(x: 722, y: 425),
                    color: cyan,
                    progress: tetherP,
                    pulsePhase: localT * 1.6
                )
                .opacity(cardIn * 0.92)
            }

            VStack(spacing: 24) {
                RingOverlayView(
                    slices: slices,
                    hoveredIndex: isHovered ? 6 : nil,
                    style: .mono,
                    material: .solid,
                    accentColor: cyan,
                    centerTitle: "Скриншот",
                    centerSubtitle: "Безопасно",
                    isSubring: false,
                    isStarter: false,
                    useOfflineMaterialFallback: true
                )
                .scaleEffect(ringScale * (0.78 + 0.22 * ringIn))
                .opacity(ringIn)

                KeycapHUD(
                    label: "Скриншот + ⌥",
                    isPressed: localT >= 0.12 && localT < 1.14,
                    accent: cyan
                )
                .opacity(ringIn)
            }
            .position(x: ringCenter.x, y: ringCenter.y + 38)

            if clickPulse > 0 && clickPulse < 1 {
                ClickRipple(progress: clickPulse, color: cyan, maxRadius: 56)
                    .position(targetPt)
            }

            if cardIn > 0.01 {
                ZStack {
                    VStack(alignment: .leading, spacing: 15) {
                        // Dark chat header with Vision detection brackets
                        HStack(spacing: 14) {
                            ZStack {
                                Circle()
                                    .fill(LinearGradient(colors: [cyan, purple], startPoint: .topLeading, endPoint: .bottomTrailing))
                                    .frame(width: 46, height: 46)
                                    .overlay(
                                        Image(systemName: "person.fill")
                                            .font(.system(size: 20))
                                            .foregroundStyle(.white.opacity(0.92))
                                    )
                                    .blur(radius: faceBlur * 11)
                                    .clipShape(Circle())

                                if faceBlur > 0.15 {
                                    DetectionBrackets(color: cyan)
                                        .frame(width: 52, height: 52)
                                        .opacity(faceBlur)
                                }
                            }

                            VStack(alignment: .leading, spacing: 4) {
                                Text("Алексей Соколов")
                                    .font(.system(size: 17, weight: .bold))
                                    .foregroundStyle(.white)
                                    .blur(radius: faceBlur * 9)
                                Text("Личное сообщение · Скриншот чата")
                                    .font(.system(size: 13.5, weight: .medium))
                                    .foregroundStyle(Color.white.opacity(0.60))
                            }
                            Spacer()
                            Image(systemName: "hand.raised.fill")
                                .font(.system(size: 20))
                                .foregroundStyle(cyan)
                        }

                        // Phone field with detection lock-on
                        VStack(alignment: .leading, spacing: 6) {
                            HStack {
                                Text("Телефон")
                                    .font(.system(size: 13, weight: .medium))
                                    .foregroundStyle(Color.white.opacity(0.60))
                                Spacer()
                                if phoneBlur > 0.5 {
                                    Text("Скрыто")
                                        .font(.system(size: 12, weight: .bold))
                                        .foregroundStyle(cyan)
                                }
                            }
                            Text("+7 (999) 482-19-04")
                                .font(.system(size: 16, weight: .semibold, design: .monospaced))
                                .foregroundStyle(.white)
                                .blur(radius: phoneBlur * 11)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(.horizontal, 14)
                                .padding(.vertical, 9)
                                .background(
                                    RoundedRectangle(cornerRadius: 11)
                                        .fill(cyan.opacity(0.14 * phoneBlur + 0.04))
                                        .overlay(
                                            RoundedRectangle(cornerRadius: 11)
                                                .stroke(cyan.opacity(0.65 * phoneBlur + 0.08), lineWidth: 1.2)
                                        )
                                )
                        }
                        .padding(12)
                        .background(RoundedRectangle(cornerRadius: 14).fill(Color.white.opacity(0.045)))

                        // Bank card field with detection lock-on
                        VStack(alignment: .leading, spacing: 6) {
                            HStack {
                                Text("Банковская карта")
                                    .font(.system(size: 13, weight: .medium))
                                    .foregroundStyle(Color.white.opacity(0.60))
                                Spacer()
                                if cardBlur > 0.5 {
                                    Text("Скрыто")
                                        .font(.system(size: 12, weight: .bold))
                                        .foregroundStyle(purple)
                                }
                            }
                            Text("4276  3800  1945  8812")
                                .font(.system(size: 16, weight: .semibold, design: .monospaced))
                                .foregroundStyle(.white)
                                .blur(radius: cardBlur * 11)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(.horizontal, 14)
                                .padding(.vertical, 9)
                                .background(
                                    RoundedRectangle(cornerRadius: 11)
                                        .fill(purple.opacity(0.16 * cardBlur + 0.04))
                                        .overlay(
                                            RoundedRectangle(cornerRadius: 11)
                                                .stroke(purple.opacity(0.65 * cardBlur + 0.08), lineWidth: 1.2)
                                        )
                                )
                        }
                        .padding(12)
                        .background(RoundedRectangle(cornerRadius: 14).fill(Color.white.opacity(0.045)))

                        // Category tags including EXIF
                        HStack(spacing: 8) {
                            ForEach([("Лица", faceBlur), ("Имена", faceBlur), ("Телефоны", phoneBlur), ("Карты", cardBlur), ("EXIF", doneP)], id: \.0) { tag, prog in
                                Text(tag)
                                    .font(.system(size: 13, weight: .semibold))
                                    .foregroundStyle(prog > 0.5 ? cyan : Color.white.opacity(0.54))
                                    .padding(.horizontal, 11)
                                    .padding(.vertical, 6)
                                    .background(
                                        Capsule()
                                            .fill(prog > 0.5 ? cyan.opacity(0.18) : Color.white.opacity(0.06))
                                            .overlay(Capsule().stroke(prog > 0.5 ? cyan.opacity(0.45) : .clear, lineWidth: 1))
                                    )
                            }
                        }

                        // Bottom live status -> success
                        ZStack {
                            HStack(spacing: 10) {
                                Circle().fill(cyan).frame(width: 8, height: 8)
                                Text("Поиск лиц, телефонов, карт и EXIF на Mac...")
                                    .font(.system(size: 14, weight: .medium))
                                    .foregroundStyle(Color.white.opacity(0.72))
                                Spacer()
                            }
                            .padding(.horizontal, 16)
                            .padding(.vertical, 10)
                            .background(RoundedRectangle(cornerRadius: 13).fill(Color.white.opacity(0.05)))
                            .opacity(WebEase.clamp(1.0 - doneP * 2.8))

                            HStack(spacing: 12) {
                                Image(systemName: "checkmark.shield.fill")
                                    .font(.system(size: 20))
                                    .foregroundStyle(lime)
                                Text("4 личных элемента скрыты локально")
                                    .font(.system(size: 15, weight: .semibold))
                                    .foregroundStyle(.white)
                                Spacer()
                            }
                            .padding(.horizontal, 16)
                            .padding(.vertical, 10)
                            .background(
                                RoundedRectangle(cornerRadius: 13)
                                    .fill(lime.opacity(0.14))
                                    .overlay(RoundedRectangle(cornerRadius: 13).stroke(lime.opacity(0.38), lineWidth: 1))
                            )
                            .opacity(WebEase.clamp((doneP - 0.32) * 1.6))
                            .scaleEffect(0.95 + 0.05 * doneP)
                        }
                    }
                    .padding(26)
                    .frame(width: 550)
                    .background(
                        DarkGlassCardBackdrop(
                            accent: cyan,
                            sheenProgress: WebEase.progress(localT, from: 1.24, to: 2.24)
                        )
                    )
                    .overlay {
                        if scanP > 0.01 && scanP < 0.99 {
                            GeometryReader { geo in
                                ZStack {
                                    Rectangle()
                                        .fill(LinearGradient(colors: [.clear, cyan.opacity(0.55), .clear], startPoint: .top, endPoint: .bottom))
                                        .frame(height: 28)
                                    Rectangle()
                                        .fill(Color.white)
                                        .frame(height: 2)
                                        .shadow(color: cyan, radius: 10)
                                }
                                .position(x: geo.size.width / 2, y: 20 + (geo.size.height - 40) * scanP)
                            }
                            .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
                        }
                    }

                    if burstP > 0 && burstP < 1 {
                        ParticleBurstView(progress: burstP, color: lime, seed: 53)
                            .offset(x: -215, y: 175)
                    }
                }
                .position(x: 998 + (1 - cardIn) * 65, y: 428)
                .rotation3DEffect(
                    .degrees((1 - cardIn) * -14 + sin(localT * 1.8) * 1.1),
                    axis: (x: 0.1, y: 1, z: 0),
                    perspective: 0.55
                )
                .opacity(cardIn)
                .scaleEffect(0.94 + 0.06 * cardIn)
            }

            if cursorOpacity > 0.01 {
                MotionCursor(pressed: localT >= 0.96 && localT <= 1.12)
                    .position(cursorPos)
                    .opacity(cursorOpacity)
            }
        }
        .opacity(alpha)
    }
}

// MARK: - Scene 6: Smart Folder Organize & ZIP Archive [18.6s .. 22.0s]

private struct WebScene6OrganizeZip: View {
    let localT: Double
    let duration: Double

    private let violet = Color(red: 0.68, green: 0.52, blue: 1.0)
    private let cyan = Color(red: 0.28, green: 0.80, blue: 0.98)
    private let amber = Color(red: 1.0, green: 0.70, blue: 0.24)
    private let lime = Color(red: 0.54, green: 0.94, blue: 0.42)
    private let ringScale: CGFloat = 1.28

    private var folderSlices: [RingSlice] {
        var s = DefaultRings.defaultSlices(for: .files)
        if !s.isEmpty { s[0] = .tool(.folderOrganize) }
        return s
    }

    var body: some View {
        let slices = folderSlices
        let fadeIn = WebEase.smoothstep(localT, from: 0.0, to: 0.28)
        let fadeOut = 1.0 - WebEase.smoothstep(localT, from: duration - 0.34, to: duration)
        let alpha = fadeIn * fadeOut

        let ringIn = WebEase.spring(WebEase.progress(localT, from: 0.12, to: 0.62))
        let splitP = WebEase.inOutCubic(WebEase.progress(localT, from: 0.98, to: 1.50))
        let ringCenter = CGPoint(x: WebEase.lerp(720, 375, splitP), y: 425)

        // index 0 = .folderOrganize
        let targetPt = WebEase.iconWorldPoint(
            style: .glass,
            index: 0,
            count: slices.count,
            ringCenter: ringCenter,
            scale: ringScale
        )
        let isHovered = localT >= 0.64 && localT < 3.25
        let clickPulse = WebEase.progress(localT, from: 0.92, to: 1.34)

        let cardIn = WebEase.spring(WebEase.progress(localT, from: 1.12, to: 1.66))
        let tetherP = WebEase.outCubic(WebEase.progress(localT, from: 1.00, to: 1.58))
        let sortP = WebEase.inOutCubic(WebEase.progress(localT, from: 1.56, to: 2.48))
        let doneP = WebEase.spring(WebEase.progress(localT, from: 2.46, to: 2.84))
        let burstP = WebEase.progress(localT, from: 2.48, to: 3.05)

        let cursorPos: CGPoint = {
            let startPt = CGPoint(x: 650, y: 505)
            if localT < 0.94 {
                let u = WebEase.inOutCubic(WebEase.progress(localT, from: 0.14, to: 0.88))
                return WebEase.quadBezier(p0: startPt, p1: CGPoint(x: 690, y: 380), p2: targetPt, u: u)
            } else {
                let u = WebEase.outCubic(WebEase.progress(localT, from: 1.14, to: 1.58))
                return WebEase.quadBezier(p0: targetPt, p1: CGPoint(x: 560, y: 310), p2: CGPoint(x: 630, y: 440), u: u)
            }
        }()
        let cursorOpacity = WebEase.smoothstep(localT, from: 0.05, to: 0.20)
            * (1.0 - WebEase.smoothstep(localT, from: 1.32, to: 1.72))

        return ZStack {
            if tetherP > 0.01 {
                EnergyTetherView(
                    from: targetPt,
                    to: CGPoint(x: 722, y: 425),
                    color: violet,
                    progress: tetherP,
                    pulsePhase: localT * 1.6
                )
                .opacity(cardIn * 0.92)
            }

            VStack(spacing: 24) {
                RingOverlayView(
                    slices: slices,
                    hoveredIndex: isHovered ? 0 : nil,
                    style: .glass,
                    material: .solid,
                    accentColor: violet,
                    centerTitle: "12 файлов",
                    centerSubtitle: "84 МБ",
                    isSubring: false,
                    isStarter: false,
                    useOfflineMaterialFallback: true
                )
                .scaleEffect(ringScale * (0.78 + 0.22 * ringIn))
                .opacity(ringIn)

                KeycapHUD(
                    label: "Папка + ⌥",
                    isPressed: localT >= 0.12 && localT < 1.08,
                    accent: violet
                )
                .opacity(ringIn)
            }
            .position(x: ringCenter.x, y: ringCenter.y + 38)

            if clickPulse > 0 && clickPulse < 1 {
                ClickRipple(progress: clickPulse, color: violet, maxRadius: 56)
                    .position(targetPt)
            }

            if cardIn > 0.01 {
                ZStack {
                    VStack(alignment: .leading, spacing: 18) {
                        HStack {
                            HStack(spacing: 10) {
                                Image(systemName: "folder.badge.gearshape")
                                    .font(.system(size: 20, weight: .semibold))
                                    .foregroundStyle(violet)
                                Text("Умный порядок и ZIP")
                                    .font(.system(size: 21, weight: .bold))
                                    .foregroundStyle(.white)
                            }
                            Spacer()
                            Text("12 файлов")
                                .font(.system(size: 13.5, weight: .bold, design: .rounded))
                                .foregroundStyle(violet)
                                .padding(.horizontal, 11)
                                .padding(.vertical, 5)
                                .background(Capsule().fill(violet.opacity(0.16)))
                        }

                        // 3 animated category folders filling up with live counters!
                        HStack(spacing: 12) {
                            folderBucket(
                                title: "Фото",
                                symbol: "photo.stack.fill",
                                count: Int(round(5 * sortP)),
                                target: 5,
                                color: amber,
                                progress: sortP
                            )
                            folderBucket(
                                title: "Документы",
                                symbol: "doc.text.fill",
                                count: Int(round(4 * sortP)),
                                target: 4,
                                color: cyan,
                                progress: sortP
                            )
                            folderBucket(
                                title: "Видео",
                                symbol: "film.fill",
                                count: Int(round(3 * sortP)),
                                target: 3,
                                color: violet,
                                progress: sortP
                            )
                        }

                        // ZIP pack row
                        HStack(spacing: 14) {
                            ZStack {
                                RoundedRectangle(cornerRadius: 11, style: .continuous)
                                    .fill(violet.opacity(0.18))
                                    .frame(width: 44, height: 44)
                                Image(systemName: "doc.zipper")
                                    .font(.system(size: 20, weight: .semibold))
                                    .foregroundStyle(violet)
                            }
                            VStack(alignment: .leading, spacing: 3) {
                                Text("project_pack.zip")
                                    .font(.system(size: 15.5, weight: .semibold, design: .monospaced))
                                    .foregroundStyle(.white)
                                Text("Сортировка по типам + быстрый архив в 1 клик")
                                    .font(.system(size: 13, weight: .medium))
                                    .foregroundStyle(Color.white.opacity(0.62))
                            }
                            Spacer()
                            Text(String(format: "%.0f МБ", WebEase.lerp(84, 51, sortP)))
                                .font(.system(size: 15, weight: .bold, design: .rounded))
                                .monospacedDigit()
                                .foregroundStyle(sortP > 0.7 ? lime : .white)
                        }
                        .padding(14)
                        .background(
                            RoundedRectangle(cornerRadius: 15, style: .continuous)
                                .fill(Color.white.opacity(0.05))
                                .overlay(RoundedRectangle(cornerRadius: 15).stroke(Color.white.opacity(0.09), lineWidth: 1))
                        )

                        // Bottom live status -> green success
                        ZStack {
                            HStack(spacing: 10) {
                                Circle().fill(violet).frame(width: 8, height: 8)
                                Text("Раскладываем файлы по папкам...")
                                    .font(.system(size: 14, weight: .medium))
                                    .foregroundStyle(Color.white.opacity(0.72))
                                Spacer()
                                Text("\(Int(sortP * 12))/12")
                                    .font(.system(size: 14, weight: .bold, design: .monospaced))
                                    .foregroundStyle(violet)
                            }
                            .padding(.horizontal, 16)
                            .padding(.vertical, 11)
                            .background(RoundedRectangle(cornerRadius: 13).fill(Color.white.opacity(0.05)))
                            .opacity(WebEase.clamp(1.0 - doneP * 2.8))

                            HStack(spacing: 12) {
                                Image(systemName: "checkmark.circle.fill")
                                    .font(.system(size: 20))
                                    .foregroundStyle(lime)
                                Text("Порядок наведён · Есть отмена (⌘Z)")
                                    .font(.system(size: 15, weight: .semibold))
                                    .foregroundStyle(.white)
                                Spacer()
                            }
                            .padding(.horizontal, 16)
                            .padding(.vertical, 11)
                            .background(
                                RoundedRectangle(cornerRadius: 13)
                                    .fill(lime.opacity(0.14))
                                    .overlay(RoundedRectangle(cornerRadius: 13).stroke(lime.opacity(0.38), lineWidth: 1))
                            )
                            .opacity(WebEase.clamp((doneP - 0.32) * 1.6))
                            .scaleEffect(0.95 + 0.05 * doneP)
                        }
                    }
                    .padding(28)
                    .frame(width: 550)
                    .background(
                        DarkGlassCardBackdrop(
                            accent: doneP > 0.5 ? lime : violet,
                            sheenProgress: WebEase.progress(localT, from: 1.20, to: 2.15)
                        )
                    )

                    if burstP > 0 && burstP < 1 {
                        ParticleBurstView(progress: burstP, color: lime, seed: 61)
                            .offset(x: -222, y: 112)
                    }
                }
                .position(x: 998 + (1 - cardIn) * 65, y: 425)
                .rotation3DEffect(
                    .degrees((1 - cardIn) * -14 + sin(localT * 1.9) * 1.2),
                    axis: (x: 0.1, y: 1, z: 0),
                    perspective: 0.55
                )
                .opacity(cardIn)
                .scaleEffect(0.94 + 0.06 * cardIn)
            }

            if cursorOpacity > 0.01 {
                MotionCursor(pressed: localT >= 0.90 && localT <= 1.06)
                    .position(cursorPos)
                    .opacity(cursorOpacity)
            }
        }
        .opacity(alpha)
    }

    private func folderBucket(title: String, symbol: String, count: Int, target: Int, color: Color, progress: Double) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Image(systemName: symbol)
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(color)
                Spacer()
                Text("\(count)")
                    .font(.system(size: 16, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(.white)
            }
            Text(title)
                .font(.system(size: 14.5, weight: .semibold))
                .foregroundStyle(Color.white.opacity(0.90))
            ZStack(alignment: .leading) {
                Capsule().fill(Color.white.opacity(0.10)).frame(height: 5)
                Capsule().fill(color).frame(width: max(6, 128 * progress), height: 5)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity)
        .background(
            RoundedRectangle(cornerRadius: 15, style: .continuous)
                .fill(color.opacity(0.08 + 0.06 * progress))
                .overlay(
                    RoundedRectangle(cornerRadius: 15, style: .continuous)
                        .stroke(color.opacity(0.22 + 0.25 * progress), lineWidth: 1)
                )
        )
    }
}

// MARK: - Scene 7: Starter Ring ⌥⌘ + Orbital Mac Utilities [22.0s .. 25.8s]

private struct WebScene7StarterUtilities: View {
    let localT: Double
    let duration: Double

    private let slices = DefaultRings.defaultSlices(for: .starter)
    private let lime = Color(red: 0.62, green: 0.90, blue: 0.24)
    private let purple = Color(red: 0.72, green: 0.48, blue: 1.0)
    private let blue = Color(red: 0.44, green: 0.68, blue: 1.0)
    private let amber = Color(red: 1.0, green: 0.68, blue: 0.16)
    private let ringScale: CGFloat = 1.24

    var body: some View {
        let fadeIn = WebEase.smoothstep(localT, from: 0.0, to: 0.28)
        let fadeOut = 1.0 - WebEase.smoothstep(localT, from: duration - 0.34, to: duration)
        let alpha = fadeIn * fadeOut

        let ringCenter = CGPoint(x: 720, y: 422)
        let ringIn = WebEase.spring(WebEase.progress(localT, from: 0.10, to: 0.62))

        // Smooth continuous Liquid bulge sweeping clockwise through Music(6) -> Clipboard(0) -> KeepAwake(3) -> Shelf(7)
        let sweepNorm = WebEase.progress(localT, from: 0.50, to: 3.25)
        let startDeg = RingAngleMath.midAngleDegrees(index: 6, count: slices.count)
        let continuousDeg = startDeg + sweepNorm * 360.0
        let bulgeRad = continuousDeg * .pi / 180.0

        // Active sector matching bulge angle smoothly
        let hoveredIdx: Int? = {
            guard localT >= 0.45 else { return nil }
            var norm = (continuousDeg + 90.0).truncatingRemainder(dividingBy: 360.0)
            if norm < 0 { norm += 360.0 }
            let idx = Int(floor(norm / (360.0 / Double(slices.count)))) % slices.count
            return idx
        }()

        // Staggered orbital widgets appearing as the bulge visits their sectors
        let wMusic = WebEase.spring(WebEase.progress(localT, from: 0.55, to: 1.08))
        let wClip  = WebEase.spring(WebEase.progress(localT, from: 1.05, to: 1.58))
        let wAwake = WebEase.spring(WebEase.progress(localT, from: 1.55, to: 2.08))
        let wShelf = WebEase.spring(WebEase.progress(localT, from: 2.02, to: 2.55))

        // Gentle independent floating levitation
        let float1 = sin(localT * 2.1 + 0.0) * 5.0
        let float2 = sin(localT * 2.1 + 1.5) * 5.0
        let float3 = sin(localT * 2.1 + 3.0) * 5.0
        let float4 = sin(localT * 2.1 + 4.5) * 5.0

        let musicPt = CGPoint(x: 245, y: 262 + float1)
        let clipPt  = CGPoint(x: 245, y: 552 + float2)
        let awakePt = CGPoint(x: 1195, y: 262 + float3)
        let shelfPt = CGPoint(x: 1195, y: 552 + float4)

        return ZStack {
            // Subtle luminous connecting tethers from center ring to all 4 orbital widgets
            if wMusic > 0.05 {
                EnergyTetherView(
                    from: WebEase.iconWorldPoint(style: .liquid, index: 6, count: 8, ringCenter: ringCenter, scale: ringScale),
                    to: CGPoint(x: musicPt.x + 168, y: musicPt.y + 10),
                    color: purple,
                    progress: wMusic,
                    pulsePhase: localT * 1.3
                )
                .opacity(wMusic * 0.62)
            }
            if wClip > 0.05 {
                EnergyTetherView(
                    from: WebEase.iconWorldPoint(style: .liquid, index: 5, count: 8, ringCenter: ringCenter, scale: ringScale),
                    to: CGPoint(x: clipPt.x + 168, y: clipPt.y - 10),
                    color: blue,
                    progress: wClip,
                    pulsePhase: localT * 1.3 + 0.4
                )
                .opacity(wClip * 0.62)
            }
            if wAwake > 0.05 {
                EnergyTetherView(
                    from: WebEase.iconWorldPoint(style: .liquid, index: 1, count: 8, ringCenter: ringCenter, scale: ringScale),
                    to: CGPoint(x: awakePt.x - 168, y: awakePt.y + 10),
                    color: lime,
                    progress: wAwake,
                    pulsePhase: localT * 1.3 + 0.8
                )
                .opacity(wAwake * 0.62)
            }
            if wShelf > 0.05 {
                EnergyTetherView(
                    from: WebEase.iconWorldPoint(style: .liquid, index: 3, count: 8, ringCenter: ringCenter, scale: ringScale),
                    to: CGPoint(x: shelfPt.x - 168, y: shelfPt.y - 10),
                    color: amber,
                    progress: wShelf,
                    pulsePhase: localT * 1.3 + 1.2
                )
                .opacity(wShelf * 0.62)
            }

            // Center Starter Ring (Liquid with continuous bulge)
            VStack(spacing: 22) {
                RingOverlayView(
                    slices: slices,
                    hoveredIndex: hoveredIdx,
                    style: .liquid,
                    material: .solid,
                    accentColor: purple,
                    centerTitle: "Утилиты",
                    centerSubtitle: "⌥ ⌘",
                    isSubring: false,
                    isStarter: true,
                    useOfflineMaterialFallback: true,
                    continuousBulgeAngle: bulgeRad,
                    bulgeAmountOverride: localT >= 0.45 ? 1.0 : 0.0
                )
                .scaleEffect(ringScale * (0.78 + 0.22 * ringIn))
                .opacity(ringIn)

                HStack(spacing: 8) {
                    KeycapHUD(label: "⌥", isPressed: localT >= 0.08 && localT < 0.72, accent: lime)
                    KeycapHUD(label: "⌘", isPressed: localT >= 0.08 && localT < 0.72, accent: lime)
                }
                .opacity(ringIn)
            }
            .position(x: ringCenter.x, y: ringCenter.y + 34)

            // 1. Top-left: Floating Apple Music Edge Widget with synced lyrics line
            musicWidget(t: localT)
                .frame(width: 336)
                .position(musicPt)
                .opacity(wMusic)
                .scaleEffect(0.84 + 0.16 * wMusic)

            // 2. Bottom-left: Clipboard Queue Widget (clean, unclipped copy)
            clipboardWidget
                .frame(width: 336)
                .position(clipPt)
                .opacity(wClip)
                .scaleEffect(0.84 + 0.16 * wClip)

            // 3. Top-right: Keep Awake Widget (clean pills, no dangling dot!)
            keepAwakeWidget(t: localT)
                .frame(width: 336)
                .position(awakePt)
                .opacity(wAwake)
                .scaleEffect(0.84 + 0.16 * wAwake)

            // 4. Bottom-right: Float Shelf Widget ("3 файла")
            floatShelfWidget
                .frame(width: 336)
                .position(shelfPt)
                .opacity(wShelf)
                .scaleEffect(0.84 + 0.16 * wShelf)
        }
        .opacity(alpha)
    }

    private func musicWidget(t: Double) -> some View {
        VStack(spacing: 12) {
            HStack(spacing: 13) {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(LinearGradient(colors: [purple, blue], startPoint: .topLeading, endPoint: .bottomTrailing))
                    .frame(width: 50, height: 50)
                    .overlay(
                        Image(systemName: "music.note")
                            .font(.system(size: 22, weight: .semibold))
                            .foregroundStyle(.white)
                    )
                    .shadow(color: purple.opacity(0.45), radius: 8)

                VStack(alignment: .leading, spacing: 3) {
                    Text("Midnight City")
                        .font(.system(size: 16.5, weight: .bold))
                        .foregroundStyle(.white)
                    Text("M83 · Apple Music")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(Color.white.opacity(0.64))
                }
                Spacer()

                // Live 4-bar equalizer
                HStack(alignment: .bottom, spacing: 3.5) {
                    ForEach(0..<4, id: \.self) { i in
                        let h = 6.0 + 16.0 * (0.5 + 0.5 * sin(t * 9.0 + Double(i) * 1.45))
                        Capsule()
                            .fill(lime)
                            .frame(width: 3.5, height: h)
                    }
                }
                .frame(height: 22)
            }

            // Synced lyrics highlight pill
            HStack(spacing: 8) {
                Image(systemName: "quote.bubble.fill")
                    .font(.system(size: 12))
                    .foregroundStyle(lime)
                Text("Waiting in a car, waiting for a ride...")
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundStyle(Color.white.opacity(0.82))
                    .lineLimit(1)
                Spacer()
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(RoundedRectangle(cornerRadius: 9).fill(Color.white.opacity(0.055)))

            // Progress bar
            ZStack(alignment: .leading) {
                Capsule().fill(Color.white.opacity(0.14)).frame(height: 4.5)
                Capsule()
                    .fill(LinearGradient(colors: [purple, lime], startPoint: .leading, endPoint: .trailing))
                    .frame(width: 115 + CGFloat(t * 28), height: 4.5)
            }

            HStack(spacing: 20) {
                Image(systemName: "backward.fill").font(.system(size: 14)).foregroundStyle(Color.white.opacity(0.75))
                Image(systemName: "pause.circle.fill").font(.system(size: 24)).foregroundStyle(.white)
                Image(systemName: "forward.fill").font(.system(size: 14)).foregroundStyle(Color.white.opacity(0.75))
                Spacer()
                Text("Текст песни")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(lime)
            }
        }
        .padding(18)
        .background(DarkGlassCardBackdrop(accent: purple, cornerRadius: 20))
    }

    private var clipboardWidget: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Image(systemName: "clipboard.fill")
                    .font(.system(size: 15))
                    .foregroundStyle(blue)
                Text("Буфер обмена")
                    .font(.system(size: 16, weight: .bold))
                    .foregroundStyle(.white)
                Spacer()
                Text("Очередь · 3")
                    .font(.system(size: 12.5, weight: .bold))
                    .foregroundStyle(blue)
            }
            ForEach([
                ("link", "ringoring.app/download"),
                ("photo", "hero_shot.png · 4K"),
                ("bolt.fill", "⌘V Очередь из 3 шагов")
            ], id: \.1) { icon, label in
                HStack(spacing: 10) {
                    Image(systemName: icon)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(blue.opacity(0.9))
                        .frame(width: 18)
                    Text(label)
                        .font(.system(size: 13.5, weight: .medium))
                        .foregroundStyle(Color.white.opacity(0.88))
                        .lineLimit(1)
                    Spacer()
                }
                .padding(.horizontal, 11)
                .padding(.vertical, 8)
                .background(RoundedRectangle(cornerRadius: 10).fill(Color.white.opacity(0.06)))
            }
        }
        .padding(18)
        .background(DarkGlassCardBackdrop(accent: blue, cornerRadius: 20))
    }

    private func keepAwakeWidget(t: Double) -> some View {
        let secsLeft = max(0, 10800 - Int(t * 2))
        let h = secsLeft / 3600
        let m = (secsLeft % 3600) / 60
        let s = secsLeft % 60

        return VStack(alignment: .leading, spacing: 13) {
            HStack(spacing: 9) {
                Image(systemName: "bolt.fill")
                    .font(.system(size: 16, weight: .bold))
                    .foregroundStyle(lime)
                Image(systemName: "laptopcomputer.slash")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(amber)
                Text(String(format: "Не спит · %d:%02d:%02d", h, m, s))
                    .font(.system(size: 16, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(.white)
                Spacer()
                Image(systemName: "moon.stars.fill")
                    .font(.system(size: 15))
                    .foregroundStyle(blue)
            }
            .padding(.horizontal, 13)
            .padding(.vertical, 10)
            .background(
                Capsule()
                    .fill(Color.white.opacity(0.07))
                    .overlay(Capsule().stroke(lime.opacity(0.45), lineWidth: 1))
            )

            // Clean feature pills instead of dangling dot wrap
            HStack(spacing: 8) {
                Text("Закрытая крышка")
                    .font(.system(size: 12.5, weight: .semibold))
                    .foregroundStyle(amber)
                    .padding(.horizontal, 11)
                    .padding(.vertical, 6)
                    .background(Capsule().fill(amber.opacity(0.14)))

                Text("Автосон по таймеру")
                    .font(.system(size: 12.5, weight: .semibold))
                    .foregroundStyle(blue)
                    .padding(.horizontal, 11)
                    .padding(.vertical, 6)
                    .background(Capsule().fill(blue.opacity(0.14)))
            }
        }
        .padding(18)
        .background(DarkGlassCardBackdrop(accent: lime, cornerRadius: 20))
    }

    private var floatShelfWidget: some View {
        VStack(alignment: .leading, spacing: 11) {
            HStack {
                Image(systemName: "pin.fill")
                    .font(.system(size: 14))
                    .foregroundStyle(amber)
                Text("Полка файлов")
                    .font(.system(size: 16, weight: .bold))
                    .foregroundStyle(.white)
                Spacer()
                Text("3 файла")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Color.white.opacity(0.66))
            }
            HStack(spacing: -14) {
                ForEach([("photo.fill", amber), ("film.fill", blue), ("doc.richtext.fill", lime)], id: \.0) { sym, col in
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(col.opacity(0.24))
                        .overlay(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .stroke(col.opacity(0.55), lineWidth: 1.2)
                        )
                        .overlay(
                            Image(systemName: sym)
                                .font(.system(size: 20, weight: .semibold))
                                .foregroundStyle(.white)
                        )
                        .frame(width: 60, height: 60)
                        .rotationEffect(.degrees(sym == "photo.fill" ? -7 : (sym == "film.fill" ? 0 : 7)))
                }
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 3)

            Text("Поверх всех окон · Пробел — Quick Look")
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(Color.white.opacity(0.64))
                .frame(maxWidth: .infinity, alignment: .center)
        }
        .padding(18)
        .background(DarkGlassCardBackdrop(accent: amber, cornerRadius: 20))
    }
}

// MARK: - Scene 8: 5 Ring Styles Showcase & Clean Finale [25.8s .. 30.0s]

private struct WebScene8StylesAndLoop: View {
    let localT: Double
    let duration: Double

    private let slices = DefaultRings.defaultSlices(for: .images)
    private let styles: [(RingStyle, String, Color)] = [
        (.ring,   "Кольцо",  Color(red: 1.0, green: 0.62, blue: 0.04)),
        (.solar,  "Соляр",   Color(red: 0.45, green: 0.65, blue: 1.0)),
        (.glass,  "Стекло",  Color(red: 0.20, green: 0.86, blue: 0.62)),
        (.liquid, "Жидкое",  Color(red: 0.78, green: 0.48, blue: 1.0)),
        (.mono,   "Моно",    Color(red: 0.88, green: 0.90, blue: 0.96))
    ]

    var body: some View {
        let fadeIn = WebEase.smoothstep(localT, from: 0.0, to: 0.26)
        let loopFadeOut = 1.0 - WebEase.smoothstep(localT, from: duration - 0.42, to: duration)

        // 0.00..2.20: 5 styles (0.44s each)
        // 2.20..2.50: COMPLETE exit of ring + pills (zero ghosting!)
        // 2.55..3.78: Clean iconic RingoRing finale with expanding golden orbits & 3D sheen
        let stepDur = 0.44
        let rawStep = localT / stepDur
        let styleIdx = min(styles.count - 1, max(0, Int(rawStep)))
        let withinStep = rawStep - floor(rawStep)
        let popImpulse = WebEase.spring(WebEase.progress(withinStep, from: 0.0, to: 0.45))

        let ringOut = WebEase.smoothstep(localT, from: 2.15, to: 2.48)
        let ringVisible = (1.0 - ringOut) * fadeIn

        let finaleIn = WebEase.spring(WebEase.progress(localT, from: 2.54, to: 3.06))
        let finaleOpacity = WebEase.smoothstep(localT, from: 2.52, to: 2.82) * loopFadeOut
        let orbitWave = WebEase.progress(localT, from: 2.54, to: 3.90)
        let logoSheen = WebEase.progress(localT, from: 2.85, to: 3.65)

        let activeStyle = styles[styleIdx]
        let continuousAngle = (localT * 2.9 - .pi / 2.0)
        let hoveredIdx = Int((localT * 3.6).truncatingRemainder(dividingBy: 8.0))

        return ZStack {
            if ringVisible > 0.005 {
                stylesShowcaseLayer(
                    activeStyle: activeStyle,
                    styleIdx: styleIdx,
                    hoveredIdx: hoveredIdx,
                    continuousAngle: continuousAngle,
                    popImpulse: popImpulse,
                    ringOut: ringOut,
                    ringVisible: ringVisible
                )
            }

            if finaleOpacity > 0.005 {
                finaleLayer(
                    orbitWave: orbitWave,
                    logoSheen: logoSheen,
                    finaleIn: finaleIn,
                    finaleOpacity: finaleOpacity
                )
            }
        }
    }

    private func stylesShowcaseLayer(
        activeStyle: (RingStyle, String, Color),
        styleIdx: Int,
        hoveredIdx: Int,
        continuousAngle: Double,
        popImpulse: Double,
        ringOut: Double,
        ringVisible: Double
    ) -> some View {
        let finalScale = CGFloat(1.32 * (0.93 + 0.07 * popImpulse) * (1.0 - 0.35 * ringOut))
        return VStack(spacing: 42) {
            RingOverlayView(
                slices: slices,
                hoveredIndex: hoveredIdx,
                style: activeStyle.0,
                material: .solid,
                accentColor: activeStyle.2,
                centerTitle: activeStyle.1,
                centerSubtitle: "Стиль",
                isSubring: false,
                isStarter: false,
                useOfflineMaterialFallback: true,
                continuousBulgeAngle: continuousAngle,
                bulgeAmountOverride: 1.0
            )
            .scaleEffect(finalScale)
            .blur(radius: CGFloat(ringOut * 10))

            HStack(spacing: 12) {
                ForEach(0..<styles.count, id: \.self) { idx in
                    let item = styles[idx]
                    let active = idx == styleIdx
                    Text(item.1)
                        .font(.system(size: 15, weight: .semibold, design: .rounded))
                        .foregroundStyle(active ? Color.black : Color.white.opacity(0.68))
                        .padding(.horizontal, 20)
                        .padding(.vertical, 9)
                        .background(
                            Capsule()
                                .fill(active ? Color.white : Color.white.opacity(0.08))
                                .overlay(
                                    Capsule().stroke(active ? Color.white : Color.white.opacity(0.10), lineWidth: 1)
                                )
                        )
                        .shadow(color: active ? item.2.opacity(0.55) : .clear, radius: 14, x: 0, y: 4)
                        .scaleEffect(active ? 1.06 : 1.0)
                }
            }
            .blur(radius: CGFloat(ringOut * 8))
            .offset(y: CGFloat(ringOut * 22))
        }
        .opacity(ringVisible)
    }

    private func finaleLayer(
        orbitWave: Double,
        logoSheen: Double,
        finaleIn: Double,
        finaleOpacity: Double
    ) -> some View {
        ZStack {
            ForEach(0..<3, id: \.self) { idx in
                let w = WebEase.clamp(orbitWave * 1.3 - Double(idx) * 0.22)
                let radius = CGFloat(85.0 + w * (220.0 + Double(idx) * 70.0))
                let strokeAlpha = (1.0 - w) * 0.36
                Circle()
                    .stroke(
                        Color(red: 1.0, green: 0.72, blue: 0.22).opacity(strokeAlpha),
                        lineWidth: CGFloat(1.8 - w * 1.1)
                    )
                    .frame(width: radius * 2, height: radius * 2)
                    .offset(y: -58)
            }

            VStack(spacing: 22) {
                RingoMascotBadge(sheenProgress: logoSheen)
                    .frame(width: 136, height: 136)
                    .shadow(color: Color(red: 1.0, green: 0.65, blue: 0.14).opacity(0.45), radius: 36, x: 0, y: 12)

                Text("RingoRing")
                    .font(.system(size: 56, weight: .bold, design: .rounded))
                    .tracking(-1.4)
                    .foregroundStyle(.white)

                Text("Всё под курсором. 100% локально на твоём Mac.")
                    .font(.system(size: 22, weight: .medium))
                    .foregroundStyle(Color.white.opacity(0.72))
            }
        }
        .scaleEffect(CGFloat(0.84 + 0.16 * finaleIn))
        .opacity(finaleOpacity)
    }
}

// MARK: - Rich Motion Primitives (Energy Tether, Particle Burst, Glass Backdrop, Illustrations)

/// Luminous animated Bezier connector with traveling light pulse linking ring sector -> result card
private struct EnergyTetherView: View {
    let from: CGPoint
    let to: CGPoint
    let color: Color
    let progress: Double
    let pulsePhase: Double

    var body: some View {
        let p = WebEase.clamp(progress)
        let ctrl1 = CGPoint(x: from.x + (to.x - from.x) * 0.45, y: from.y)
        let ctrl2 = CGPoint(x: from.x + (to.x - from.x) * 0.55, y: to.y)
        let pulseU = pulsePhase.truncatingRemainder(dividingBy: 1.0)
        let clampedPulseU = min(p, max(0, pulseU))

        ZStack {
            // Soft outer glow cable
            CubicCurveShape(from: from, to: to, c1: ctrl1, c2: ctrl2)
                .trim(from: 0, to: p)
                .stroke(color.opacity(0.28), style: StrokeStyle(lineWidth: 7, lineCap: .round))
                .blur(radius: 5)

            // Core luminous filament
            CubicCurveShape(from: from, to: to, c1: ctrl1, c2: ctrl2)
                .trim(from: 0, to: p)
                .stroke(
                    LinearGradient(colors: [color, Color.white.opacity(0.9), color], startPoint: .leading, endPoint: .trailing),
                    style: StrokeStyle(lineWidth: 2, lineCap: .round)
                )

            // Traveling energy photon dot
            if p > 0.12 {
                let pt = cubicPoint(from: from, c1: ctrl1, c2: ctrl2, to: to, t: CGFloat(clampedPulseU))
                Circle()
                    .fill(Color.white)
                    .frame(width: 7, height: 7)
                    .shadow(color: color, radius: 10)
                    .position(pt)
            }
        }
    }

    private func cubicPoint(from p0: CGPoint, c1 p1: CGPoint, c2 p2: CGPoint, to p3: CGPoint, t: CGFloat) -> CGPoint {
        let inv = 1 - t
        let x = inv * inv * inv * p0.x + 3 * inv * inv * t * p1.x + 3 * inv * t * t * p2.x + t * t * t * p3.x
        let y = inv * inv * inv * p0.y + 3 * inv * inv * t * p1.y + 3 * inv * t * t * p2.y + t * t * t * p3.y
        return CGPoint(x: x, y: y)
    }
}

private struct CubicCurveShape: Shape {
    let from: CGPoint
    let to: CGPoint
    let c1: CGPoint
    let c2: CGPoint

    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: from)
        path.addCurve(to: to, control1: c1, control2: c2)
        return path
    }
}

/// Crisp 12-spark completion micro-burst
private struct ParticleBurstView: View {
    let progress: Double
    let color: Color
    let seed: Int

    var body: some View {
        let p = WebEase.outCubic(progress)
        let alpha = (1.0 - WebEase.clamp(progress)) * 0.95

        Canvas { ctx, size in
            let center = CGPoint(x: size.width / 2, y: size.height / 2)
            for i in 0..<12 {
                let angle = (Double(i) / 12.0) * 2.0 * .pi + Double(seed % 5) * 0.19
                let dist = (14.0 + Double((i * 7 + seed) % 5) * 7.5) * p
                let r = (2.6 - 1.5 * p)
                let pt = CGPoint(x: center.x + cos(angle) * dist, y: center.y + sin(angle) * dist)
                ctx.fill(
                    Path(ellipseIn: CGRect(x: pt.x - r, y: pt.y - r, width: r * 2, height: r * 2)),
                    with: .color(i % 3 == 0 ? Color.white.opacity(alpha) : color.opacity(alpha))
                )
            }
        }
        .frame(width: 110, height: 110)
        .allowsHitTesting(false)
    }
}

/// Premium dark glass card with top specular rim + animated diagonal specular sheen sweep
private struct DarkGlassCardBackdrop: View {
    let accent: Color
    var cornerRadius: CGFloat = 24
    var sheenProgress: Double = 0

    var body: some View {
        let sheen = sheenProgress.truncatingRemainder(dividingBy: 1.0)
        let showSheen = sheenProgress > 0.01 && sheen > 0.01 && sheen < 0.99

        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
            .fill(Color(red: 0.082, green: 0.088, blue: 0.112).opacity(0.95))
            .overlay(
                // Subtle top inner luminance
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [Color.white.opacity(0.06), .clear],
                            startPoint: .top,
                            endPoint: .center
                        )
                    )
            )
            .overlay {
                if showSheen {
                    GeometryReader { geo in
                        let travel = geo.size.width + 260
                        Rectangle()
                            .fill(
                                LinearGradient(
                                    colors: [.clear, Color.white.opacity(0.11), .clear],
                                    startPoint: .leading,
                                    endPoint: .trailing
                                )
                            )
                            .frame(width: 140, height: geo.size.height * 1.8)
                            .rotationEffect(.degrees(24))
                            .position(x: -130 + travel * sheen, y: geo.size.height / 2)
                    }
                    .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
                }
            }
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .stroke(
                        LinearGradient(
                            colors: [Color.white.opacity(0.28), accent.opacity(0.28), Color.white.opacity(0.05)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        lineWidth: 1.15
                    )
            )
            .shadow(color: Color.black.opacity(0.58), radius: 34, x: 0, y: 18)
            .shadow(color: accent.opacity(0.12), radius: 22, x: 0, y: 0)
    }
}

/// Stylized landscape thumbnail for Photo Conversion card
private struct StylizedPhotoThumb: View {
    let accent: Color

    var body: some View {
        ZStack {
            LinearGradient(
                colors: [
                    Color(red: 0.16, green: 0.18, blue: 0.36),
                    Color(red: 0.85, green: 0.42, blue: 0.24),
                    accent
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            Circle()
                .fill(Color.white.opacity(0.92))
                .frame(width: 14, height: 14)
                .offset(x: 16, y: -11)
                .shadow(color: accent, radius: 6)

            // Mountain silhouettes
            Path { p in
                p.move(to: CGPoint(x: 0, y: 56))
                p.addLine(to: CGPoint(x: 24, y: 26))
                p.addLine(to: CGPoint(x: 42, y: 42))
                p.addLine(to: CGPoint(x: 58, y: 22))
                p.addLine(to: CGPoint(x: 72, y: 56))
                p.closeSubpath()
            }
            .fill(Color(red: 0.09, green: 0.10, blue: 0.16).opacity(0.88))
        }
        .clipShape(RoundedRectangle(cornerRadius: 13, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 13, style: .continuous)
                .stroke(Color.white.opacity(0.22), lineWidth: 1)
        )
    }
}

/// Dark transparency checkerboard for AI background removal preview
private struct AlphaCheckerboard: View {
    let tileSize: CGFloat

    var body: some View {
        Canvas { ctx, size in
            let c1 = Color(red: 0.10, green: 0.11, blue: 0.14)
            let c2 = Color(red: 0.15, green: 0.16, blue: 0.20)
            let cols = Int(ceil(size.width / tileSize))
            let rows = Int(ceil(size.height / tileSize))
            for r in 0..<rows {
                for c in 0..<cols {
                    let rect = CGRect(x: CGFloat(c) * tileSize, y: CGFloat(r) * tileSize, width: tileSize, height: tileSize)
                    ctx.fill(Path(rect), with: .color((r + c).isMultiple(of: 2) ? c1 : c2))
                }
            }
        }
    }
}

/// Stylized Apple-like foreground silhouette with optional neon rim highlight
private struct ForegroundSubjectIllustration: View {
    let rimGlow: Color

    var body: some View {
        ZStack {
            // Shoulders / torso
            RoundedRectangle(cornerRadius: 46, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [Color(red: 0.22, green: 0.26, blue: 0.36), Color(red: 0.13, green: 0.15, blue: 0.22)],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 46, style: .continuous)
                        .stroke(rimGlow.opacity(0.85), lineWidth: 2)
                )
                .frame(width: 126, height: 84)
                .offset(y: 52)
                .shadow(color: rimGlow.opacity(0.55), radius: 12)

            // Head
            Circle()
                .fill(
                    LinearGradient(
                        colors: [Color(red: 0.96, green: 0.80, blue: 0.68), Color(red: 0.82, green: 0.60, blue: 0.48)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                .overlay(Circle().stroke(rimGlow.opacity(0.85), lineWidth: 2))
                .frame(width: 64, height: 64)
                .offset(y: -22)
                .shadow(color: rimGlow.opacity(0.55), radius: 12)

            // Stylized studio headphones arc
            Circle()
                .trim(from: 0.52, to: 0.98)
                .stroke(Color.white.opacity(0.92), style: StrokeStyle(lineWidth: 5, lineCap: .round))
                .frame(width: 78, height: 78)
                .offset(y: -24)
        }
    }
}

/// Animated 5-frame filmstrip + live audio waveform for Video Compression scene
private struct FilmstripTimelineView: View {
    let progress: Double
    let time: Double
    let accent: Color
    let lime: Color

    var body: some View {
        VStack(spacing: 8) {
            framesStrip
                .frame(height: 50)
            waveformBar
                .frame(height: 20)
        }
        .padding(10)
        .background(
            RoundedRectangle(cornerRadius: 15, style: .continuous)
                .fill(Color.white.opacity(0.04))
                .overlay(RoundedRectangle(cornerRadius: 15).stroke(Color.white.opacity(0.09), lineWidth: 1))
        )
    }

    private var framesStrip: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height
            let tintW = max(CGFloat(0), w * CGFloat(progress))
            let headX = max(CGFloat(4), (w - 8) * CGFloat(progress))
            ZStack(alignment: .leading) {
                HStack(spacing: 4) {
                    ForEach(0..<5, id: \.self) { idx in
                        filmFrameCell(idx: idx)
                    }
                }
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(accent.opacity(0.18))
                    .frame(width: tintW)
                Rectangle()
                    .fill(Color.white)
                    .frame(width: 2.5, height: h + 6)
                    .shadow(color: accent, radius: 8)
                    .offset(x: headX)
            }
        }
    }

    private func filmFrameCell(idx: Int) -> some View {
        let hue = 0.56 + Double(idx) * 0.045
        let c1 = Color(hue: hue, saturation: 0.55, brightness: 0.45)
        let c2 = Color(hue: hue + 0.08, saturation: 0.65, brightness: 0.24)
        return RoundedRectangle(cornerRadius: 7, style: .continuous)
            .fill(LinearGradient(colors: [c1, c2], startPoint: .topLeading, endPoint: .bottomTrailing))
            .overlay(
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .stroke(Color.white.opacity(0.14), lineWidth: 0.8)
            )
    }

    private var waveformBar: some View {
        Canvas { ctx, size in
            let count = 42
            let step = size.width / CGFloat(count)
            for i in 0..<count {
                let norm = Double(i) / Double(count)
                let waveVal = abs(sin(Double(i) * 0.55 + time * 4.0) * cos(Double(i) * 0.28))
                let amp = 0.25 + 0.75 * waveVal
                let barH = max(CGFloat(3.0), size.height * CGFloat(amp))
                let passed = norm <= progress
                let rect = CGRect(
                    x: CGFloat(i) * step + 1,
                    y: (size.height - barH) / 2,
                    width: max(CGFloat(2.2), step - 3.2),
                    height: barH
                )
                ctx.fill(
                    Path(roundedRect: rect, cornerRadius: 1.5),
                    with: .color(passed ? lime.opacity(0.85) : Color.white.opacity(0.22))
                )
            }
        }
    }
}

/// Vision corner detection brackets `[ ]`
private struct DetectionBrackets: View {
    let color: Color

    var body: some View {
        Canvas { ctx, size in
            let len: CGFloat = 10
            var p = Path()
            // Top-left
            p.move(to: CGPoint(x: 0, y: len))
            p.addLine(to: CGPoint(x: 0, y: 0))
            p.addLine(to: CGPoint(x: len, y: 0))
            // Top-right
            p.move(to: CGPoint(x: size.width - len, y: 0))
            p.addLine(to: CGPoint(x: size.width, y: 0))
            p.addLine(to: CGPoint(x: size.width, y: len))
            // Bottom-left
            p.move(to: CGPoint(x: 0, y: size.height - len))
            p.addLine(to: CGPoint(x: 0, y: size.height))
            p.addLine(to: CGPoint(x: len, y: size.height))
            // Bottom-right
            p.move(to: CGPoint(x: size.width - len, y: size.height))
            p.addLine(to: CGPoint(x: size.width, y: size.height))
            p.addLine(to: CGPoint(x: size.width, y: size.height - len))
            ctx.stroke(p, with: .color(color), style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
        }
    }
}

private struct KeycapHUD: View {
    let label: String
    let isPressed: Bool
    let accent: Color

    var body: some View {
        Text(label)
            .font(.system(size: 15.5, weight: .semibold, design: .rounded))
            .foregroundStyle(isPressed ? Color.black : Color.white.opacity(0.86))
            .padding(.horizontal, 20)
            .padding(.vertical, 10)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(isPressed ? accent : Color(red: 0.12, green: 0.13, blue: 0.16))
                    .overlay(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .stroke(isPressed ? Color.white.opacity(0.55) : Color.white.opacity(0.18), lineWidth: 1)
                    )
                    .shadow(color: isPressed ? accent.opacity(0.60) : Color.black.opacity(0.42), radius: isPressed ? 18 : 10, x: 0, y: isPressed ? 2 : 5)
            )
            .scaleEffect(isPressed ? 0.94 : 1.0)
    }
}

/// Crisp macOS cursor with EXACT tip hotspot at (0,0) -> offset(x: 11, y: 14) centers tip at .position()
private struct MotionCursor: View {
    var pressed: Bool = false

    var body: some View {
        ZStack {
            CursorArrowShape()
                .fill(Color.black)
                .overlay(
                    CursorArrowShape()
                        .stroke(Color.white, lineWidth: 1.9)
                )
                .shadow(color: Color.black.opacity(0.60), radius: 6, x: 0, y: 3)
        }
        .frame(width: 22, height: 28)
        .scaleEffect(pressed ? 0.87 : 1.0, anchor: .topLeading)
        .offset(x: 11, y: 14)
    }
}

private struct CursorArrowShape: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: 0, y: 0))
        p.addLine(to: CGPoint(x: 0, y: 22))
        p.addLine(to: CGPoint(x: 5.8, y: 16.8))
        p.addLine(to: CGPoint(x: 9.8, y: 25.5))
        p.addLine(to: CGPoint(x: 13.0, y: 24.0))
        p.addLine(to: CGPoint(x: 9.0, y: 15.4))
        p.addLine(to: CGPoint(x: 16.5, y: 15.0))
        p.closeSubpath()
        return p
    }
}

private struct ClickRipple: View {
    let progress: Double
    let color: Color
    let maxRadius: CGFloat

    var body: some View {
        let r = maxRadius * WebEase.outCubic(progress)
        let alpha = (1.0 - progress) * 0.82
        Circle()
            .stroke(color.opacity(alpha), lineWidth: max(1, 3.8 * (1 - progress)))
            .frame(width: r * 2, height: r * 2)
    }
}

/// Parametric calligraphic signature shape that also exposes exact (x, y) at parameter `u` so the cursor draws it live!
private struct CalligraphicSignatureShape: Shape {
    static func normalizedPoint(at u: Double) -> CGPoint {
        let t = WebEase.clamp(u)
        // Smooth flowing handwritten signature wave
        let x = 0.04 + 0.88 * t + 0.03 * sin(t * 14.0)
        let y = 0.54
            - 0.36 * sin(t * 3.14159 * 3.5) * exp(-1.15 * t)
            + 0.14 * sin(t * 3.14159 * 7.0) * (1.0 - 0.35 * t)
        return CGPoint(x: x, y: y)
    }

    static func point(at u: Double, in rect: CGRect) -> CGPoint {
        let np = normalizedPoint(at: u)
        return CGPoint(x: rect.minX + np.x * rect.width, y: rect.minY + np.y * rect.height)
    }

    func path(in rect: CGRect) -> Path {
        var p = Path()
        let steps = 96
        for i in 0...steps {
            let u = Double(i) / Double(steps)
            let pt = Self.point(at: u, in: rect)
            if i == 0 {
                p.move(to: pt)
            } else {
                p.addLine(to: pt)
            }
        }
        return p
    }
}

/// Vector RingoRing cat-ear icon badge with animated 3D specular sheen
private struct RingoMascotBadge: View {
    var sheenProgress: Double = 0

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 32, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [Color(red: 0.24, green: 0.26, blue: 0.34), Color(red: 0.11, green: 0.12, blue: 0.17)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 32, style: .continuous)
                        .stroke(
                            LinearGradient(
                                colors: [Color.white.opacity(0.32), Color.white.opacity(0.06)],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            ),
                            lineWidth: 1.5
                        )
                )

            // Cat ears + glowing ring
            ZStack {
                CatEarTriangle()
                    .fill(LinearGradient(colors: [Color(red: 1.0, green: 0.90, blue: 0.72), Color(red: 1.0, green: 0.72, blue: 0.30)], startPoint: .top, endPoint: .bottom))
                    .frame(width: 26, height: 26)
                    .rotationEffect(.degrees(-24))
                    .offset(x: -23, y: -27)

                CatEarTriangle()
                    .fill(LinearGradient(colors: [Color(red: 1.0, green: 0.90, blue: 0.72), Color(red: 1.0, green: 0.72, blue: 0.30)], startPoint: .top, endPoint: .bottom))
                    .frame(width: 26, height: 26)
                    .rotationEffect(.degrees(24))
                    .offset(x: 23, y: -27)

                Circle()
                    .stroke(
                        LinearGradient(
                            colors: [Color(red: 1.0, green: 0.94, blue: 0.78), Color(red: 1.0, green: 0.72, blue: 0.24)],
                            startPoint: .top,
                            endPoint: .bottom
                        ),
                        lineWidth: 13
                    )
                    .frame(width: 62, height: 62)
                    .offset(y: 4)
            }

            // Diagonal glass specular sweep overlaid strictly inside badge bounds
            Color.clear
                .overlay {
                    if sheenProgress > 0.01 && sheenProgress < 0.99 {
                        Rectangle()
                            .fill(
                                LinearGradient(
                                    colors: [.clear, Color.white.opacity(0.38), .clear],
                                    startPoint: .leading,
                                    endPoint: .trailing
                                )
                            )
                            .frame(width: 48, height: 220)
                            .rotationEffect(.degrees(25))
                            .offset(x: -110 + 220 * sheenProgress)
                    }
                }
        }
        .clipShape(RoundedRectangle(cornerRadius: 32, style: .continuous))
    }
}

private struct CatEarTriangle: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: rect.midX, y: rect.minY))
        p.addQuadCurve(to: CGPoint(x: rect.maxX, y: rect.maxY), control: CGPoint(x: rect.maxX * 0.92, y: rect.midY * 0.75))
        p.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
        p.addQuadCurve(to: CGPoint(x: rect.midX, y: rect.minY), control: CGPoint(x: rect.maxX * 0.08, y: rect.midY * 0.75))
        p.closeSubpath()
        return p
    }
}
