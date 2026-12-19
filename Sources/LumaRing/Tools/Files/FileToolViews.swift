import AppKit
import SwiftUI

struct MoveCopyPickerView: View {
    let urls: [URL]
    let isCopy: Bool
    var onClose: () -> Void

    private var quickFolders: [(String, String, URL)] {
        let fm = FileManager.default
        let home = fm.homeDirectoryForCurrentUser
        return [
            ("Рабочий стол", "menubar.dock.rectangle", home.appendingPathComponent("Desktop")),
            ("Документы", "doc.text", home.appendingPathComponent("Documents")),
            ("Загрузки", "arrow.down.circle", home.appendingPathComponent("Downloads")),
            ("Изображения", "photo", home.appendingPathComponent("Pictures")),
            ("Фильмы", "film", home.appendingPathComponent("Movies"))
        ]
    }

    var body: some View {
        VStack(spacing: 12) {
            Text("\(isCopy ? "Копировать" : "Переместить") \(urls.count == 1 ? urls[0].lastPathComponent : "\(urls.count) эл.") в...")
                .font(.system(size: 14, weight: .semibold))

            ForEach(quickFolders, id: \.0) { name, icon, folder in
                Button {
                    perform(to: folder)
                } label: {
                    HStack {
                        Image(systemName: icon).frame(width: 20)
                        Text(name)
                        Spacer()
                        Image(systemName: "chevron.right").font(.caption).foregroundStyle(.secondary)
                    }
                    .padding(.vertical, 6)
                    .padding(.horizontal, 10)
                    .background(RoundedRectangle(cornerRadius: 8).fill(Color.primary.opacity(0.05)))
                }
                .buttonStyle(.plain)
            }

            HStack {
                Button("Отмена") { onClose() }
                Spacer()
                Button("Выбрать папку...") {
                    let p = NSOpenPanel()
                    p.canChooseDirectories = true
                    p.canChooseFiles = false
                    if p.runModal() == .OK, let dest = p.url {
                        perform(to: dest)
                    }
                }
                .buttonStyle(.borderedProminent)
            }
        }
        .padding(18)
        .frame(width: 350)
    }

    private func perform(to folder: URL) {
        let list = urls
        let copy = isCopy
        Task.detached(priority: .userInitiated) {
            do {
                let undo = copy ? try FileOperations.copyFiles(list, to: folder) : try FileOperations.moveFiles(list, to: folder)
                await MainActor.run {
                    UndoToastController.shared.showUndo(undo)
                    onClose()
                }
            } catch {
                await MainActor.run {
                    UndoToastController.shared.showMessage(title: "Ошибка операции", detail: error.localizedDescription)
                }
            }
        }
    }
}

struct InlineRenameView: View {
    let url: URL
    var onClose: () -> Void
    @State private var newName: String = ""

    var body: some View {
        VStack(spacing: 12) {
            Text("Переименовать файл").font(.system(size: 14, weight: .semibold))
            TextField("Новое имя файла", text: $newName)
                .textFieldStyle(.roundedBorder)
                .onSubmit { applyRename() }
            HStack {
                Button("Отмена") { onClose() }
                Spacer()
                Button("Переименовать") { applyRename() }
                    .buttonStyle(.borderedProminent)
                    .disabled(newName.trimmingCharacters(in: .whitespaces).isEmpty)
            }
        }
        .padding(18)
        .frame(width: 340)
        .onAppear { newName = url.lastPathComponent }
    }

    private func applyRename() {
        do {
            let undo = try FileOperations.renameFile(url, newName: newName)
            UndoToastController.shared.showUndo(undo)
            onClose()
        } catch {
            UndoToastController.shared.showMessage(title: "Не удалось переименовать", detail: error.localizedDescription)
        }
    }
}

struct FileInfoView: View {
    let url: URL
    var onClose: () -> Void
    @State private var info: FileInfoDetails? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let info {
                HStack(spacing: 12) {
                    Image(nsImage: NSWorkspace.shared.icon(forFile: url.path))
                        .resizable().frame(width: 44, height: 44)
                    VStack(alignment: .leading) {
                        Text(info.name).font(.system(size: 15, weight: .bold))
                        Text("\(info.kindDescription) · \(SafeFileOutput.formattedByteCount(info.sizeBytes))")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                }
                Divider()
                infoRow("Путь", info.url.path)
                infoRow("Создан", info.createdAt?.formatted(date: .abbreviated, time: .shortened) ?? "—")
                infoRow("Изменён", info.modifiedAt?.formatted(date: .abbreviated, time: .shortened) ?? "—")
                infoRow("Права доступа", info.permissionsOctal)
                infoRow("SHA-256", info.sha256)
            } else {
                HStack(spacing: 8) {
                    ProgressView().controlSize(.small)
                    Text("Анализ файла...").font(.system(size: 13)).foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, alignment: .center)
                .padding(.vertical, 30)
            }
            HStack {
                Button("Копировать путь") { FileOperations.copyPath([url], nameOnly: false) }
                Spacer()
                Button("Закрыть") { onClose() }.buttonStyle(.borderedProminent)
            }
        }
        .padding(18)
        .frame(width: 440)
        .task {
            let target = url
            let loaded = await Task.detached(priority: .userInitiated) {
                FileOperations.fileInfo(target)
            }.value
            info = loaded
        }
    }

    private func infoRow(_ label: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label).font(.caption).foregroundStyle(.secondary)
            Text(value).font(.system(size: 11.5, design: .monospaced)).textSelection(.enabled).lineLimit(2)
        }
    }
}

struct DocConvertView: View {
    let urls: [URL]
    var onClose: () -> Void
    @State private var isWorking = false
    @State private var statusMessage: String? = nil

    var body: some View {
        VStack(spacing: 12) {
            Text("Конвертировать документ").font(.system(size: 15, weight: .bold))
            HStack(spacing: 10) {
                Button("В PDF") {
                    isWorking = true
                    let list = urls
                    Task.detached(priority: .userInitiated) {
                        var count = 0
                        for u in list {
                            if (try? PDFProcessor.convertDocumentToPDF(url: u)) != nil { count += 1 }
                        }
                        await MainActor.run {
                            statusMessage = "Конвертировано в PDF: \(count)"
                            isWorking = false
                        }
                    }
                }
                .buttonStyle(.borderedProminent)
                .disabled(isWorking)

                Button("В TXT") {
                    isWorking = true
                    let list = urls
                    Task {
                        var count = 0
                        for u in list {
                            let out = SafeFileOutput.uniqueURL(near: u, suffix: "", newExtension: "txt")
                            let res = await SafeFileOutput.runProcessAsync(executable: "/usr/bin/textutil", arguments: ["-convert", "txt", u.path, "-output", out.path])
                            if res.status == 0 { count += 1 }
                        }
                        statusMessage = "Экспортировано TXT: \(count)"
                        isWorking = false
                    }
                }
                .buttonStyle(.bordered)
                .disabled(isWorking)
            }
            if let msg = statusMessage { Text(msg).font(.caption).foregroundStyle(.green) }
            HStack {
                Spacer()
                Button("Закрыть") { onClose() }
            }
        }
        .padding(18)
        .frame(width: 360)
    }
}
