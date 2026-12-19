import AppKit
import SwiftUI

struct ImageCompressView: View {
    let urls: [URL]
    var onClose: () -> Void

    @State private var quality: Double = 0.78
    @State private var format: ImageFormat = .jpg
    @State private var shrinkMode: Bool = false
    @State private var targetKB: Double = 500
    @State private var estimatedBytes: Int64 = 0
    @State private var originalBytes: Int64 = 0
    @State private var statusMessage: String? = nil
    @State private var isProcessing: Bool = false
    @State private var previewImage: NSImage? = nil

    private var firstURL: URL? { urls.first }

    var body: some View {
        VStack(spacing: 16) {
            HStack(spacing: 12) {
                if let img = previewImage {
                    Image(nsImage: img)
                        .resizable()
                        .scaledToFill()
                        .frame(width: 68, height: 52)
                        .clipShape(RoundedRectangle(cornerRadius: 8))
                }
                VStack(alignment: .leading, spacing: 3) {
                    Text(urls.count == 1 ? (firstURL?.lastPathComponent ?? "Image") : "\(urls.count) images")
                        .font(.system(size: 14, weight: .semibold))
                        .lineLimit(1)
                    Text("Оригинал: \(SafeFileOutput.formattedByteCount(originalBytes))")
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 2) {
                    Text(SafeFileOutput.formattedByteCount(estimatedBytes))
                        .font(.system(size: 16, weight: .bold))
                        .foregroundStyle(.green)
                    if originalBytes > 0 && estimatedBytes > 0 {
                        let pct = Int(round((1.0 - Double(estimatedBytes) / Double(originalBytes)) * 100))
                        Text(pct >= 0 ? "-\(pct)%" : "+\(-pct)%")
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .padding(12)
            .background(RoundedRectangle(cornerRadius: 12).fill(Color.primary.opacity(0.05)))

            Picker("Режим", selection: $shrinkMode) {
                Text("Качество").tag(false)
                Text("Под целевой размер").tag(true)
            }
            .pickerStyle(.segmented)

            if !shrinkMode {
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text("Качество")
                        Spacer()
                        Text("\(Int(quality * 100))%").monospacedDigit().foregroundStyle(.secondary)
                    }
                    Slider(value: $quality, in: 0.1...1.0)
                }
            } else {
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text("Целевой лимит")
                        Spacer()
                        Text(targetKB >= 1024 ? String(format: "%.1f MB", targetKB / 1024) : "\(Int(targetKB)) KB")
                            .monospacedDigit()
                            .fontWeight(.semibold)
                    }
                    Slider(value: $targetKB, in: 50...4096, step: 50)
                    HStack(spacing: 8) {
                        ForEach([200.0, 500.0, 1024.0, 2048.0], id: \.self) { kb in
                            Button(kb >= 1024 ? "\(Int(kb / 1024)) MB" : "\(Int(kb)) KB") {
                                targetKB = kb
                            }
                            .buttonStyle(.bordered)
                            .controlSize(.small)
                        }
                    }
                }
            }

            HStack {
                Text("Формат")
                Spacer()
                Picker("", selection: $format) {
                    ForEach([ImageFormat.jpg, .heic, .webp, .png]) { f in
                        Text(f.displayName).tag(f)
                    }
                }
                .labelsHidden()
                .frame(width: 120)
            }

            if let msg = statusMessage {
                Text(msg)
                    .font(.system(size: 12))
                    .foregroundStyle(.green)
            }

            HStack {
                Button("Отмена") { onClose() }
                    .keyboardShortcut(.cancelAction)
                Spacer()
                Button(isProcessing ? "Сохранение..." : "Сохранить копию") {
                    saveCompressed()
                }
                .buttonStyle(.borderedProminent)
                .disabled(isProcessing)
            }
        }
        .padding(20)
        .frame(width: 420)
        .onAppear {
            originalBytes = urls.reduce(0) { $0 + SafeFileOutput.fileSize(at: $1) }
            if let u = firstURL { previewImage = NSImage(contentsOf: u) }
            recalculateEstimate()
        }
        .onChange(of: quality) { _, _ in recalculateEstimate() }
        .onChange(of: format) { _, _ in recalculateEstimate() }
        .onChange(of: shrinkMode) { _, _ in recalculateEstimate() }
        .onChange(of: targetKB) { _, _ in recalculateEstimate() }
    }

    private func recalculateEstimate() {
        guard let u = firstURL else { return }
        let q = quality
        let f = format
        let shrink = shrinkMode
        let target = Int(targetKB * 1024)
        let count = urls.count
        DispatchQueue.global(qos: .userInitiated).async {
            let singleBytes: Int64
            if shrink {
                singleBytes = Int64(ImageProcessor.shrinkToTargetSize(url: u, targetBytes: target, format: f)?.data.count ?? 0)
            } else {
                singleBytes = Int64(ImageProcessor.compress(url: u, quality: q, format: f)?.count ?? 0)
            }
            DispatchQueue.main.async {
                estimatedBytes = singleBytes * Int64(max(1, count))
            }
        }
    }

    private func saveCompressed() {
        isProcessing = true
        let target = Int(targetKB * 1024)
        let q = quality
        let f = format
        let shrink = shrinkMode
        let list = urls
        DispatchQueue.global(qos: .userInitiated).async {
            var savedCount = 0
            for u in list {
                let data: Data?
                if shrink {
                    data = ImageProcessor.shrinkToTargetSize(url: u, targetBytes: target, format: f)?.data
                } else {
                    data = ImageProcessor.compress(url: u, quality: q, format: f)
                }
                if let data {
                    let ext = (shrink && f == .png) ? "jpg" : f.fileExtension
                    let out = SafeFileOutput.uniqueURL(near: u, suffix: "compressed", newExtension: ext)
                    try? data.write(to: out)
                    savedCount += 1
                }
            }
            DispatchQueue.main.async {
                isProcessing = false
                statusMessage = "Сохранено сжатых копий: \(savedCount)"
            }
        }
    }
}
