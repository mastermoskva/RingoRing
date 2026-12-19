import AppKit
import SwiftUI

struct ShareSafelyView: View {
    let url: URL
    var onClose: () -> Void

    @State private var sourceCG: CGImage? = nil
    @State private var renderedCG: CGImage? = nil
    @State private var detections: [SensitiveDetection] = []
    @State private var style: RedactionStyle = .blur
    @State private var isScanning: Bool = true
    @State private var statusMessage: String? = nil

    var body: some View {
        VStack(spacing: 14) {
            HStack {
                Label("Поделиться безопасно", systemImage: "hand.raised.fill")
                    .font(.system(size: 15, weight: .bold))
                Spacer()
                Picker("", selection: $style) {
                    ForEach(RedactionStyle.allCases) { s in
                        Text(s.rawValue).tag(s)
                    }
                }
                .pickerStyle(.segmented)
                .frame(width: 220)
            }

            // Category filter chips
            HStack(spacing: 8) {
                ForEach(SensitiveKind.allCases) { kind in
                    let count = detections.filter { $0.kind == kind }.count
                    let enabledCount = detections.filter { $0.kind == kind && $0.isEnabled }.count
                    Button {
                        toggleCategory(kind)
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: kind.sfSymbol)
                            Text("\(kind.rawValue) (\(count))")
                        }
                        .font(.system(size: 11.5, weight: .medium))
                        .padding(.horizontal, 9)
                        .padding(.vertical, 4)
                        .background(Capsule().fill(enabledCount > 0 ? Color.accentColor.opacity(0.2) : Color.primary.opacity(0.06)))
                    }
                    .buttonStyle(.plain)
                    .disabled(count == 0)
                }
            }

            ZStack {
                RoundedRectangle(cornerRadius: 12).fill(Color.black.opacity(0.88))
                if isScanning {
                    VStack(spacing: 8) {
                        ProgressView()
                        Text("Локальный поиск лиц, имён, телефонов, адресов и карт...")
                            .font(.system(size: 12))
                            .foregroundStyle(.white.opacity(0.75))
                    }
                } else if let cg = renderedCG ?? sourceCG {
                    Image(nsImage: NSImage(cgImage: cg, size: NSSize(width: cg.width, height: cg.height)))
                        .resizable()
                        .scaledToFit()
                        .padding(10)
                }
            }
            .frame(height: 330)

            HStack {
                if let msg = statusMessage {
                    Text(msg).font(.system(size: 12)).foregroundStyle(.green)
                } else {
                    Text("Скрыто \(detections.filter(\.isEnabled).count) из \(detections.count) приватных зон · 100% на вашем Mac")
                        .font(.system(size: 11.5))
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Button("Закрыть") { onClose() }
                Button("Скопировать") { copySafe() }
                    .disabled(isScanning)
                Button("Сохранить копию") { saveSafe() }
                    .buttonStyle(.borderedProminent)
                    .disabled(isScanning)
            }
        }
        .padding(18)
        .frame(width: 600)
        .task {
            guard let cg = ImageProcessor.loadCGImage(from: url) else {
                isScanning = false
                return
            }
            sourceCG = cg
            let found = (try? await ShareSafelyEngine.scan(cgImage: cg)) ?? []
            detections = found
            renderedCG = ShareSafelyEngine.renderSafeImage(source: cg, detections: found, style: style)
            isScanning = false
        }
        .onChange(of: style) { _, _ in rerender() }
    }

    private func toggleCategory(_ kind: SensitiveKind) {
        let anyEnabled = detections.contains { $0.kind == kind && $0.isEnabled }
        for i in detections.indices where detections[i].kind == kind {
            detections[i].isEnabled = !anyEnabled
        }
        rerender()
    }

    private func rerender() {
        guard let cg = sourceCG else { return }
        renderedCG = ShareSafelyEngine.renderSafeImage(source: cg, detections: detections, style: style)
    }

    private func copySafe() {
        guard let cg = renderedCG ?? sourceCG else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.writeObjects([NSImage(cgImage: cg, size: NSSize(width: cg.width, height: cg.height))])
        statusMessage = "Safe image copied to clipboard"
    }

    private func saveSafe() {
        guard let cg = renderedCG ?? sourceCG,
              let data = ImageProcessor.encode(cg, format: .png) else { return }
        let out = SafeFileOutput.uniqueURL(near: url, suffix: "safe", newExtension: "png")
        try? data.write(to: out)
        statusMessage = "Saved \(out.lastPathComponent)"
    }
}
