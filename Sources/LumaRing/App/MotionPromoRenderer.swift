import AppKit
import CoreGraphics
import Foundation
import SwiftUI

/// Native Apple-design 1080p 60fps Motion Promo Video Renderer for RingoRing.
/// Streams deterministic SwiftUI frames directly into ffmpeg H.264 High Profile + AAC soundtrack.
@MainActor
enum MotionPromoRenderer {
    static let width = 1920
    static let height = 1080
    static let fps = 60
    static let durationSeconds = 36.0

    static func render(to outputPath: String, audioPath: String?) {
        guard let ffmpeg = SafeFileOutput.ffmpegPath() else {
            fputs("Error: ffmpeg not found\n", stderr)
            return
        }

        let mascot = loadMascotImage()
        let outURL = URL(fileURLWithPath: outputPath)
        try? FileManager.default.createDirectory(at: outURL.deletingLastPathComponent(), withIntermediateDirectories: true)

        var args = [
            "-y",
            "-f", "rawvideo",
            "-pix_fmt", "bgra",
            "-s", "\(width)x\(height)",
            "-r", "\(fps)",
            "-i", "pipe:0"
        ]
        if let audio = audioPath, FileManager.default.fileExists(atPath: audio) {
            args += ["-i", audio, "-c:a", "aac", "-b:a", "192k", "-shortest"]
        }
        args += [
            "-c:v", "libx264",
            "-preset", "medium",
            "-crf", "16",
            "-pix_fmt", "yuv420p",
            "-movflags", "+faststart",
            outputPath
        ]

        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: ffmpeg)
        proc.arguments = args
        let inPipe = Pipe()
        proc.standardInput = inPipe
        proc.standardOutput = FileHandle.nullDevice
        proc.standardError = FileHandle.nullDevice

        do {
            try proc.run()
        } catch {
            fputs("Failed to launch ffmpeg: \(error)\n", stderr)
            return
        }

        let totalFrames = Int(durationSeconds * Double(fps))
        let bytesPerRow = width * 4
        let frameByteCount = bytesPerRow * height
        var pixelBuffer = [UInt8](repeating: 0, count: frameByteCount)
        let cs = CGColorSpaceCreateDeviceRGB()
        let bitmapInfo = CGBitmapInfo.byteOrder32Little.rawValue | CGImageAlphaInfo.premultipliedFirst.rawValue

        let fh = inPipe.fileHandleForWriting
        let photoSlices = DefaultRings.defaultSlices(for: .images)
        let starterSlices = DefaultRings.defaultSlices(for: .starter)

        for frameIdx in 0..<totalFrames {
            autoreleasepool {
                let t = Double(frameIdx) / Double(fps)
                let frameView = MotionStageView(
                    t: t,
                    mascot: mascot,
                    photoSlices: photoSlices,
                    starterSlices: starterSlices
                )
                let renderer = ImageRenderer(content: frameView)
                renderer.scale = 1.0
                if let cg = renderer.cgImage {
                    pixelBuffer.withUnsafeMutableBytes { ptr in
                        if let ctx = CGContext(
                            data: ptr.baseAddress,
                            width: width,
                            height: height,
                            bitsPerComponent: 8,
                            bytesPerRow: bytesPerRow,
                            space: cs,
                            bitmapInfo: bitmapInfo
                        ) {
                            ctx.draw(cg, in: CGRect(x: 0, y: 0, width: width, height: height))
                        }
                    }
                    let data = Data(pixelBuffer)
                    try? fh.write(contentsOf: data)
                }
            }
            if frameIdx % 180 == 0 {
                let pct = Int(Double(frameIdx) / Double(totalFrames) * 100)
                print("Rendering motion video: \(pct)% (\(frameIdx)/\(totalFrames))")
                fflush(stdout)
            }
        }

        try? fh.close()
        proc.waitUntilExit()
        print("Motion video finished: \(outputPath) (exit \(proc.terminationStatus))")
    }

    private static func loadMascotImage() -> NSImage? {
        if let url = Bundle.main.url(forResource: "AppMascot", withExtension: "png")
            ?? Bundle.module.url(forResource: "AppMascot", withExtension: "png") {
            return NSImage(contentsOf: url)
        }
        return nil
    }
}

// MARK: - Easing Utilities

private func clamp01(_ x: Double) -> Double { max(0, min(1, x)) }
private func easeOutCubic(_ x: Double) -> Double { let c = clamp01(x); return 1 - pow(1 - c, 3) }
private func easeInOutCubic(_ x: Double) -> Double {
    let c = clamp01(x)
    return c < 0.5 ? 4 * c * c * c : 1 - pow(-2 * c + 2, 3) / 2
}
private func springOut(_ x: Double) -> Double {
    let c = clamp01(x)
    if c == 0 || c == 1 { return c }
    return 1 - exp(-6.5 * c) * cos(10.5 * c)
}
private func sceneAlpha(t: Double, start: Double, end: Double, fade: Double = 0.45) -> Double {
    if t < start - 0.05 || t > end + 0.05 { return 0 }
    let fadeIn = clamp01((t - start) / fade)
    let fadeOut = clamp01((end - t) / fade)
    return min(easeOutCubic(fadeIn), easeOutCubic(fadeOut))
}

// MARK: - Master Stage View (1920 x 1080)

private struct MotionStageView: View {
    let t: Double
    let mascot: NSImage?
    let photoSlices: [RingSlice]
    let starterSlices: [RingSlice]

    var body: some View {
        ZStack {
            // Base Apple studio background transitioning smoothly to deep titanium for closing
            let darkPhase = easeInOutCubic((t - 31.0) / 0.8)
            LinearGradient(
                colors: [
                    blendColor(Color(hex: "#F5F5F7"), Color(hex: "#14161E"), p: darkPhase),
                    blendColor(Color(hex: "#FFFFFF"), Color(hex: "#0A0B0F"), p: darkPhase)
                ],
                startPoint: .top,
                endPoint: .bottom
            )

            // Scene 1: Intro (0.0 .. 4.6)
            if t < 4.8 {
                Scene1Intro(t: t, mascot: mascot)
                    .opacity(sceneAlpha(t: t, start: 0.0, end: 4.6, fade: 0.5))
            }

            // Scene 2: Drag + Option Gesture & Photo Ring (4.3 .. 10.2)
            if t >= 4.2 && t <= 10.3 {
                Scene2DragGesture(t: t - 4.5, slices: photoSlices)
                    .opacity(sceneAlpha(t: t, start: 4.3, end: 10.1, fade: 0.45))
            }

            // Scene 3: Share Safely (9.8 .. 15.2)
            if t >= 9.7 && t <= 15.3 {
                Scene3ShareSafely(t: t - 10.0)
                    .opacity(sceneAlpha(t: t, start: 9.8, end: 15.1, fade: 0.45))
            }

            // Scene 4: Video Compress + PDF Sign (14.8 .. 20.6)
            if t >= 14.7 && t <= 20.7 {
                Scene4VideoAndPDF(t: t - 15.0)
                    .opacity(sceneAlpha(t: t, start: 14.8, end: 20.5, fade: 0.45))
            }

            // Scene 5: Starter Ring ⌥⌘ + Mac Utilities (20.2 .. 26.2)
            if t >= 20.1 && t <= 26.3 {
                Scene5StarterAndUtilities(t: t - 20.5, slices: starterSlices)
                    .opacity(sceneAlpha(t: t, start: 20.2, end: 26.1, fade: 0.45))
            }

            // Scene 6: 5 Styles, 3 Materials, 4 Accents (25.8 .. 31.6)
            if t >= 25.7 && t <= 31.7 {
                Scene6LooksShowcase(t: t - 26.0, slices: photoSlices)
                    .opacity(sceneAlpha(t: t, start: 25.8, end: 31.5, fade: 0.45))
            }

            // Scene 7: Apple Keynote Closing (31.2 .. 36.0)
            if t >= 31.1 {
                Scene7Closing(t: t - 31.5, mascot: mascot)
                    .opacity(sceneAlpha(t: t, start: 31.2, end: 36.0, fade: 0.6))
            }
        }
        .frame(width: 1920, height: 1080)
        .clipped()
    }
}

// MARK: - Scene 1: Intro

private struct Scene1Intro: View {
    let t: Double
    let mascot: NSImage?

    var body: some View {
        let iconP = springOut((t - 0.15) / 0.85)
        let titleP = easeOutCubic((t - 0.55) / 0.7)
        let subP = easeOutCubic((t - 0.95) / 0.7)
        let chipsP = easeOutCubic((t - 1.45) / 0.8)

        ZStack {
            // Soft ambient Apple glow
            Circle().fill(Color(hex: "#F58E2B").opacity(0.16)).frame(width: 560, height: 560).blur(radius: 130).offset(x: -180, y: -60)
            Circle().fill(Color(hex: "#74A7FF").opacity(0.14)).frame(width: 520, height: 520).blur(radius: 130).offset(x: 200, y: 80)

            VStack(spacing: 28) {
                if let img = mascot {
                    Image(nsImage: img)
                        .resizable()
                        .frame(width: 176, height: 176)
                        .shadow(color: Color.black.opacity(0.18), radius: 28, y: 14)
                        .scaleEffect(0.72 + 0.28 * iconP)
                        .opacity(clamp01(iconP * 1.4))
                }

                VStack(spacing: 14) {
                    Text("RingoRing")
                        .font(.system(size: 86, weight: .bold))
                        .tracking(-2.2)
                        .foregroundStyle(Color(hex: "#1D1D1F"))
                        .offset(y: (1 - titleP) * 28)
                        .opacity(titleP)

                    Text("Одно кольцо. Для всего на Mac.")
                        .font(.system(size: 40, weight: .medium))
                        .tracking(-0.6)
                        .foregroundStyle(Color(hex: "#6E6E73"))
                        .offset(y: (1 - subP) * 20)
                        .opacity(subP)
                }

                HStack(spacing: 14) {
                    categoryChip("Фото", icon: "photo", color: Color(hex: "#F58E2B"))
                    categoryChip("PDF", icon: "doc.richtext", color: Color(hex: "#FF3B30"))
                    categoryChip("Видео", icon: "film", color: Color(hex: "#AF52DE"))
                    categoryChip("Аудио", icon: "waveform", color: Color(hex: "#007AFF"))
                    categoryChip("Файлы", icon: "folder", color: Color(hex: "#34C759"))
                    categoryChip("Утилиты", icon: "command", color: Color(hex: "#1D1D1F"))
                }
                .padding(.top, 12)
                .offset(y: (1 - chipsP) * 22)
                .opacity(chipsP)
            }
        }
    }

    private func categoryChip(_ label: String, icon: String, color: Color) -> some View {
        HStack(spacing: 8) {
            Image(systemName: icon).font(.system(size: 16, weight: .semibold)).foregroundStyle(color)
            Text(label).font(.system(size: 19, weight: .semibold)).foregroundStyle(Color(hex: "#1D1D1F"))
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 12)
        .background(Capsule().fill(.white).shadow(color: .black.opacity(0.06), radius: 10, y: 4))
    }
}

// MARK: - Scene 2: Drag + Option Gesture

private struct Scene2DragGesture: View {
    let t: Double
    let slices: [RingSlice]

    var body: some View {
        let ringAppear = springOut((t - 0.65) / 0.55)
        let optionPressed = t >= 0.45 && t <= 4.8
        let hovered: Int? = {
            if t < 1.3 { return nil }
            if t < 2.2 { return 0 } // Конверт
            if t < 3.1 { return 1 } // Сжать
            if t < 3.9 { return 2 } // Фон
            return 6                // Безопасно
        }()
        let resultCardP = easeOutCubic((t - 2.4) / 0.55)

        HStack(spacing: 90) {
            // Left Apple editorial headline
            VStack(alignment: .leading, spacing: 20) {
                Text("ЖЕСТ")
                    .font(.system(size: 16, weight: .bold))
                    .tracking(2.5)
                    .foregroundStyle(Color(hex: "#F58E2B"))

                Text("Перетащи файл.\nНажми ⌥.")
                    .font(.system(size: 64, weight: .bold))
                    .tracking(-1.6)
                    .foregroundStyle(Color(hex: "#1D1D1F"))
                    .lineSpacing(4)

                Text("Кольцо мгновенно открывается прямо под курсором и само подбирает инструменты под тип файла.")
                    .font(.system(size: 24, weight: .regular))
                    .foregroundStyle(Color(hex: "#6E6E73"))
                    .frame(maxWidth: 520, alignment: .leading)
                    .lineSpacing(5)

                // Keycap indicator
                HStack(spacing: 14) {
                    VStack(spacing: 4) {
                        Text("⌥").font(.system(size: 26, weight: .medium))
                        Text("option").font(.system(size: 13, weight: .medium)).foregroundStyle(.white.opacity(0.75))
                    }
                    .foregroundStyle(.white)
                    .frame(width: 82, height: 76)
                    .background(
                        RoundedRectangle(cornerRadius: 16)
                            .fill(optionPressed ? Color(hex: "#F58E2B") : Color(hex: "#1D1D1F"))
                            .shadow(color: .black.opacity(0.22), radius: 12, y: 6)
                    )
                    .scaleEffect(optionPressed ? 0.94 : 1.0)

                    VStack(alignment: .leading, spacing: 4) {
                        Text("photo.heic · 2,4 МБ")
                            .font(.system(size: 20, weight: .semibold))
                            .foregroundStyle(Color(hex: "#1D1D1F"))
                        Text("Оригинал не перезаписывается")
                            .font(.system(size: 16))
                            .foregroundStyle(Color(hex: "#86868B"))
                    }
                }
                .padding(.top, 10)

                // Result toast card
                HStack(spacing: 14) {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 28))
                        .foregroundStyle(Color(hex: "#34C759"))
                    VStack(alignment: .leading, spacing: 2) {
                        Text("photo_compressed.jpg")
                            .font(.system(size: 19, weight: .semibold))
                            .foregroundStyle(Color(hex: "#1D1D1F"))
                        Text("412 КБ (-83%) · Сохранено рядом")
                            .font(.system(size: 15))
                            .foregroundStyle(Color(hex: "#34C759"))
                    }
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 14)
                .background(RoundedRectangle(cornerRadius: 18).fill(.white).shadow(color: .black.opacity(0.08), radius: 16, y: 6))
                .offset(y: (1 - resultCardP) * 24)
                .opacity(resultCardP)
            }

            // Right: Live macOS stage with real RingOverlayView
            ZStack {
                RoundedRectangle(cornerRadius: 34)
                    .fill(
                        LinearGradient(
                            colors: [Color(hex: "#E8EEF7"), Color(hex: "#DCE5D5")],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .frame(width: 720, height: 720)
                    .shadow(color: .black.opacity(0.10), radius: 30, y: 12)

                RingOverlayView(
                    slices: slices,
                    hoveredIndex: hovered,
                    style: .ring,
                    material: .frosted,
                    accentColor: RingAccentPreset.amber.color,
                    centerTitle: "photo.heic",
                    centerSubtitle: "2,4 МБ",
                    isSubring: false,
                    isStarter: false,
                    showOuterLabels: true,
                    useOfflineMaterialFallback: true
                )
                .scaleEffect(1.38 * (0.72 + 0.28 * ringAppear))
                .opacity(clamp01(ringAppear * 1.4))
            }
        }
        .padding(.horizontal, 120)
    }
}

// MARK: - Scene 3: Share Safely

private struct Scene3ShareSafely: View {
    let t: Double

    var body: some View {
        let scanY = easeInOutCubic((t - 0.5) / 2.3) // 0 -> 1
        let doneP = easeOutCubic((t - 2.9) / 0.5)

        HStack(spacing: 110) {
            VStack(alignment: .leading, spacing: 20) {
                HStack(spacing: 8) {
                    Image(systemName: "hand.raised.fill").foregroundStyle(Color(hex: "#007AFF"))
                    Text("ПОДЕЛИТЬСЯ БЕЗОПАСНО")
                        .font(.system(size: 15, weight: .bold))
                        .tracking(2.0)
                        .foregroundStyle(Color(hex: "#007AFF"))
                }

                Text("Делитесь смело.\nЛичное скрыто.")
                    .font(.system(size: 64, weight: .bold))
                    .tracking(-1.6)
                    .foregroundStyle(Color(hex: "#1D1D1F"))

                Text("Apple Vision и NaturalLanguage локально находят лица, имена, адреса, телефоны и номера банковских карт прямо на вашем Mac.")
                    .font(.system(size: 24))
                    .foregroundStyle(Color(hex: "#6E6E73"))
                    .frame(maxWidth: 540, alignment: .leading)
                    .lineSpacing(5)

                HStack(spacing: 10) {
                    safeBadge("Лица", icon: "face.smiling", active: scanY > 0.2)
                    safeBadge("Имена", icon: "person.text.rectangle", active: scanY > 0.35)
                    safeBadge("Адреса", icon: "mappin.and.ellipse", active: scanY > 0.52)
                    safeBadge("Карты", icon: "creditcard", active: scanY > 0.70)
                    safeBadge("Телефоны", icon: "phone", active: scanY > 0.85)
                }

                HStack(spacing: 10) {
                    Image(systemName: "checkmark.shield.fill").foregroundStyle(Color(hex: "#34C759")).font(.system(size: 22))
                    Text("Безопасная копия готова · 0 загрузок в интернет")
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundStyle(Color(hex: "#1D1D1F"))
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 12)
                .background(Capsule().fill(.white).shadow(color: .black.opacity(0.06), radius: 10, y: 4))
                .opacity(doneP)
                .offset(y: (1 - doneP) * 16)
            }

            // Right: Chat screenshot card with animated redaction scan line
            ZStack {
                RoundedRectangle(cornerRadius: 32)
                    .fill(.white)
                    .frame(width: 560, height: 680)
                    .shadow(color: .black.opacity(0.12), radius: 32, y: 14)

                VStack(alignment: .leading, spacing: 18) {
                    // Header
                    HStack(spacing: 12) {
                        ZStack {
                            Circle().fill(Color(hex: "#FF9F0A").opacity(0.25)).frame(width: 48, height: 48)
                            Image(systemName: "person.crop.circle.fill").font(.system(size: 36)).foregroundStyle(Color(hex: "#F58E2B"))
                        }
                        .blur(radius: scanY > 0.18 ? 7 : 0)

                        VStack(alignment: .leading, spacing: 2) {
                            Text("Поездка на выходные")
                                .font(.system(size: 20, weight: .bold))
                                .foregroundStyle(Color(hex: "#1D1D1F"))
                            Text("3 участника")
                                .font(.system(size: 14))
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                    }
                    Divider()

                    chatBubble(sender: "Анна Орлова", text: "Забронировала домик на субботу!", isMe: false, hideSender: scanY > 0.30, hideBody: false)
                    chatBubble(sender: nil, text: "Адрес: ул. Тверская, д. 14, Москва", isMe: false, hideSender: false, hideBody: scanY > 0.50)
                    chatBubble(sender: "Дмитрий Соколов", text: "Скинь номер карты, переведу за бронь", isMe: false, hideSender: scanY > 0.62, hideBody: false)
                    chatBubble(sender: nil, text: "4921 8830 0187 3303", isMe: true, hideSender: false, hideBody: scanY > 0.72)
                    chatBubble(sender: nil, text: "Если что, звони: +7 916 555-01-32", isMe: false, hideSender: false, hideBody: scanY > 0.85)
                    Spacer()
                }
                .padding(34)
                .frame(width: 560, height: 680)

                // Scanning laser beam
                if scanY > 0.01 && scanY < 0.99 {
                    Rectangle()
                        .fill(
                            LinearGradient(
                                colors: [.clear, Color(hex: "#007AFF").opacity(0.55), .clear],
                                startPoint: .leading,
                                endPoint: .trailing
                            )
                        )
                        .frame(width: 540, height: 5)
                        .shadow(color: Color(hex: "#007AFF"), radius: 12)
                        .offset(y: -310 + scanY * 620)
                }
            }
        }
        .padding(.horizontal, 120)
    }

    private func safeBadge(_ label: String, icon: String, active: Bool) -> some View {
        HStack(spacing: 6) {
            Image(systemName: icon).font(.system(size: 13))
            Text(label).font(.system(size: 14, weight: .semibold))
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(Capsule().fill(active ? Color(hex: "#007AFF") : Color.black.opacity(0.06)))
        .foregroundStyle(active ? .white : Color(hex: "#1D1D1F"))
    }

    private func chatBubble(sender: String?, text: String, isMe: Bool, hideSender: Bool, hideBody: Bool) -> some View {
        HStack {
            if isMe { Spacer() }
            VStack(alignment: .leading, spacing: 5) {
                if let s = sender {
                    Text(s)
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(Color(hex: "#AF52DE"))
                        .blur(radius: hideSender ? 7 : 0)
                }
                Text(text)
                    .font(.system(size: 18, weight: .medium))
                    .foregroundStyle(isMe ? .white : Color(hex: "#1D1D1F"))
                    .blur(radius: hideBody ? 8 : 0)
                    .overlay(
                        RoundedRectangle(cornerRadius: 6)
                            .fill(Color.black.opacity(hideBody ? 0.78 : 0))
                            .padding(-3)
                    )
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 13)
            .background(RoundedRectangle(cornerRadius: 18).fill(isMe ? Color(hex: "#34C759") : Color(hex: "#F2F2F7")))
            if !isMe { Spacer() }
        }
    }
}

// MARK: - Scene 4: Video Compress + PDF Sign

private struct Scene4VideoAndPDF: View {
    let t: Double

    var body: some View {
        let pComp = easeInOutCubic((t - 0.6) / 2.2)
        let signP = easeOutCubic((t - 1.1) / 2.0)
        let tickP = springOut((t - 3.1) / 0.5)
        let currentMB = 1200.0 - pComp * (1200.0 - 20.2)

        VStack(spacing: 46) {
            VStack(spacing: 12) {
                Text("ВИДЕО И PDF")
                    .font(.system(size: 16, weight: .bold))
                    .tracking(2.5)
                    .foregroundStyle(Color(hex: "#AF52DE"))
                Text("Сжатие с прогнозом. Подпись и OCR.")
                    .font(.system(size: 58, weight: .bold))
                    .tracking(-1.4)
                    .foregroundStyle(Color(hex: "#1D1D1F"))
            }

            HStack(spacing: 56) {
                // Left: Video Compress Card
                VStack(alignment: .leading, spacing: 24) {
                    HStack(spacing: 18) {
                        ZStack(alignment: .bottomTrailing) {
                            RoundedRectangle(cornerRadius: 16)
                                .fill(LinearGradient(colors: [Color(hex: "#2C3E2D"), Color(hex: "#1A221B")], startPoint: .topLeading, endPoint: .bottomTrailing))
                                .frame(width: 148, height: 96)
                                .overlay(Image(systemName: "film.fill").font(.system(size: 32)).foregroundStyle(.white.opacity(0.65)))
                            Text("0:48")
                                .font(.system(size: 14, weight: .bold, design: .monospaced))
                                .foregroundStyle(.white)
                                .padding(.horizontal, 8).padding(.vertical, 3)
                                .background(Capsule().fill(.black.opacity(0.75)))
                                .padding(8)
                        }

                        VStack(alignment: .leading, spacing: 6) {
                            Text("daisies.mov").font(.system(size: 26, weight: .bold)).foregroundStyle(Color(hex: "#1D1D1F"))
                            Text("3840 × 2160 · 0:48 · HEVC").font(.system(size: 17)).foregroundStyle(.secondary)
                        }
                        Spacer()
                        VStack(alignment: .trailing, spacing: 3) {
                            Text(currentMB >= 999 ? String(format: "%.1f ГБ", currentMB / 1000.0) : String(format: "%.1f МБ", currentMB))
                                .font(.system(size: 28, weight: .bold))
                                .foregroundStyle(pComp > 0.5 ? Color(hex: "#34C759") : Color(hex: "#1D1D1F"))
                            Text("было 1,2 ГБ").font(.system(size: 15)).foregroundStyle(.secondary)
                        }
                    }

                    // Progress bar
                    GeometryReader { geo in
                        ZStack(alignment: .leading) {
                            Capsule().fill(Color.black.opacity(0.08))
                            Capsule().fill(Color(hex: "#007AFF"))
                                .frame(width: max(24, geo.size.width * (1.0 - pComp * 0.92)))
                        }
                    }
                    .frame(height: 12)

                    HStack {
                        Text("Разрешение").font(.system(size: 19)).foregroundStyle(.secondary)
                        Spacer()
                        Text(pComp > 0.4 ? "1080p · HEVC (H.265)" : "4K Оригинал").font(.system(size: 19, weight: .semibold)).foregroundStyle(Color(hex: "#1D1D1F"))
                    }

                    HStack(spacing: 10) {
                        miniPill("В GIF", color: Color(hex: "#AF52DE"))
                        miniPill("Обрезка", color: Color(hex: "#AF52DE"))
                        miniPill("Скорость 2×", color: Color(hex: "#AF52DE"))
                        miniPill("Извлечь звук", color: Color(hex: "#AF52DE"))
                    }
                }
                .padding(34)
                .frame(width: 720, height: 390)
                .background(RoundedRectangle(cornerRadius: 28).fill(.white).shadow(color: .black.opacity(0.08), radius: 24, y: 10))

                // Right: PDF Sign & Fill Card
                VStack(alignment: .leading, spacing: 20) {
                    HStack {
                        Image(systemName: "doc.richtext.fill").font(.system(size: 24)).foregroundStyle(Color(hex: "#FF3B30"))
                        Text("Договор_2026.pdf").font(.system(size: 24, weight: .bold)).foregroundStyle(Color(hex: "#1D1D1F"))
                        Spacer()
                        Text("Подпись и OCR").font(.system(size: 15, weight: .semibold)).foregroundStyle(Color(hex: "#FF3B30"))
                            .padding(.horizontal, 12).padding(.vertical, 6)
                            .background(Capsule().fill(Color(hex: "#FF3B30").opacity(0.12)))
                    }

                    // Simulated document lines
                    VStack(alignment: .leading, spacing: 10) {
                        RoundedRectangle(cornerRadius: 4).fill(Color.black.opacity(0.08)).frame(width: 480, height: 10)
                        RoundedRectangle(cornerRadius: 4).fill(Color.black.opacity(0.08)).frame(width: 540, height: 10)
                        RoundedRectangle(cornerRadius: 4).fill(Color.black.opacity(0.08)).frame(width: 390, height: 10)
                    }
                    .padding(.vertical, 8)

                    // Animated signature stroke
                    ZStack(alignment: .bottomLeading) {
                        Path { p in
                            p.move(to: CGPoint(x: 10, y: 78))
                            p.addCurve(to: CGPoint(x: 120, y: 20), control1: CGPoint(x: 35, y: 12), control2: CGPoint(x: 85, y: 85))
                            p.addCurve(to: CGPoint(x: 245, y: 58), control1: CGPoint(x: 150, y: -5), control2: CGPoint(x: 195, y: 90))
                            p.addCurve(to: CGPoint(x: 340, y: 42), control1: CGPoint(x: 280, y: 30), control2: CGPoint(x: 310, y: 65))
                        }
                        .trim(from: 0, to: signP)
                        .stroke(Color(hex: "#1D1D1F"), style: StrokeStyle(lineWidth: 4.5, lineCap: .round, lineJoin: .round))
                        .frame(width: 360, height: 95)

                        HStack {
                            Text("ПОДПИСЬ").font(.system(size: 12, weight: .bold)).tracking(1.5).foregroundStyle(.secondary)
                            Spacer()
                            HStack(spacing: 10) {
                                Text("17 дек. 2026").font(.system(size: 16, weight: .semibold)).foregroundStyle(Color(hex: "#1D1D1F"))
                                Image(systemName: "checkmark.circle.fill").font(.system(size: 24)).foregroundStyle(Color(hex: "#34C759"))
                            }
                            .scaleEffect(0.6 + 0.4 * tickP)
                            .opacity(clamp01(tickP * 1.5))
                        }
                        .padding(.top, 98)
                    }

                    HStack(spacing: 10) {
                        miniPill("OCR поиск", color: Color(hex: "#FF3B30"))
                        miniPill("Пароль", color: Color(hex: "#FF3B30"))
                        miniPill("Склейка", color: Color(hex: "#FF3B30"))
                        miniPill("Страницы", color: Color(hex: "#FF3B30"))
                    }
                }
                .padding(34)
                .frame(width: 660, height: 390)
                .background(RoundedRectangle(cornerRadius: 28).fill(.white).shadow(color: .black.opacity(0.08), radius: 24, y: 10))
            }
        }
    }

    private func miniPill(_ text: String, color: Color) -> some View {
        Text(text)
            .font(.system(size: 14, weight: .semibold))
            .foregroundStyle(color)
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .background(Capsule().fill(color.opacity(0.10)))
    }
}

// MARK: - Scene 5: Starter Ring ⌥⌘ + Utilities

private struct Scene5StarterAndUtilities: View {
    let t: Double
    let slices: [RingSlice]

    var body: some View {
        let hovered: Int = {
            if t < 1.3 { return 0 } // Буфер
            if t < 2.5 { return 2 } // Фокус
            if t < 3.7 { return 3 } // Не спать
            return 6                // Музыка
        }()
        let cardP = easeOutCubic((t - 0.5) / 0.7)

        VStack(spacing: 34) {
            VStack(spacing: 10) {
                Text("ВЕЗДЕ НА ЭКРАНЕ · ⌥ ⌘")
                    .font(.system(size: 16, weight: .bold))
                    .tracking(2.5)
                    .foregroundStyle(Color(hex: "#007AFF"))
                Text("Весь ваш Mac — в одном кольце.")
                    .font(.system(size: 56, weight: .bold))
                    .tracking(-1.4)
                    .foregroundStyle(Color(hex: "#1D1D1F"))
            }

            HStack(spacing: 54) {
                // Left column: Clipboard + Keep Awake
                VStack(spacing: 24) {
                    utilityCard(
                        icon: "list.clipboard.fill",
                        tint: Color(hex: "#007AFF"),
                        title: "Буфер обмена",
                        subtitle: "Поиск по тексту, ссылкам, фото и файлам · Избранное · Очередь вставки",
                        highlighted: hovered == 0
                    )
                    utilityCard(
                        icon: "bolt.fill",
                        tint: Color(hex: "#34C759"),
                        title: "Не спать · 2:59:12",
                        subtitle: "Работа с закрытой крышкой · Автозащита от разряда (<15%) и перегрева",
                        highlighted: hovered == 3
                    )
                }
                .offset(x: (1 - cardP) * -40)
                .opacity(cardP)

                // Center: Liquid Starter Ring
                RingOverlayView(
                    slices: slices,
                    hoveredIndex: hovered,
                    style: .liquid,
                    material: .frosted,
                    accentColor: RingAccentPreset.ice.color,
                    centerTitle: "Быстрые",
                    centerSubtitle: "⌥ ⌘",
                    isSubring: false,
                    isStarter: true,
                    useOfflineMaterialFallback: true
                )
                .scaleEffect(1.32)

                // Right column: Focus + Music Edge
                VStack(spacing: 24) {
                    utilityCard(
                        icon: "macwindow",
                        tint: Color(hex: "#AF52DE"),
                        title: "Режим фокуса",
                        subtitle: "Размывает фоновые окна, скрывает Dock и следит за активным окном",
                        highlighted: hovered == 2
                    )
                    utilityCard(
                        icon: "music.note",
                        tint: Color(hex: "#FF2D55"),
                        title: "Музыка у края и тексты",
                        subtitle: "Apple Music и Spotify · Шарик у края экрана · Синхронные тексты LRCLIB",
                        highlighted: hovered == 6
                    )
                }
                .offset(x: (1 - cardP) * 40)
                .opacity(cardP)
            }
        }
        .padding(.horizontal, 90)
    }

    private func utilityCard(icon: String, tint: Color, title: String, subtitle: String, highlighted: Bool) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 12) {
                Image(systemName: icon)
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: 42, height: 42)
                    .background(RoundedRectangle(cornerRadius: 12).fill(tint))
                Text(title)
                    .font(.system(size: 22, weight: .bold))
                    .foregroundStyle(Color(hex: "#1D1D1F"))
            }
            Text(subtitle)
                .font(.system(size: 16))
                .foregroundStyle(Color(hex: "#6E6E73"))
                .lineSpacing(3)
        }
        .padding(22)
        .frame(width: 420, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 22)
                .fill(.white)
                .overlay(RoundedRectangle(cornerRadius: 22).stroke(highlighted ? tint : Color.clear, lineWidth: 2.5))
                .shadow(color: highlighted ? tint.opacity(0.22) : .black.opacity(0.06), radius: highlighted ? 22 : 12, y: 6)
        )
        .scaleEffect(highlighted ? 1.04 : 1.0)
    }
}

// MARK: - Scene 6: 5 Styles Showcase

private struct Scene6LooksShowcase: View {
    let t: Double
    let slices: [RingSlice]

    var body: some View {
        let styles: [RingStyle] = [.ring, .solar, .glass, .liquid, .mono]
        let accents: [RingAccentPreset] = [.amber, .ice, .champagne, .white]
        let activeIdx = min(4, max(0, Int(t / 1.05)))
        let activeAccent = accents[min(3, max(0, Int(t / 1.25) % 4))]

        VStack(spacing: 42) {
            VStack(spacing: 10) {
                Text("ОФОРМЛЕНИЕ")
                    .font(.system(size: 16, weight: .bold))
                    .tracking(2.5)
                    .foregroundStyle(Color(hex: "#F58E2B"))
                Text("Пять стилей. Три материала. Любой цвет.")
                    .font(.system(size: 54, weight: .bold))
                    .tracking(-1.4)
                    .foregroundStyle(Color(hex: "#1D1D1F"))
            }

            HStack(spacing: 24) {
                ForEach(Array(styles.enumerated()), id: \.offset) { idx, style in
                    let isFocused = idx == activeIdx
                    VStack(spacing: 16) {
                        RingOverlayView(
                            slices: slices,
                            hoveredIndex: 1,
                            style: style,
                            material: idx == 2 ? .solid : .frosted,
                            accentColor: isFocused ? activeAccent.color : RingAccentPreset.amber.color,
                            centerTitle: "photo.heic",
                            centerSubtitle: "2,4 МБ",
                            isSubring: false,
                            isStarter: false,
                            useOfflineMaterialFallback: true
                        )
                        .scaleEffect(isFocused ? 1.04 : 0.88)

                        Text(style.displayName)
                            .font(.system(size: 22, weight: isFocused ? .bold : .medium))
                            .foregroundStyle(isFocused ? Color(hex: "#1D1D1F") : Color(hex: "#86868B"))
                    }
                    .frame(width: 330)
                }
            }

            // Materials & accents bar
            HStack(spacing: 26) {
                HStack(spacing: 10) {
                    ForEach(RingMaterial.allCases) { m in
                        Text(m.displayName)
                            .font(.system(size: 16, weight: .semibold))
                            .padding(.horizontal, 16).padding(.vertical, 8)
                            .background(Capsule().fill(.white).shadow(color: .black.opacity(0.06), radius: 6, y: 2))
                            .foregroundStyle(Color(hex: "#1D1D1F"))
                    }
                }
                HStack(spacing: 12) {
                    ForEach([RingAccentPreset.white, .champagne, .amber, .ice]) { preset in
                        HStack(spacing: 7) {
                            Circle().fill(preset.color).frame(width: 14, height: 14)
                                .overlay(Circle().stroke(Color.black.opacity(0.18), lineWidth: 0.8))
                            Text(preset.displayName).font(.system(size: 15, weight: .semibold)).foregroundStyle(Color(hex: "#1D1D1F"))
                        }
                        .padding(.horizontal, 14).padding(.vertical, 8)
                        .background(Capsule().fill(activeAccent == preset ? Color.black.opacity(0.08) : .white))
                    }
                }
            }
        }
    }
}

// MARK: - Scene 7: Apple Keynote Closing

private struct Scene7Closing: View {
    let t: Double
    let mascot: NSImage?

    var body: some View {
        let p = springOut((t - 0.1) / 0.9)
        let subP = easeOutCubic((t - 0.65) / 0.7)

        ZStack {
            Circle()
                .fill(Color(hex: "#F58E2B").opacity(0.22))
                .frame(width: 640, height: 640)
                .blur(radius: 150)

            VStack(spacing: 28) {
                if let img = mascot {
                    Image(nsImage: img)
                        .resizable()
                        .frame(width: 210, height: 210)
                        .shadow(color: Color(hex: "#F58E2B").opacity(0.35), radius: 42, y: 12)
                        .scaleEffect(0.75 + 0.25 * p)
                }

                Text("RingoRing")
                    .font(.system(size: 92, weight: .bold))
                    .tracking(-2.5)
                    .foregroundStyle(.white)
                    .opacity(clamp01(p * 1.4))

                Text("6 колец · 65+ инструментов · 100% локально на вашем Mac")
                    .font(.system(size: 30, weight: .medium))
                    .foregroundStyle(.white.opacity(0.76))
                    .opacity(subP)

                Text("Swift · SwiftUI · AppKit · macOS 14+")
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundStyle(Color(hex: "#FFD89B"))
                    .padding(.horizontal, 22)
                    .padding(.vertical, 10)
                    .background(Capsule().fill(Color.white.opacity(0.08)).overlay(Capsule().stroke(Color.white.opacity(0.16), lineWidth: 1)))
                    .opacity(subP)
            }
        }
    }
}

private func blendColor(_ a: Color, _ b: Color, p: Double) -> Color {
    let c = clamp01(p)
    let na = NSColor(a).usingColorSpace(.sRGB) ?? .white
    let nb = NSColor(b).usingColorSpace(.sRGB) ?? .black
    return Color(
        red: na.redComponent + (nb.redComponent - na.redComponent) * c,
        green: na.greenComponent + (nb.greenComponent - na.greenComponent) * c,
        blue: na.blueComponent + (nb.blueComponent - na.blueComponent) * c
    )
}
