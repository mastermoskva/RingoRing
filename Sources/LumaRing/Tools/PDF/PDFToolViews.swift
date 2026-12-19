import AppKit
import PDFKit
import SwiftUI

struct PDFMergeView: View {
    @State var urls: [URL]
    var onClose: () -> Void
    @State private var isWorking = false
    @State private var statusMessage: String? = nil

    var body: some View {
        VStack(spacing: 12) {
            HStack {
                Text("Объединить PDF").font(.system(size: 15, weight: .bold))
                Spacer()
                Button("Добавить PDF...") {
                    let p = NSOpenPanel()
                    p.allowsMultipleSelection = true
                    p.allowedContentTypes = [.pdf]
                    if p.runModal() == .OK { urls.append(contentsOf: p.urls) }
                }
            }

            List {
                ForEach(Array(urls.enumerated()), id: \.offset) { idx, u in
                    HStack {
                        Image(systemName: "doc.richtext").foregroundStyle(.red)
                        Text(u.lastPathComponent)
                        Spacer()
                        Button {
                            if idx > 0 { urls.swapAt(idx, idx - 1) }
                        } label: { Image(systemName: "arrow.up") }.buttonStyle(.borderless).disabled(idx == 0)
                        Button {
                            if idx + 1 < urls.count { urls.swapAt(idx, idx + 1) }
                        } label: { Image(systemName: "arrow.down") }.buttonStyle(.borderless).disabled(idx + 1 >= urls.count)
                        Button {
                            urls.remove(at: idx)
                        } label: { Image(systemName: "xmark") }.buttonStyle(.borderless)
                    }
                }
            }
            .frame(height: 220)

            if let msg = statusMessage { Text(msg).font(.system(size: 12)).foregroundStyle(.green) }

            HStack {
                Button("Закрыть") { onClose() }
                Spacer()
                Button(isWorking ? "Объединение..." : "Объединить и сохранить") {
                    guard let first = urls.first else { return }
                    isWorking = true
                    let list = urls
                    let out = SafeFileOutput.uniqueURL(near: first, suffix: "merged", newExtension: "pdf")
                    Task.detached(priority: .userInitiated) {
                        let msg: String
                        do {
                            try PDFProcessor.merge(urls: list, output: out)
                            msg = "Сохранено: \(out.lastPathComponent)"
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
                .disabled(urls.count < 2 || isWorking)
            }
        }
        .padding(18)
        .frame(width: 440)
    }
}

struct PDFSplitView: View {
    let url: URL
    var onClose: () -> Void

    @State private var rangeText: String = "1"
    @State private var separateFiles: Bool = false
    @State private var pageCount: Int = 1
    @State private var isWorking: Bool = false
    @State private var statusMessage: String? = nil

    var body: some View {
        VStack(spacing: 14) {
            Text("Разделить: \(url.lastPathComponent) (\(pageCount) стр.)").font(.system(size: 14, weight: .semibold))
            TextField("Страницы (напр. 1-3, 5)", text: $rangeText).textFieldStyle(.roundedBorder)
            Toggle("Сохранить каждую страницу отдельным PDF", isOn: $separateFiles)
            if let msg = statusMessage { Text(msg).font(.system(size: 12)).foregroundStyle(.green) }
            HStack {
                Button("Закрыть") { onClose() }
                Spacer()
                Button(isWorking ? "Разделение..." : "Разделить и сохранить") {
                    let indices = parsePageRanges(rangeText, maxPages: pageCount)
                    let sep = separateFiles
                    let src = url
                    isWorking = true
                    Task.detached(priority: .userInitiated) {
                        let msg: String
                        do {
                            let out = try PDFProcessor.split(url: src, pageIndices: indices, separateFiles: sep)
                            msg = "Создано файлов PDF: \(out.count)"
                        } catch { msg = error.localizedDescription }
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
        .frame(width: 410)
        .onAppear {
            pageCount = PDFDocument(url: url)?.pageCount ?? 1
            rangeText = pageCount > 1 ? "1-\(pageCount)" : "1"
        }
    }

    private func parsePageRanges(_ str: String, maxPages: Int) -> [Int] {
        var result: [Int] = []
        for part in str.split(separator: ",") {
            let trimmed = part.trimmingCharacters(in: .whitespaces)
            if trimmed.contains("-") {
                let bounds = trimmed.split(separator: "-").compactMap { Int($0.trimmingCharacters(in: .whitespaces)) }
                if bounds.count == 2, bounds[0] <= bounds[1] {
                    for p in bounds[0]...bounds[1] where p >= 1 && p <= maxPages { result.append(p - 1) }
                }
            } else if let p = Int(trimmed), p >= 1 && p <= maxPages {
                result.append(p - 1)
            }
        }
        return result
    }
}

struct PDFOrganizeView: View {
    let url: URL
    var onClose: () -> Void

    struct PageItem: Identifiable {
        let id = UUID()
        let originalIndex: Int
        var rotation: Int = 0
        var thumbnail: NSImage
    }

    @State private var pages: [PageItem] = []
    @State private var statusMessage: String? = nil

    var body: some View {
        VStack(spacing: 12) {
            Text("Страницы PDF — \(url.lastPathComponent)").font(.system(size: 14, weight: .semibold))
            ScrollView {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 110))], spacing: 14) {
                    ForEach(Array(pages.enumerated()), id: \.element.id) { idx, item in
                        VStack(spacing: 6) {
                            Image(nsImage: item.thumbnail)
                                .resizable()
                                .scaledToFit()
                                .frame(height: 120)
                                .rotationEffect(.degrees(Double(item.rotation)))
                                .background(Color.white)
                                .clipShape(RoundedRectangle(cornerRadius: 6))
                                .shadow(radius: 2)
                            HStack(spacing: 6) {
                                Text("\(idx + 1)").font(.caption).foregroundStyle(.secondary)
                                Button { pages[idx].rotation = (pages[idx].rotation + 90) % 360 } label: { Image(systemName: "rotate.right") }.buttonStyle(.borderless)
                                Button { if idx > 0 { pages.swapAt(idx, idx - 1) } } label: { Image(systemName: "arrow.left") }.buttonStyle(.borderless).disabled(idx == 0)
                                Button { pages.remove(at: idx) } label: { Image(systemName: "trash").foregroundStyle(.red) }.buttonStyle(.borderless)
                            }
                        }
                        .padding(6)
                        .background(RoundedRectangle(cornerRadius: 8).fill(Color.primary.opacity(0.05)))
                    }
                }
                .padding(6)
            }
            .frame(height: 320)

            if let msg = statusMessage { Text(msg).font(.system(size: 12)).foregroundStyle(.green) }
            HStack {
                Button("Закрыть") { onClose() }
                Spacer()
                Button("Сохранить копию") {
                    let out = SafeFileOutput.uniqueURL(near: url, suffix: "organized", newExtension: "pdf")
                    let ops = pages.map { ($0.originalIndex, $0.rotation) }
                    do {
                        try PDFProcessor.organize(url: url, operations: ops, output: out)
                        statusMessage = "Сохранено: \(out.lastPathComponent)"
                    } catch { statusMessage = error.localizedDescription }
                }
                .buttonStyle(.borderedProminent)
                .disabled(pages.isEmpty)
            }
        }
        .padding(18)
        .frame(width: 560)
        .onAppear {
            guard let doc = PDFDocument(url: url) else { return }
            pages = (0..<doc.pageCount).compactMap { i in
                guard let p = doc.page(at: i) else { return nil }
                return PageItem(originalIndex: i, thumbnail: p.thumbnail(of: NSSize(width: 140, height: 180), for: .mediaBox))
            }
        }
    }
}

struct PDFCompressView: View {
    let url: URL
    var onClose: () -> Void

    @State private var preset: PDFCompressionPreset = .medium
    @State private var originalBytes: Int64 = 0
    @State private var estimatedBytes: Int64 = 0
    @State private var isEstimating: Bool = false
    @State private var isWorking: Bool = false
    @State private var statusMessage: String? = nil

    var body: some View {
        VStack(spacing: 14) {
            HStack {
                VStack(alignment: .leading) {
                    Text(url.lastPathComponent).font(.system(size: 14, weight: .semibold))
                    Text("Оригинал: \(SafeFileOutput.formattedByteCount(originalBytes))").font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                if isEstimating {
                    ProgressView().controlSize(.small)
                } else {
                    Text(SafeFileOutput.formattedByteCount(estimatedBytes))
                        .font(.system(size: 16, weight: .bold))
                        .foregroundStyle(.green)
                }
            }
            .padding(12)
            .background(RoundedRectangle(cornerRadius: 10).fill(Color.primary.opacity(0.05)))

            Picker("Сжатие", selection: $preset) {
                ForEach(PDFCompressionPreset.allCases) { p in Text(p.rawValue).tag(p) }
            }
            .pickerStyle(.radioGroup)

            if let msg = statusMessage { Text(msg).font(.system(size: 12)).foregroundStyle(.green) }
            HStack {
                Button("Закрыть") { onClose() }
                Spacer()
                Button(isWorking ? "Сжатие..." : "Сжать и сохранить") {
                    isWorking = true
                    let p = preset
                    let src = url
                    let out = SafeFileOutput.uniqueURL(near: src, suffix: "compressed", newExtension: "pdf")
                    Task.detached(priority: .userInitiated) {
                        let msg: String
                        do {
                            try PDFProcessor.compress(url: src, preset: p, output: out)
                            msg = "Сохранено: \(out.lastPathComponent) (\(SafeFileOutput.formattedByteCount(SafeFileOutput.fileSize(at: out))))"
                        } catch { msg = error.localizedDescription }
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
        .frame(width: 410)
        .onAppear {
            originalBytes = SafeFileOutput.fileSize(at: url)
            estimate()
        }
        .onChange(of: preset) { _, _ in estimate() }
    }

    private func estimate() {
        isEstimating = true
        let p = preset
        DispatchQueue.global(qos: .userInitiated).async {
            let est = PDFProcessor.estimateCompressedSize(url: url, preset: p)
            DispatchQueue.main.async {
                estimatedBytes = est
                isEstimating = false
            }
        }
    }
}

struct PDFPasswordView: View {
    let url: URL
    let isRemoving: Bool
    var onClose: () -> Void

    @State private var password: String = ""
    @State private var statusMessage: String? = nil

    var body: some View {
        VStack(spacing: 14) {
            Text(isRemoving ? "Снять пароль с PDF" : "Защитить PDF паролем")
                .font(.system(size: 15, weight: .bold))
            SecureField(isRemoving ? "Текущий пароль" : "Новый пароль", text: $password)
                .textFieldStyle(.roundedBorder)
            if let msg = statusMessage { Text(msg).font(.system(size: 12)).foregroundStyle(.green) }
            HStack {
                Button("Закрыть") { onClose() }
                Spacer()
                Button(isRemoving ? "Снять пароль" : "Зашифровать") {
                    do {
                        if isRemoving {
                            let out = SafeFileOutput.uniqueURL(near: url, suffix: "unlocked", newExtension: "pdf")
                            try PDFProcessor.removePassword(url: url, password: password, output: out)
                            statusMessage = "Сохранено: \(out.lastPathComponent)"
                        } else {
                            let out = SafeFileOutput.uniqueURL(near: url, suffix: "locked", newExtension: "pdf")
                            try PDFProcessor.addPassword(url: url, password: password, output: out)
                            statusMessage = "Зашифровано: \(out.lastPathComponent)"
                        }
                    } catch { statusMessage = error.localizedDescription }
                }
                .buttonStyle(.borderedProminent)
                .disabled(password.isEmpty)
            }
        }
        .padding(18)
        .frame(width: 360)
    }
}

struct PDFPageNumbersView: View {
    let url: URL
    var onClose: () -> Void

    @State private var position: PageNumberPosition = .bottomCenter
    @State private var format: PageNumberFormat = .ofTotal
    @State private var statusMessage: String? = nil

    var body: some View {
        VStack(spacing: 14) {
            Text("Нумерация страниц").font(.system(size: 15, weight: .bold))
            Picker("Расположение", selection: $position) {
                ForEach(PageNumberPosition.allCases) { p in Text(p.rawValue).tag(p) }
            }
            Picker("Формат", selection: $format) {
                ForEach(PageNumberFormat.allCases) { f in Text(f.rawValue).tag(f) }
            }
            if let msg = statusMessage { Text(msg).font(.system(size: 12)).foregroundStyle(.green) }
            HStack {
                Button("Закрыть") { onClose() }
                Spacer()
                Button("Сохранить копию") {
                    let out = SafeFileOutput.uniqueURL(near: url, suffix: "numbered", newExtension: "pdf")
                    do {
                        try PDFProcessor.addPageNumbers(url: url, position: position, format: format, output: out)
                        statusMessage = "Сохранено: \(out.lastPathComponent)"
                    } catch { statusMessage = error.localizedDescription }
                }
                .buttonStyle(.borderedProminent)
            }
        }
        .padding(18)
        .frame(width: 390)
    }
}

struct PDFOCRProgressView: View {
    let url: URL
    var onClose: () -> Void

    @State private var progress: Double = 0
    @State private var statusMessage: String = "Распознавание текста (OCR) на устройстве..."
    @State private var isDone = false

    var body: some View {
        VStack(spacing: 14) {
            Label("Распознавание текста (OCR)", systemImage: "doc.text.viewfinder")
                .font(.system(size: 15, weight: .bold))
            ProgressView(value: progress)
            Text(statusMessage).font(.system(size: 12)).foregroundStyle(isDone ? .green : .secondary)
            HStack {
                Spacer()
                Button("Готово") { onClose() }
            }
        }
        .padding(18)
        .frame(width: 390)
        .task {
            let out = SafeFileOutput.uniqueURL(near: url, suffix: "searchable", newExtension: "pdf")
            do {
                try await PDFProcessor.makeSearchableOCR(url: url, output: out) { p in
                    Task { @MainActor in progress = p }
                }
                statusMessage = "Сохранено с текстовым слоем: \(out.lastPathComponent)"
                isDone = true
            } catch {
                statusMessage = error.localizedDescription
            }
        }
    }
}

struct PDFConvertView: View {
    let url: URL
    var onClose: () -> Void

    @State private var isWorking = false
    @State private var statusMessage: String? = nil

    var body: some View {
        VStack(spacing: 12) {
            Text("Конвертировать: \(url.lastPathComponent)").font(.system(size: 14, weight: .semibold))
            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
                convertButton("Страницы в PNG") {
                    let out = try PDFProcessor.pagesToImages(url: url, format: .png)
                    return "Экспортировано PNG: \(out.count)"
                }
                convertButton("Страницы в JPG") {
                    let out = try PDFProcessor.pagesToImages(url: url, format: .jpg)
                    return "Экспортировано JPG: \(out.count)"
                }
                convertButton("Экспорт в DOCX") {
                    let out = try PDFProcessor.exportText(from: url, format: "docx")
                    return "Сохранено: \(out.lastPathComponent)"
                }
                convertButton("Экспорт в TXT") {
                    let out = try PDFProcessor.exportText(from: url, format: "txt")
                    return "Сохранено: \(out.lastPathComponent)"
                }
            }
            if let msg = statusMessage { Text(msg).font(.system(size: 12)).foregroundStyle(.green) }
            HStack {
                Spacer()
                Button("Закрыть") { onClose() }
            }
        }
        .padding(18)
        .frame(width: 380)
    }

    private func convertButton(_ title: String, action: @escaping () throws -> String) -> some View {
        Button {
            isWorking = true
            Task.detached(priority: .userInitiated) {
                let msg: String
                do { msg = try action() } catch { msg = error.localizedDescription }
                await MainActor.run {
                    statusMessage = msg
                    isWorking = false
                }
            }
        } label: {
            Text(title).frame(maxWidth: .infinity).padding(.vertical, 8)
        }
        .buttonStyle(.bordered)
        .disabled(isWorking)
    }
}
