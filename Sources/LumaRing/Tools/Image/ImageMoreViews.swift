import AppKit
import SwiftUI

struct ImageConvertView: View {
    let urls: [URL]
    var onClose: () -> Void

    @State private var format: ImageFormat = .jpg
    @State private var isWorking: Bool = false
    @State private var statusMessage: String? = nil

    var body: some View {
        VStack(spacing: 14) {
            Text("Конвертировать: \(urls.count == 1 ? urls[0].lastPathComponent : "\(urls.count) фото")")
                .font(.system(size: 14, weight: .semibold))
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 84))], spacing: 10) {
                ForEach(ImageFormat.allCases) { f in
                    Button {
                        format = f
                    } label: {
                        Text(f.displayName)
                            .font(.system(size: 13, weight: .semibold))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 10)
                            .background(RoundedRectangle(cornerRadius: 10).fill(format == f ? Color.accentColor : Color.primary.opacity(0.08)))
                            .foregroundStyle(format == f ? .white : .primary)
                    }
                    .buttonStyle(.plain)
                }
            }
            if let msg = statusMessage {
                Text(msg).font(.system(size: 12)).foregroundStyle(.green)
            }
            HStack {
                Button("Закрыть") { onClose() }
                Spacer()
                Button(isWorking ? "Конвертация..." : "Конвертировать") {
                    isWorking = true
                    let list = urls
                    let fmt = format
                    Task.detached(priority: .userInitiated) {
                        let msg: String
                        do {
                            let out = try ImageProcessor.convert(urls: list, to: fmt)
                            msg = "Готово: \(out.count) ф. в \(fmt.displayName)"
                        } catch {
                            msg = error.localizedDescription
                        }
                        await MainActor.run {
                            statusMessage = msg
                            isWorking = false
                        }
                    }
                }
                .buttonStyle(.borderedProminent)
                .disabled(isWorking)
            }
        }
        .padding(18)
        .frame(width: 360)
    }
}

struct ImageResizeView: View {
    let urls: [URL]
    var onClose: () -> Void

    @State private var widthText: String = "1920"
    @State private var heightText: String = "1080"
    @State private var lockAspect: Bool = true
    @State private var aspectRatio: Double = 16.0 / 9.0
    @State private var estimatedBytes: Int64 = 0
    @State private var isWorking: Bool = false
    @State private var statusMessage: String? = nil

    var body: some View {
        VStack(spacing: 14) {
            Text("Размер: \(urls.count == 1 ? urls[0].lastPathComponent : "\(urls.count) фото")")
                .font(.system(size: 14, weight: .semibold))

            HStack(spacing: 10) {
                VStack(alignment: .leading) {
                    Text("Ширина (px)").font(.caption).foregroundStyle(.secondary)
                    TextField("Ширина", text: $widthText)
                        .textFieldStyle(.roundedBorder)
                        .onChange(of: widthText) { _, val in
                            if lockAspect, let w = Double(val), w > 0 {
                                heightText = "\(max(1, Int(round(w / aspectRatio))))"
                            }
                            estimate()
                        }
                }
                VStack(alignment: .leading) {
                    Text("Высота (px)").font(.caption).foregroundStyle(.secondary)
                    TextField("Высота", text: $heightText)
                        .textFieldStyle(.roundedBorder)
                }
            }

            Toggle("Сохранять пропорции", isOn: $lockAspect)

            HStack {
                Text("Примерный размер:")
                    .foregroundStyle(.secondary)
                Spacer()
                Text(SafeFileOutput.formattedByteCount(estimatedBytes))
                    .fontWeight(.semibold)
            }
            .font(.system(size: 12.5))

            if let msg = statusMessage {
                Text(msg).font(.system(size: 12)).foregroundStyle(.green)
            }

            HStack {
                Button("Закрыть") { onClose() }
                Spacer()
                Button(isWorking ? "Сохранение..." : "Сохранить копию") {
                    guard let w = Int(widthText), let h = Int(heightText), w > 0, h > 0 else { return }
                    isWorking = true
                    let list = urls
                    Task.detached(priority: .userInitiated) {
                        var count = 0
                        for u in list {
                            if let cg = ImageProcessor.loadCGImage(from: u),
                               let resized = ImageProcessor.resizeCGImage(cg, width: w, height: h),
                               let data = ImageProcessor.encode(resized, format: .jpg, quality: 0.9) {
                                let out = SafeFileOutput.uniqueURL(near: u, suffix: "\(w)x\(h)", newExtension: "jpg")
                                try? data.write(to: out)
                                count += 1
                            }
                        }
                        await MainActor.run {
                            statusMessage = "Сохранено копий: \(count)"
                            isWorking = false
                        }
                    }
                }
                .buttonStyle(.borderedProminent)
                .disabled(isWorking)
            }
        }
        .padding(18)
        .frame(width: 360)
        .task {
            if let first = urls.first {
                let dims = await Task.detached(priority: .userInitiated) { () -> (Int, Int)? in
                    guard let cg = ImageProcessor.loadCGImage(from: first) else { return nil }
                    return (cg.width, cg.height)
                }.value
                if let (w, h) = dims {
                    widthText = "\(w)"
                    heightText = "\(h)"
                    aspectRatio = Double(w) / Double(max(1, h))
                    estimate()
                }
            }
        }
    }

    private func estimate() {
        guard let first = urls.first, let w = Int(widthText), let h = Int(heightText), w > 0, h > 0 else { return }
        let count = urls.count
        DispatchQueue.global(qos: .userInitiated).async {
            if let cg = ImageProcessor.loadCGImage(from: first),
               let res = ImageProcessor.resizeCGImage(cg, width: w, height: h),
               let data = ImageProcessor.encode(res, format: .jpg, quality: 0.9) {
                DispatchQueue.main.async {
                    estimatedBytes = Int64(data.count) * Int64(max(1, count))
                }
            }
        }
    }
}

struct ImageCollageView: View {
    @State var urls: [URL]
    var onClose: () -> Void

    @State private var layout: CollageLayout = .grid2x2
    @State private var spacing: CGFloat = 16
    @State private var previewCG: CGImage? = nil
    @State private var isSaving: Bool = false
    @State private var statusMessage: String? = nil

    var body: some View {
        VStack(spacing: 14) {
            HStack {
                Picker("Сетка", selection: $layout) {
                    ForEach(CollageLayout.allCases) { l in
                        Text(l.rawValue).tag(l)
                    }
                }
                .pickerStyle(.segmented)

                Button("Добавить фото...") {
                    let panel = NSOpenPanel()
                    panel.allowsMultipleSelection = true
                    panel.allowedContentTypes = [.image]
                    if panel.runModal() == .OK {
                        urls.append(contentsOf: panel.urls)
                        rebuild()
                    }
                }
            }

            if let cg = previewCG {
                Image(nsImage: NSImage(cgImage: cg, size: NSSize(width: cg.width, height: cg.height)))
                    .resizable()
                    .scaledToFit()
                    .frame(height: 280)
                    .clipShape(RoundedRectangle(cornerRadius: 10))
            } else {
                ProgressView("Создание превью...")
                    .frame(height: 280)
            }

            HStack {
                Text("Отступ")
                Slider(value: $spacing, in: 0...48)
            }

            if let msg = statusMessage {
                Text(msg).font(.system(size: 12)).foregroundStyle(.green)
            }

            HStack {
                Button("Закрыть") { onClose() }
                Spacer()
                Button(isSaving ? "Сохранение..." : "Сохранить коллаж") {
                    guard let cg = previewCG, let first = urls.first else { return }
                    isSaving = true
                    Task.detached(priority: .userInitiated) {
                        let name: String?
                        if let data = ImageProcessor.encode(cg, format: .jpg, quality: 0.92) {
                            let out = SafeFileOutput.uniqueURL(near: first, suffix: "collage", newExtension: "jpg")
                            try? data.write(to: out)
                            name = out.lastPathComponent
                        } else {
                            name = nil
                        }
                        await MainActor.run {
                            isSaving = false
                            if let name { statusMessage = "Сохранено: \(name)" }
                        }
                    }
                }
                .buttonStyle(.borderedProminent)
                .disabled(previewCG == nil || isSaving)
            }
        }
        .padding(18)
        .frame(width: 520)
        .onAppear { rebuild() }
        .onChange(of: layout) { _, _ in rebuild() }
        .onChange(of: spacing) { _, _ in rebuild() }
    }

    private func rebuild() {
        let list = urls
        let lay = layout
        let sp = spacing
        Task.detached(priority: .userInitiated) {
            let cg = ImageProcessor.createCollage(urls: list, layout: lay, spacing: sp)
            await MainActor.run {
                previewCG = cg
            }
        }
    }
}

struct QRCodeResultView: View {
    let url: URL
    var onClose: () -> Void

    @State private var payloads: [String] = []
    @State private var isScanning = true

    var body: some View {
        VStack(spacing: 14) {
            Label("Сканер QR-кодов", systemImage: "qrcode.viewfinder")
                .font(.system(size: 15, weight: .bold))
            if isScanning {
                ProgressView("Сканирование...")
            } else if payloads.isEmpty {
                Text("QR-коды на «\(url.lastPathComponent)» не найдены.")
                    .foregroundStyle(.secondary)
            } else {
                ForEach(payloads, id: \.self) { code in
                    HStack {
                        Text(code)
                            .font(.system(size: 12.5, design: .monospaced))
                            .textSelection(.enabled)
                        Spacer()
                        Button("Копировать") {
                            NSPasteboard.general.clearContents()
                            NSPasteboard.general.setString(code, forType: .string)
                        }
                        if let u = URL(string: code), u.scheme?.hasPrefix("http") == true {
                            Button("Открыть") { NSWorkspace.shared.open(u) }
                                .buttonStyle(.borderedProminent)
                        }
                    }
                    .padding(10)
                    .background(RoundedRectangle(cornerRadius: 8).fill(Color.primary.opacity(0.06)))
                }
            }
            HStack {
                Spacer()
                Button("Готово") { onClose() }
            }
        }
        .padding(18)
        .frame(width: 420)
        .task {
            payloads = (try? await ImageProcessor.readQRCodes(url: url)) ?? []
            isScanning = false
        }
    }
}
