import Foundation
import UniformTypeIdentifiers

enum DefaultRings {
    static func defaultSlices(for category: RingCategory) -> [RingSlice] {
        switch category {
        case .starter:
            return [
                .tool(.clipboard),
                .tool(.screenshot),
                .tool(.focusMode),
                .tool(.keepAwake),
                .tool(.missionControl),
                .tool(.darkMode),
                .tool(.musicPlayer),
                .subring(title: "Утилиты", subtitle: "Чистка клавиш, Порядок, Пипетка и др.", sfSymbol: "switch.2", id: "utilities")
            ]

        case .images:
            return [
                .tool(.imageConvert),
                .tool(.imageCompress),
                .tool(.imageBackground),
                .tool(.imageCrop),
                .tool(.imageAnnotate),
                .subring(title: "Файл", subtitle: "Поверх окон, AirDrop, Переместить, Инфо", sfSymbol: "doc", id: "file"),
                .tool(.imageShareSafely),
                .subring(title: "Ещё", subtitle: "Размер, Замазать, Коллаж, QR и В PDF", sfSymbol: "ellipsis.circle", id: "images_more")
            ]

        case .video:
            return [
                .tool(.videoConvert),
                .tool(.videoCompress),
                .tool(.videoTrim),
                .tool(.videoSpeed),
                .tool(.videoCrop),
                .tool(.videoSplit),
                .tool(.videoJoin),
                .subring(title: "Файл", subtitle: "GIF, Кадры, Звук, Поверх окон и AirDrop", sfSymbol: "doc", id: "video_more")
            ]

        case .audio:
            return [
                .tool(.audioConvert),
                .tool(.audioCompress),
                .tool(.audioTrim),
                .tool(.audioSpeed),
                .tool(.audioSplit),
                .tool(.audioJoin),
                .tool(.audioInfo),
                .subring(title: "Файл", subtitle: "Поверх окон, AirDrop, Переместить, Инфо", sfSymbol: "doc", id: "file")
            ]

        case .pdf:
            return [
                .tool(.pdfConvert),
                .tool(.pdfMerge),
                .tool(.pdfSplit),
                .tool(.pdfOrganize),
                .tool(.pdfSign),
                .tool(.pdfCompress),
                .subring(title: "Файл", subtitle: "Поверх окон, AirDrop, Переместить, Инфо", sfSymbol: "doc", id: "file"),
                .subring(title: "Ещё", subtitle: "Пароль, OCR, Номера страниц и Текст", sfSymbol: "ellipsis.circle", id: "pdf_more")
            ]

        case .files:
            return [
                .tool(.fileConvert),
                .tool(.fileFloat),
                .tool(.fileAirDrop),
                .tool(.fileMoveTo),
                .tool(.fileCopyTo),
                .tool(.fileTerminal),
                .tool(.fileCopyPath),
                .subring(title: "Ещё", subtitle: "Переименовать, Дубликат, ZIP, Инфо, Порядок", sfSymbol: "ellipsis.circle", id: "files_more")
            ]
        }
    }

    static func contextualSlices(base: [RingSlice], category: RingCategory, urls: [URL]) -> [RingSlice] {
        guard category == .files, let first = urls.first else { return base }
        var modified = base
        if first.pathExtension.lowercased() == "app" {
            if !modified.isEmpty {
                modified[0] = .tool(.appUninstall)
            }
        } else if FileClassifier.isFolder(first) {
            if !modified.isEmpty {
                modified[0] = .tool(.folderOrganize)
            }
        }
        return modified
    }

    static func subringSlices(for id: String) -> [RingSlice] {
        switch id {
        case "utilities":
            return [
                .tool(.cleanKeyboard),
                .tool(.folderOrganize),
                .tool(.pickColor),
                .tool(.showDesktop),
                .tool(.hideDock),
                .tool(.lockScreen),
                .tool(.muteAudio),
                .tool(.emojiPicker)
            ]

        case "images_more":
            return [
                .tool(.imageResize),
                .tool(.imageRedact),
                .tool(.imageCollage),
                .tool(.imageReadQR),
                .tool(.imagesToPDF),
                .tool(.fileFloat),
                .tool(.fileAirDrop),
                .tool(.back)
            ]

        case "video_more":
            return [
                .tool(.videoToGIF),
                .tool(.videoSaveFrames),
                .tool(.videoRemoveSound),
                .tool(.videoExtractAudio),
                .tool(.fileFloat),
                .tool(.fileAirDrop),
                .tool(.fileInfo),
                .tool(.back)
            ]

        case "pdf_more":
            return [
                .tool(.pdfAddPassword),
                .tool(.pdfRemovePassword),
                .tool(.pdfOCR),
                .tool(.pdfPageNumbers),
                .tool(.pdfPagesToImages),
                .tool(.pdfCopyAllText),
                .tool(.fileInfo),
                .tool(.back)
            ]

        case "files_more":
            return [
                .tool(.fileRename),
                .tool(.fileDuplicate),
                .tool(.fileZip),
                .tool(.fileInfo),
                .tool(.fileCopyName),
                .tool(.folderOrganize),
                .tool(.appUninstall),
                .tool(.back)
            ]

        case "file":
            return [
                .tool(.fileFloat),
                .tool(.fileAirDrop),
                .tool(.fileMoveTo),
                .tool(.fileCopyTo),
                .tool(.fileRename),
                .tool(.fileDuplicate),
                .tool(.fileZip),
                .tool(.fileInfo)
            ]

        default:
            return [.tool(.back)]
        }
    }
}

enum FileClassifier {
    private static let imageExts: Set<String> = ["jpg", "jpeg", "png", "heic", "heif", "webp", "tiff", "tif", "bmp", "gif", "ico", "icns"]
    private static let videoExts: Set<String> = ["mp4", "mov", "m4v", "mkv", "avi", "webm", "mts", "ts", "flv"]
    private static let audioExts: Set<String> = ["mp3", "m4a", "wav", "aiff", "aif", "flac", "aac", "ogg", "opus", "caf"]

    static func isAppBundle(_ url: URL) -> Bool {
        url.pathExtension.lowercased() == "app"
    }

    static func isFolder(_ url: URL) -> Bool {
        if isAppBundle(url) { return false }
        var isDir: ObjCBool = false
        return FileManager.default.fileExists(atPath: url.path, isDirectory: &isDir) && isDir.boolValue
    }

    static func classify(urls: [URL]) -> RingCategory {
        guard let first = urls.first else { return .starter }
        if isAppBundle(first) || isFolder(first) {
            return .files
        }
        let ext = first.pathExtension.lowercased()
        if ext == "pdf" { return .pdf }
        if imageExts.contains(ext) { return .images }
        if videoExts.contains(ext) { return .video }
        if audioExts.contains(ext) { return .audio }

        if let type = UTType(filenameExtension: ext) {
            if type.conforms(to: .pdf) { return .pdf }
            if type.conforms(to: .image) { return .images }
            if type.conforms(to: .movie) || type.conforms(to: .video) { return .video }
            if type.conforms(to: .audio) { return .audio }
        }
        return .files
    }
}
