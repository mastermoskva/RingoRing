import AppKit
import SwiftUI

@MainActor
final class ActionRouter {
    static let shared = ActionRouter()

    private var openWindows: [UUID: NSWindow] = [:]
    var onOpenSettings: (() -> Void)?
    var onOpenRingWithFiles: (([URL]) -> Void)?

    private init() {}

    func presentWindow<V: View>(title: String, rootView: (@escaping () -> Void) -> V) {
        let id = UUID()
        let close: () -> Void = { [weak self] in
            if let win = self?.openWindows.removeValue(forKey: id) {
                win.close()
            }
        }
        let view = rootView(close)
        let hosting = NSHostingController(rootView: view)
        let win = NSWindow(contentViewController: hosting)
        win.title = title
        win.styleMask = [.titled, .closable, .miniaturizable, .resizable]
        win.isReleasedWhenClosed = false
        win.center()
        openWindows[id] = win
        NSApp.activate(ignoringOtherApps: true)
        win.makeKeyAndOrderFront(nil)
    }

    func execute(slice: RingSlice, files: [URL]) {
        switch slice.kind {
        case .app:
            if let path = slice.payload {
                NSWorkspace.shared.openApplication(at: URL(fileURLWithPath: path), configuration: NSWorkspace.OpenConfiguration())
            }
        case .folder:
            if let path = slice.payload {
                NSWorkspace.shared.open(URL(fileURLWithPath: path))
            }
        case .website:
            if let str = slice.payload {
                let full = str.hasPrefix("http://") || str.hasPrefix("https://") ? str : "https://\(str)"
                if let url = URL(string: full) { NSWorkspace.shared.open(url) }
            }
        case .shortcut:
            if let name = slice.payload {
                Task {
                    _ = await SafeFileOutput.runProcessAsync(executable: "/usr/bin/shortcuts", arguments: ["run", name])
                }
            }
        case .keyCombo:
            if let json = slice.payload, let data = json.data(using: .utf8),
               let combo = try? JSONDecoder().decode(KeyComboPayload.self, from: data) {
                let src = CGEventSource(stateID: .hidSystemState)
                let down = CGEvent(keyboardEventSource: src, virtualKey: combo.keyCode, keyDown: true)
                down?.flags = CGEventFlags(rawValue: combo.modifiers)
                let up = CGEvent(keyboardEventSource: src, virtualKey: combo.keyCode, keyDown: false)
                up?.flags = CGEventFlags(rawValue: combo.modifiers)
                down?.post(tap: .cghidEventTap)
                up?.post(tap: .cghidEventTap)
            }
        case .subring:
            break
        case .tool:
            guard let action = slice.action else { return }
            executeBuiltIn(action, files: files)
        }
    }

    func executeBuiltIn(_ action: BuiltInAction, files: [URL]) {
        let first = files.first

        switch action {
        // MARK: Images
        case .imageConvert:
            guard !files.isEmpty else { return }
            presentWindow(title: "Конвертация фото") { close in ImageConvertView(urls: files, onClose: close) }
        case .imageCompress:
            guard !files.isEmpty else { return }
            presentWindow(title: "Сжатие фото") { close in ImageCompressView(urls: files, onClose: close) }
        case .imageBackground:
            guard let u = first else { return }
            presentWindow(title: "Удаление и замена фона") { close in ImageBackgroundView(url: u, onClose: close) }
        case .imageCrop:
            guard let u = first else { return }
            presentWindow(title: "Кадрирование") { close in ImageCropView(url: u, onClose: close) }
        case .imageAnnotate:
            guard let u = first else { return }
            presentWindow(title: "Аннотации") { close in ImageAnnotateView(url: u, initialTool: .arrow, onClose: close) }
        case .imageRedact:
            guard let u = first else { return }
            presentWindow(title: "Замазать данные") { close in ImageAnnotateView(url: u, initialTool: .redact, onClose: close) }
        case .imageShareSafely:
            guard let u = first else { return }
            presentWindow(title: "Поделиться безопасно") { close in ShareSafelyView(url: u, onClose: close) }
        case .imageResize:
            guard !files.isEmpty else { return }
            presentWindow(title: "Изменить размер") { close in ImageResizeView(urls: files, onClose: close) }
        case .imageCollage:
            guard !files.isEmpty else { return }
            presentWindow(title: "Коллаж") { close in ImageCollageView(urls: files, onClose: close) }
        case .imageReadQR:
            guard let u = first else { return }
            presentWindow(title: "Сканер QR-кода") { close in QRCodeResultView(url: u, onClose: close) }
        case .imagesToPDF:
            guard !files.isEmpty else { return }
            let list = files
            Task.detached(priority: .userInitiated) {
                do {
                    let out = try ImageProcessor.imagesToPDF(urls: list)
                    await MainActor.run {
                        UndoToastController.shared.showMessage(title: "PDF создан", detail: out.lastPathComponent)
                    }
                } catch {
                    await MainActor.run {
                        UndoToastController.shared.showMessage(title: "Ошибка создания PDF", detail: error.localizedDescription)
                    }
                }
            }

        // MARK: Video
        case .videoConvert:
            guard !files.isEmpty else { return }
            presentWindow(title: "Конвертация видео") { close in VideoConvertView(urls: files, onClose: close) }
        case .videoCompress:
            guard let u = first else { return }
            presentWindow(title: "Сжатие видео") { close in VideoCompressView(url: u, onClose: close) }
        case .videoTrim:
            guard let u = first else { return }
            presentWindow(title: "Обрезка видео") { close in VideoTrimView(url: u, onClose: close) }
        case .videoSpeed:
            guard let u = first else { return }
            presentWindow(title: "Скорость видео") { close in VideoSpeedView(url: u, onClose: close) }
        case .videoCrop:
            guard let u = first else { return }
            presentWindow(title: "Кадрирование видео") { close in VideoCropView(url: u, onClose: close) }
        case .videoSplit:
            guard let u = first else { return }
            presentWindow(title: "Разделить видео") { close in VideoSplitView(url: u, onClose: close) }
        case .videoJoin:
            guard !files.isEmpty else { return }
            presentWindow(title: "Склеить видео") { close in VideoJoinView(urls: files, onClose: close) }
        case .videoToGIF:
            guard let u = first else { return }
            presentWindow(title: "Видео в GIF") { close in VideoGIFView(url: u, onClose: close) }
        case .videoSaveFrames:
            guard let u = first else { return }
            presentWindow(title: "Сохранить кадр из видео") { close in VideoTrimView(url: u, onClose: close) }
        case .videoRemoveSound:
            guard let u = first else { return }
            Task {
                do {
                    let out = try await VideoProcessor.removeSound(url: u)
                    UndoToastController.shared.showMessage(title: "Звук удалён", detail: out.lastPathComponent)
                } catch {
                    UndoToastController.shared.showMessage(title: "Ошибка удаления звука", detail: error.localizedDescription)
                }
            }
        case .videoExtractAudio:
            guard let u = first else { return }
            Task {
                do {
                    let out = try await VideoProcessor.extractAudio(url: u, toWAV: false)
                    UndoToastController.shared.showMessage(title: "Аудио извлечено", detail: out.lastPathComponent)
                } catch {
                    UndoToastController.shared.showMessage(title: "Не удалось извлечь аудио", detail: error.localizedDescription)
                }
            }

        // MARK: Audio
        case .audioConvert:
            guard !files.isEmpty else { return }
            presentWindow(title: "Конвертация аудио") { close in AudioConvertView(urls: files, onClose: close) }
        case .audioCompress:
            guard let u = first else { return }
            presentWindow(title: "Сжатие аудио") { close in AudioCompressView(url: u, onClose: close) }
        case .audioTrim:
            guard let u = first else { return }
            presentWindow(title: "Обрезка аудио") { close in AudioWaveformTrimView(url: u, onClose: close) }
        case .audioSpeed:
            guard let u = first else { return }
            presentWindow(title: "Скорость аудио") { close in AudioSpeedView(url: u, onClose: close) }
        case .audioSplit:
            guard let u = first else { return }
            Task {
                do {
                    let dur = await AudioProcessor.duration(of: u)
                    let outs = try await AudioProcessor.split(url: u, at: dur / 2)
                    UndoToastController.shared.showMessage(title: "Разделено на \(outs.count) файла")
                } catch {
                    UndoToastController.shared.showMessage(title: "Ошибка разделения", detail: error.localizedDescription)
                }
            }
        case .audioJoin:
            guard !files.isEmpty else { return }
            Task {
                do {
                    let out = try await AudioProcessor.join(urls: files)
                    UndoToastController.shared.showMessage(title: "Аудио склеено", detail: out.lastPathComponent)
                } catch {
                    UndoToastController.shared.showMessage(title: "Ошибка склейки", detail: error.localizedDescription)
                }
            }
        case .audioInfo:
            guard let u = first else { return }
            presentWindow(title: "Сведения об аудио") { close in FileInfoView(url: u, onClose: close) }

        // MARK: PDF
        case .pdfConvert:
            guard let u = first else { return }
            presentWindow(title: "Конвертация PDF") { close in PDFConvertView(url: u, onClose: close) }
        case .pdfMerge:
            guard !files.isEmpty else { return }
            presentWindow(title: "Объединить PDF") { close in PDFMergeView(urls: files, onClose: close) }
        case .pdfSplit:
            guard let u = first else { return }
            presentWindow(title: "Разделить PDF") { close in PDFSplitView(url: u, onClose: close) }
        case .pdfOrganize:
            guard let u = first else { return }
            presentWindow(title: "Страницы PDF") { close in PDFOrganizeView(url: u, onClose: close) }
        case .pdfSign:
            guard let u = first else { return }
            presentWindow(title: "Подпись и заполнение PDF") { close in PDFSignView(url: u, onClose: close) }
        case .pdfCompress:
            guard let u = first else { return }
            presentWindow(title: "Сжатие PDF") { close in PDFCompressView(url: u, onClose: close) }
        case .pdfAddPassword:
            guard let u = first else { return }
            presentWindow(title: "Защитить PDF паролем") { close in PDFPasswordView(url: u, isRemoving: false, onClose: close) }
        case .pdfRemovePassword:
            guard let u = first else { return }
            presentWindow(title: "Снять пароль с PDF") { close in PDFPasswordView(url: u, isRemoving: true, onClose: close) }
        case .pdfOCR:
            guard let u = first else { return }
            presentWindow(title: "Распознавание текста (OCR)") { close in PDFOCRProgressView(url: u, onClose: close) }
        case .pdfPageNumbers:
            guard let u = first else { return }
            presentWindow(title: "Нумерация страниц PDF") { close in PDFPageNumbersView(url: u, onClose: close) }
        case .pdfPagesToImages:
            guard let u = first else { return }
            Task.detached(priority: .userInitiated) {
                do {
                    let outs = try PDFProcessor.pagesToImages(url: u, format: .png)
                    await MainActor.run {
                        UndoToastController.shared.showMessage(title: "Экспортировано страниц: \(outs.count)")
                    }
                } catch {
                    await MainActor.run {
                        UndoToastController.shared.showMessage(title: "Ошибка экспорта", detail: error.localizedDescription)
                    }
                }
            }
        case .pdfCopyAllText:
            guard let u = first else { return }
            let (_, count) = PDFProcessor.copyAllText(url: u)
            UndoToastController.shared.showMessage(title: "Текст PDF скопирован", detail: "Символов: \(count)")

        // MARK: Files
        case .fileConvert:
            guard !files.isEmpty else { return }
            presentWindow(title: "Конвертация документа") { close in DocConvertView(urls: files, onClose: close) }
        case .fileFloat:
            guard !files.isEmpty else { return }
            FloatShelfManager.shared.addFiles(files)
        case .fileAirDrop:
            FileOperations.airDrop(files)
        case .fileMoveTo:
            guard !files.isEmpty else { return }
            presentWindow(title: "Переместить в...") { close in MoveCopyPickerView(urls: files, isCopy: false, onClose: close) }
        case .fileCopyTo:
            guard !files.isEmpty else { return }
            presentWindow(title: "Копировать в...") { close in MoveCopyPickerView(urls: files, isCopy: true, onClose: close) }
        case .fileTerminal:
            if let u = first { FileOperations.openInTerminal(u) }
        case .fileCopyPath:
            FileOperations.copyPath(files, nameOnly: false)
            UndoToastController.shared.showMessage(title: "Путь скопирован")
        case .fileCopyName:
            FileOperations.copyPath(files, nameOnly: true)
            UndoToastController.shared.showMessage(title: "Имя файла скопировано")
        case .fileRename:
            guard let u = first else { return }
            presentWindow(title: "Переименовать") { close in InlineRenameView(url: u, onClose: close) }
        case .fileDuplicate:
            let list = files
            Task.detached(priority: .userInitiated) {
                do {
                    let outs = try FileOperations.duplicateFiles(list)
                    await MainActor.run {
                        UndoToastController.shared.showMessage(title: "Создано копий: \(outs.count)")
                    }
                } catch {
                    await MainActor.run {
                        UndoToastController.shared.showMessage(title: "Ошибка дублирования", detail: error.localizedDescription)
                    }
                }
            }
        case .fileZip:
            let list = files
            Task.detached(priority: .userInitiated) {
                do {
                    let out = try FileOperations.zipFiles(list)
                    await MainActor.run {
                        UndoToastController.shared.showMessage(title: "Архив создан", detail: out.lastPathComponent)
                    }
                } catch {
                    await MainActor.run {
                        UndoToastController.shared.showMessage(title: "Ошибка архивации", detail: error.localizedDescription)
                    }
                }
            }
        case .fileInfo:
            guard let u = first else { return }
            presentWindow(title: "Сведения о файле") { close in FileInfoView(url: u, onClose: close) }
        case .folderOrganize:
            if let u = first {
                let folder = FileClassifier.isFolder(u) ? u : u.deletingLastPathComponent()
                presentWindow(title: "Порядок в папке") { close in OrganizeFolderView(folderURL: folder, onClose: close) }
            } else {
                Task {
                    let folder = await SafeFileOutput.frontmostFinderFolderAsync()
                        ?? FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask).first!
                    presentWindow(title: "Порядок в папке") { close in OrganizeFolderView(folderURL: folder, onClose: close) }
                }
            }
        case .appUninstall:
            if let u = first, FileClassifier.isAppBundle(u) {
                presentWindow(title: "Удаление приложения") { close in AppUninstallerView(appURL: u, onClose: close) }
            } else {
                let p = NSOpenPanel()
                p.directoryURL = URL(fileURLWithPath: "/Applications")
                p.allowedContentTypes = [.application]
                if p.runModal() == .OK, let appURL = p.url {
                    presentWindow(title: "Удаление приложения") { close in AppUninstallerView(appURL: appURL, onClose: close) }
                }
            }

        // MARK: Starter & System
        case .clipboard:
            ClipboardManager.shared.rememberFrontmostApp()
            presentWindow(title: "Буфер обмена") { close in ClipboardWindowView(manager: ClipboardManager.shared, onClose: close) }
        case .screenshot:
            SystemActions.captureAreaToFile()
        case .captureArea:
            SystemActions.captureAreaToClipboard()
        case .recordScreen:
            SystemActions.recordScreen()
        case .focusMode:
            FocusModeController.shared.toggle()
        case .keepAwake:
            presentWindow(title: "Не спать") { close in KeepAwakePickerView(onClose: close) }
        case .missionControl:
            SystemActions.openMissionControl()
        case .darkMode:
            SystemActions.toggleDarkMode()
        case .musicPlayer:
            MusicEdgeController.shared.toggle()
        case .cleanKeyboard:
            CleanKeyboardController.shared.start()
        case .pickColor:
            SystemActions.pickColor()
        case .showDesktop:
            SystemActions.showDesktop()
        case .hideDock:
            SystemActions.toggleHideDock()
        case .lockScreen:
            SystemActions.lockScreen()
        case .sleepMac:
            SystemActions.sleepMac()
        case .muteAudio:
            SystemActions.toggleMute()
        case .emojiPicker:
            SystemActions.showEmojiPicker()
        case .openSettings:
            onOpenSettings?()
        case .back:
            break
        }
    }
}
