import AppKit
import SwiftUI

struct VideoCompressView: View {
    let url: URL
    var previewMetadata: VideoMetadata? = nil
    var onClose: () -> Void

    @State private var meta: VideoMetadata? = nil
    @State private var resolution: VideoResolution = .p1080
    @State private var quality: VideoQualityPreset = .standard
    @State private var useHEVC: Bool = true
    @State private var useTargetSize: Bool = false
    @State private var targetMB: Double = 25
    @State private var isExporting: Bool = false
    @State private var statusMessage: String? = nil
    @State private var isError: Bool = false

    private var activeMeta: VideoMetadata? { meta ?? previewMetadata }

    private var estimatedBytes: Int64 {
        guard let m = activeMeta else { return 0 }
        return VideoProcessor.estimateCompressedSize(
            meta: m,
            resolution: resolution,
            quality: quality,
            useHEVC: useHEVC,
            targetMB: useTargetSize ? targetMB : nil
        )
    }

    var body: some View {
        VStack(spacing: 16) {
            // 1-to-1 Luma Ring Video Compress preview card
            VStack(spacing: 12) {
                HStack(spacing: 12) {
                    ZStack(alignment: .bottomTrailing) {
                        if let thumb = activeMeta?.thumbnail {
                            Image(nsImage: thumb)
                                .resizable()
                                .scaledToFill()
                                .frame(width: 94, height: 60)
                                .clipShape(RoundedRectangle(cornerRadius: 10))
                        } else {
                            RoundedRectangle(cornerRadius: 10)
                                .fill(
                                    LinearGradient(
                                        colors: [Color(red: 0.22, green: 0.29, blue: 0.20), Color(red: 0.12, green: 0.15, blue: 0.13)],
                                        startPoint: .topLeading,
                                        endPoint: .bottomTrailing
                                    )
                                )
                                .frame(width: 94, height: 60)
                                .overlay(Image(systemName: "film").foregroundStyle(.white.opacity(0.6)))
                        }
                        Text(activeMeta?.formattedDuration ?? "0:48")
                            .font(.system(size: 10, weight: .semibold, design: .monospaced))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 2)
                            .background(Capsule().fill(Color.black.opacity(0.72)))
                            .padding(5)
                    }

                    VStack(alignment: .leading, spacing: 3) {
                        Text(activeMeta?.url.lastPathComponent ?? url.lastPathComponent)
                            .font(.system(size: 14.5, weight: .semibold))
                            .lineLimit(1)
                        Text(activeMeta?.resolutionLabel ?? "3840 × 2160 · 0:48")
                            .font(.system(size: 12))
                            .foregroundStyle(.secondary)
                    }

                    Spacer()

                    VStack(alignment: .trailing, spacing: 2) {
                        Text(SafeFileOutput.formattedByteCount(estimatedBytes))
                            .font(.system(size: 15, weight: .bold))
                            .foregroundStyle(.primary)
                        if let orig = activeMeta?.fileSize, orig > 0 {
                            Text("было \(SafeFileOutput.formattedByteCount(orig))")
                                .font(.system(size: 11))
                                .foregroundStyle(.secondary)
                        }
                    }
                }

                // Thin progress / compression bar
                GeometryReader { geo in
                    let orig = Double(max(1, activeMeta?.fileSize ?? 1))
                    let ratio = min(1.0, max(0.06, Double(estimatedBytes) / orig))
                    ZStack(alignment: .leading) {
                        Capsule().fill(Color.primary.opacity(0.09))
                        Capsule().fill(Color.accentColor)
                            .frame(width: geo.size.width * ratio)
                    }
                }
                .frame(height: 6)

                HStack {
                    Text("Разрешение")
                        .font(.system(size: 12.5))
                        .foregroundStyle(.secondary)
                    Spacer()
                    Text(resolution.rawValue)
                        .font(.system(size: 12.5, weight: .semibold))
                }
            }
            .padding(14)
            .background(
                RoundedRectangle(cornerRadius: 16)
                    .fill(Color(NSColor.controlBackgroundColor))
                    .shadow(color: Color.black.opacity(0.08), radius: 10, y: 4)
            )

            // Controls
            VStack(spacing: 10) {
                HStack {
                    Text("Разрешение")
                    Spacer()
                    Picker("", selection: $resolution) {
                        ForEach(VideoResolution.allCases) { r in Text(r.rawValue).tag(r) }
                    }
                    .pickerStyle(.segmented)
                    .frame(width: 260)
                }

                HStack {
                    Text("Пресет")
                    Spacer()
                    Picker("", selection: $quality) {
                        ForEach(VideoQualityPreset.allCases) { q in Text(q.rawValue).tag(q) }
                    }
                    .pickerStyle(.segmented)
                    .frame(width: 240)
                }

                Toggle("Использовать HEVC (H.265) для меньшего веса", isOn: $useHEVC)
                    .toggleStyle(.switch)

                Toggle("Сжать до целевого размера", isOn: $useTargetSize)
                    .toggleStyle(.switch)

                if useTargetSize {
                    HStack {
                        Text("Цель:")
                        Slider(value: $targetMB, in: 2...500, step: 1)
                        Text("\(Int(targetMB)) МБ").monospacedDigit().frame(width: 60, alignment: .trailing)
                    }
                }
            }

            if let msg = statusMessage {
                Text(msg).font(.system(size: 12)).foregroundStyle(isError ? .red : .green)
            }

            HStack {
                Button("Закрыть") { onClose() }
                Spacer()
                Button(isExporting ? "Сжатие..." : "Сжать и сохранить") {
                    isExporting = true
                    isError = false
                    statusMessage = nil
                    Task {
                        do {
                            let out = try await VideoProcessor.compress(
                                url: url,
                                resolution: resolution,
                                quality: quality,
                                useHEVC: useHEVC,
                                targetMB: useTargetSize ? targetMB : nil
                            )
                            let finalSize = SafeFileOutput.formattedByteCount(SafeFileOutput.fileSize(at: out))
                            statusMessage = "Сохранено: \(out.lastPathComponent) (\(finalSize))"
                        } catch {
                            isError = true
                            statusMessage = error.localizedDescription
                        }
                        isExporting = false
                    }
                }
                .buttonStyle(.borderedProminent)
                .disabled(isExporting)
            }
        }
        .padding(20)
        .frame(width: 450)
        .task {
            if previewMetadata == nil {
                meta = await VideoProcessor.loadMetadata(url: url)
            }
        }
    }
}
