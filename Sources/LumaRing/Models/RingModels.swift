import AppKit
import Foundation
import SwiftUI

enum RingCategory: String, CaseIterable, Codable, Identifiable {
    case starter
    case images
    case pdf
    case video
    case audio
    case files

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .starter: return "Быстрые"
        case .images: return "Фото"
        case .pdf: return "PDF"
        case .video: return "Видео"
        case .audio: return "Аудио"
        case .files: return "Файлы"
        }
    }

    var shortTabName: String {
        switch self {
        case .starter: return "Старт"
        case .images: return "Фото"
        case .pdf: return "PDF"
        case .video: return "Видео"
        case .audio: return "Аудио"
        case .files: return "Файлы"
        }
    }

    var iconName: String {
        switch self {
        case .starter: return "command"
        case .images: return "photo"
        case .pdf: return "doc.richtext"
        case .video: return "film"
        case .audio: return "waveform"
        case .files: return "doc"
        }
    }

    var triggerHint: String {
        switch self {
        case .starter: return "⌥ ⌘"
        case .images: return "Фото + ⌥"
        case .pdf: return "PDF + ⌥"
        case .video: return "Видео + ⌥"
        case .audio: return "Аудио + ⌥"
        case .files: return "Файл + ⌥"
        }
    }
}

enum RingStyle: String, CaseIterable, Codable, Identifiable {
    case ring
    case solar
    case glass
    case liquid
    case mono

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .ring: return "Кольцо"
        case .solar: return "Соляр"
        case .glass: return "Стекло"
        case .liquid: return "Жидкое"
        case .mono: return "Моно"
        }
    }

    var subtitle: String {
        switch self {
        case .ring: return "Классическое колесо"
        case .solar: return "Орбитальные сферы"
        case .glass: return "Плитки, открытый центр"
        case .liquid: return "Плавный контур"
        case .mono: return "Иконки и риски"
        }
    }
}

enum RingMaterial: String, CaseIterable, Codable, Identifiable {
    case clear
    case frosted
    case solid

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .clear: return "Прозрачное"
        case .frosted: return "Матовое"
        case .solid: return "Плотное"
        }
    }
}

enum RingAccentPreset: String, CaseIterable, Codable, Identifiable {
    case white
    case champagne
    case amber
    case ice
    case custom

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .white: return "Белый"
        case .champagne: return "Шампань"
        case .amber: return "Янтарь"
        case .ice: return "Лёд"
        case .custom: return "Свой"
        }
    }

    var color: Color {
        switch self {
        case .white: return Color.white
        case .champagne: return Color(red: 0.851, green: 0.714, blue: 0.392) // #D9B664
        case .amber: return Color(red: 0.961, green: 0.557, blue: 0.169)     // #F58E2B
        case .ice: return Color(red: 0.455, green: 0.655, blue: 1.0)         // #74A7FF
        case .custom: return Color(red: 0.62, green: 0.94, blue: 0.22)
        }
    }
}

enum HoverSoundOption: String, CaseIterable, Codable, Identifiable {
    case crisp
    case soft
    case drip
    case drop
    case off

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .crisp: return "Чёткий"
        case .soft: return "Мягкий"
        case .drip: return "Капля"
        case .drop: return "Всплеск"
        case .off: return "Выкл"
        }
    }

    var resourceName: String? {
        switch self {
        case .crisp: return "RingHoverCrisp"
        case .soft: return "RingHoverSoft"
        case .drip: return "RingHoverDrip"
        case .drop: return "RingHoverDrop"
        case .off: return nil
        }
    }
}

enum TriggerMode: String, CaseIterable, Codable, Identifiable {
    case hold
    case toggle

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .hold: return "Удерживать и отпустить"
        case .toggle: return "Нажать и кликнуть"
        }
    }
}

enum CustomSliceKind: String, Codable, Equatable {
    case tool
    case app
    case keyCombo
    case shortcut
    case folder
    case website
    case subring
}

enum ToolGroup: String, CaseIterable {
    case screen = "ЭКРАН"
    case mac = "MAC"
    case files = "ФАЙЛЫ"
    case images = "ФОТО"
    case pdf = "PDF"
    case media = "МЕДИА"
}

enum BuiltInAction: String, CaseIterable, Codable, Identifiable {
    // Images
    case imageConvert
    case imageCompress
    case imageBackground
    case imageCrop
    case imageAnnotate
    case imageShareSafely
    case imageResize
    case imageRedact
    case imageCollage
    case imageReadQR
    case imagesToPDF

    // Video
    case videoConvert
    case videoCompress
    case videoTrim
    case videoSpeed
    case videoCrop
    case videoSplit
    case videoJoin
    case videoToGIF
    case videoSaveFrames
    case videoRemoveSound
    case videoExtractAudio

    // Audio
    case audioConvert
    case audioCompress
    case audioTrim
    case audioSpeed
    case audioSplit
    case audioJoin
    case audioInfo

    // PDF
    case pdfConvert
    case pdfMerge
    case pdfSplit
    case pdfOrganize
    case pdfSign
    case pdfCompress
    case pdfAddPassword
    case pdfRemovePassword
    case pdfOCR
    case pdfPageNumbers
    case pdfPagesToImages
    case pdfCopyAllText

    // Files
    case fileConvert
    case fileFloat
    case fileAirDrop
    case fileMoveTo
    case fileCopyTo
    case fileTerminal
    case fileCopyPath
    case fileCopyName
    case fileRename
    case fileDuplicate
    case fileZip
    case fileInfo
    case folderOrganize
    case appUninstall

    // Starter & System
    case clipboard
    case screenshot
    case captureArea
    case recordScreen
    case focusMode
    case keepAwake
    case missionControl
    case darkMode
    case musicPlayer
    case cleanKeyboard
    case pickColor
    case showDesktop
    case hideDock
    case lockScreen
    case sleepMac
    case muteAudio
    case emojiPicker
    case openSettings

    // Navigation
    case back

    var id: String { rawValue }

    var defaultTitle: String {
        switch self {
        case .imageConvert: return "Конверт"
        case .imageCompress: return "Сжать"
        case .imageBackground: return "Фон"
        case .imageCrop: return "Обрезка"
        case .imageAnnotate: return "Заметки"
        case .imageShareSafely: return "Безопасно"
        case .imageResize: return "Размер"
        case .imageRedact: return "Замазать"
        case .imageCollage: return "Коллаж"
        case .imageReadQR: return "QR-код"
        case .imagesToPDF: return "В PDF"
        case .videoConvert: return "Конверт"
        case .videoCompress: return "Сжать"
        case .videoTrim: return "Обрезать"
        case .videoSpeed: return "Скорость"
        case .videoCrop: return "Кадр"
        case .videoSplit: return "Разбить"
        case .videoJoin: return "Склеить"
        case .videoToGIF: return "В GIF"
        case .videoSaveFrames: return "Стоп-кадр"
        case .videoRemoveSound: return "Без звука"
        case .videoExtractAudio: return "Звук"
        case .audioConvert: return "Конверт"
        case .audioCompress: return "Сжать"
        case .audioTrim: return "Обрезать"
        case .audioSpeed: return "Скорость"
        case .audioSplit: return "Разбить"
        case .audioJoin: return "Склеить"
        case .audioInfo: return "Инфо"
        case .pdfConvert: return "Конверт"
        case .pdfMerge: return "Склеить"
        case .pdfSplit: return "Разбить"
        case .pdfOrganize: return "Страницы"
        case .pdfSign: return "Подпись"
        case .pdfCompress: return "Сжать"
        case .pdfAddPassword: return "Пароль"
        case .pdfRemovePassword: return "Снять пароль"
        case .pdfOCR: return "OCR текст"
        case .pdfPageNumbers: return "Номера"
        case .pdfPagesToImages: return "В фото"
        case .pdfCopyAllText: return "Весь текст"
        case .fileConvert: return "Конверт"
        case .fileFloat: return "Поверх окон"
        case .fileAirDrop: return "AirDrop"
        case .fileMoveTo: return "Переместить"
        case .fileCopyTo: return "Копировать"
        case .fileTerminal: return "Терминал"
        case .fileCopyPath: return "Путь"
        case .fileCopyName: return "Имя файла"
        case .fileRename: return "Переименовать"
        case .fileDuplicate: return "Дубликат"
        case .fileZip: return "Архив ZIP"
        case .fileInfo: return "О файле"
        case .folderOrganize: return "Порядок"
        case .appUninstall: return "Удалить"
        case .clipboard: return "Буфер"
        case .screenshot: return "Скриншот"
        case .captureArea: return "Область"
        case .recordScreen: return "Запись"
        case .focusMode: return "Фокус"
        case .keepAwake: return "Не спать"
        case .missionControl: return "Mission Control"
        case .darkMode: return "Тёмная тема"
        case .musicPlayer: return "Музыка"
        case .cleanKeyboard: return "Чистка клавиш"
        case .pickColor: return "Пипетка"
        case .showDesktop: return "Рабочий стол"
        case .hideDock: return "Скрыть Dock"
        case .lockScreen: return "Блокировка"
        case .sleepMac: return "Сон"
        case .muteAudio: return "Без звука"
        case .emojiPicker: return "Эмодзи"
        case .openSettings: return "Настройки"
        case .back: return "Назад"
        }
    }

    var descriptionText: String {
        switch self {
        case .imageConvert: return "Конвертация в JPG, PNG, HEIC, WebP или TIFF"
        case .imageCompress: return "Сжатие или подгонка под целевой размер файла"
        case .imageBackground: return "Удаление фона и добавление цвета или градиента"
        case .imageCrop: return "Кадрирование и поворот копии изображения"
        case .imageAnnotate: return "Стрелки, круги, текст и скрытие данных"
        case .imageShareSafely: return "Авто-блюр лиц, имён, телефонов, адресов и карт"
        case .imageResize: return "Изменение разрешения с прогнозом веса файла"
        case .imageRedact: return "Закрашивание конфиденциальных зон на фото"
        case .imageCollage: return "Объединение нескольких фото в коллаж"
        case .imageReadQR: return "Распознавание QR-кодов прямо с фото"
        case .imagesToPDF: return "Сборка нескольких изображений в один PDF"
        case .videoConvert: return "Конвертация в MP4, MOV, GIF, M4A или WAV"
        case .videoCompress: return "Сжатие с прогнозом размера и кодеком HEVC"
        case .videoTrim: return "Обрезка начала и конца видеоклипа"
        case .videoSpeed: return "Ускорение или замедление видео"
        case .videoCrop: return "Кадрирование видеокадра"
        case .videoSplit: return "Разделение клипа на несколько частей"
        case .videoJoin: return "Склейка нескольких видео в один файл"
        case .videoToGIF: return "Превращение видео в зацикленный GIF"
        case .videoSaveFrames: return "Сохранение стоп-кадров из видео"
        case .videoRemoveSound: return "Удаление аудиодорожки из видео"
        case .videoExtractAudio: return "Извлечение звука в M4A или WAV"
        case .audioConvert: return "Конвертация в M4A, WAV, AIFF или FLAC"
        case .audioCompress: return "Сжатие аудио под выбранный битрейт"
        case .audioTrim: return "Обрезка записи по форме волны"
        case .audioSpeed: return "Изменение темпа с сохранением тона"
        case .audioSplit: return "Разделение аудиозаписи на части"
        case .audioJoin: return "Объединение аудиодорожек в один трек"
        case .audioInfo: return "Сведения о кодеке, длительности и весе"
        case .pdfConvert: return "Экспорт страниц в фото или текст DOCX/TXT"
        case .pdfMerge: return "Объединение нескольких PDF в нужном порядке"
        case .pdfSplit: return "Извлечение выбранных страниц из PDF"
        case .pdfOrganize: return "Перестановка, поворот и удаление страниц"
        case .pdfSign: return "Подпись от руки, текст, дата и галочки ✓"
        case .pdfCompress: return "Сжатие PDF с прогнозом итогового веса"
        case .pdfAddPassword: return "Защита копии PDF паролем"
        case .pdfRemovePassword: return "Снятие пароля с PDF-документа"
        case .pdfOCR: return "Локальное распознавание текста в сканах"
        case .pdfPageNumbers: return "Добавление нумерации на каждую страницу"
        case .pdfPagesToImages: return "Экспорт всех страниц PDF как картинок"
        case .pdfCopyAllText: return "Копирование всего текста PDF в буфер"
        case .fileConvert: return "Конвертация документов в PDF или текст"
        case .fileFloat: return "Закрепить файлы на полке поверх всех окон"
        case .fileAirDrop: return "Отправить через AirDrop на iPhone или Mac"
        case .fileMoveTo: return "Переместить в папку с отменой в один клик"
        case .fileCopyTo: return "Скопировать в папку с отменой в один клик"
        case .fileTerminal: return "Открыть Терминал в папке этого файла"
        case .fileCopyPath: return "Скопировать полный путь файла в буфер"
        case .fileCopyName: return "Скопировать только имя файла"
        case .fileRename: return "Быстро переименовать файл"
        case .fileDuplicate: return "Создать копию рядом с оригиналом"
        case .fileZip: return "Упаковать в ZIP-архив"
        case .fileInfo: return "Размер, тип, даты, права и SHA-256"
        case .folderOrganize: return "Сортировка файлов по типам с отменой"
        case .appUninstall: return "Удалить приложение и его хвосты в Корзину"
        case .clipboard: return "История буфера, избранное и очередь вставки"
        case .screenshot: return "Снимок области, окна, экрана или запись"
        case .captureArea: return "Снимок выбранной области сразу в буфер"
        case .recordScreen: return "Запись видео с экрана"
        case .focusMode: return "Размыть фоновые окна и скрыть Dock"
        case .keepAwake: return "Не давать Mac уснуть 1, 3 или 8 часов"
        case .missionControl: return "Обзор всех окон и рабочих столов"
        case .darkMode: return "Переключить светлую и тёмную тему macOS"
        case .musicPlayer: return "Плеер у края экрана с текстами песен"
        case .cleanKeyboard: return "Заблокировать клавиши и трекпад для чистки"
        case .pickColor: return "Пипетка цвета экрана с копированием HEX"
        case .showDesktop: return "Показать рабочий стол"
        case .hideDock: return "Включить или выключить автоскрытие Dock"
        case .lockScreen: return "Мгновенно заблокировать экран Mac"
        case .sleepMac: return "Перевести Mac в режим сна"
        case .muteAudio: return "Выключить или включить системный звук"
        case .emojiPicker: return "Открыть панель эмодзи и символов"
        case .openSettings: return "Открыть настройки RingoRing"
        case .back: return "Вернуться в родительское кольцо"
        }
    }

    var sfSymbol: String {
        switch self {
        case .imageConvert, .videoConvert, .audioConvert, .pdfConvert, .fileConvert: return "arrow.left.arrow.right"
        case .imageCompress, .videoCompress, .audioCompress, .pdfCompress: return "arrow.down.circle"
        case .imageBackground: return "person.crop.rectangle"
        case .imageCrop, .videoCrop: return "crop"
        case .imageAnnotate: return "pencil.tip"
        case .imageShareSafely: return "hand.raised"
        case .imageResize: return "arrow.up.left.and.arrow.down.right"
        case .imageRedact: return "eye.slash"
        case .imageCollage: return "rectangle.grid.2x2"
        case .imageReadQR: return "qrcode.viewfinder"
        case .imagesToPDF: return "doc.richtext"
        case .videoTrim, .audioTrim: return "scissors"
        case .videoSpeed, .audioSpeed: return "gauge.with.dots.needle.67percent"
        case .videoSplit, .audioSplit, .pdfSplit: return "rectangle.split.2x1"
        case .videoJoin, .audioJoin, .pdfMerge: return "square.stack.3d.up"
        case .videoToGIF: return "sparkles.rectangle.stack"
        case .videoSaveFrames: return "photo.on.rectangle"
        case .videoRemoveSound: return "speaker.slash"
        case .videoExtractAudio: return "waveform.badge.plus"
        case .audioInfo, .fileInfo: return "info.circle"
        case .pdfOrganize: return "square.grid.2x2"
        case .pdfSign: return "signature"
        case .pdfAddPassword: return "lock"
        case .pdfRemovePassword: return "lock.open"
        case .pdfOCR: return "doc.text.viewfinder"
        case .pdfPageNumbers: return "number.square"
        case .pdfPagesToImages: return "photo.stack"
        case .pdfCopyAllText: return "doc.on.clipboard"
        case .fileFloat: return "pin"
        case .fileAirDrop: return "dot.radiowaves.left.and.right"
        case .fileMoveTo: return "folder.badge.plus"
        case .fileCopyTo: return "doc.on.doc"
        case .fileTerminal: return "terminal"
        case .fileCopyPath: return "link"
        case .fileCopyName: return "textformat"
        case .fileRename: return "pencil"
        case .fileDuplicate: return "plus.square.on.square"
        case .fileZip: return "archivebox"
        case .folderOrganize: return "folder.badge.gearshape"
        case .appUninstall: return "trash"
        case .clipboard: return "list.clipboard"
        case .screenshot: return "viewfinder"
        case .captureArea: return "camera.viewfinder"
        case .recordScreen: return "record.circle"
        case .focusMode: return "macwindow"
        case .keepAwake: return "bolt"
        case .missionControl: return "square.grid.2x2"
        case .darkMode: return "circle.lefthalf.filled"
        case .musicPlayer: return "music.note"
        case .cleanKeyboard: return "keyboard"
        case .pickColor: return "eyedropper"
        case .showDesktop: return "menubar.dock.rectangle"
        case .hideDock: return "dock.arrow.down.rectangle"
        case .lockScreen: return "lock.fill"
        case .sleepMac: return "moon.zzz"
        case .muteAudio: return "speaker.slash.fill"
        case .emojiPicker: return "face.smiling"
        case .openSettings: return "gearshape"
        case .back: return "arrow.uturn.backward"
        }
    }

    var group: ToolGroup {
        switch self {
        case .screenshot, .captureArea, .recordScreen, .pickColor, .focusMode, .missionControl, .showDesktop:
            return .screen
        case .clipboard, .keepAwake, .darkMode, .musicPlayer, .cleanKeyboard, .hideDock, .lockScreen, .sleepMac, .muteAudio, .emojiPicker, .openSettings, .folderOrganize, .appUninstall:
            return .mac
        case .fileConvert, .fileFloat, .fileAirDrop, .fileMoveTo, .fileCopyTo, .fileTerminal, .fileCopyPath, .fileCopyName, .fileRename, .fileDuplicate, .fileZip, .fileInfo, .back:
            return .files
        case .imageConvert, .imageCompress, .imageBackground, .imageCrop, .imageAnnotate, .imageShareSafely, .imageResize, .imageRedact, .imageCollage, .imageReadQR, .imagesToPDF:
            return .images
        case .pdfConvert, .pdfMerge, .pdfSplit, .pdfOrganize, .pdfSign, .pdfCompress, .pdfAddPassword, .pdfRemovePassword, .pdfOCR, .pdfPageNumbers, .pdfPagesToImages, .pdfCopyAllText:
            return .pdf
        case .videoConvert, .videoCompress, .videoTrim, .videoSpeed, .videoCrop, .videoSplit, .videoJoin, .videoToGIF, .videoSaveFrames, .videoRemoveSound, .videoExtractAudio, .audioConvert, .audioCompress, .audioTrim, .audioSpeed, .audioSplit, .audioJoin, .audioInfo:
            return .media
        }
    }
}

struct KeyComboPayload: Codable, Equatable {
    var keyCode: UInt16
    var modifiers: UInt64
    var displayString: String
}

struct RingSlice: Identifiable, Codable, Equatable {
    var id: UUID = UUID()
    var title: String
    var subtitle: String = ""
    var sfSymbol: String
    var kind: CustomSliceKind
    var action: BuiltInAction?
    var payload: String?
    var subringID: String?

    static func tool(_ action: BuiltInAction, title: String? = nil, symbol: String? = nil) -> RingSlice {
        RingSlice(
            title: title ?? action.defaultTitle,
            subtitle: action.descriptionText,
            sfSymbol: symbol ?? action.sfSymbol,
            kind: .tool,
            action: action
        )
    }

    static func subring(title: String, subtitle: String, sfSymbol: String, id: String) -> RingSlice {
        RingSlice(
            title: title,
            subtitle: subtitle,
            sfSymbol: sfSymbol,
            kind: .subring,
            action: nil,
            payload: nil,
            subringID: id
        )
    }

    static func app(name: String, path: String) -> RingSlice {
        RingSlice(title: name, subtitle: path, sfSymbol: "app.dashed", kind: .app, action: nil, payload: path)
    }

    static func folder(name: String, path: String) -> RingSlice {
        RingSlice(title: name, subtitle: path, sfSymbol: "folder", kind: .folder, action: nil, payload: path)
    }

    static func website(title: String, url: String) -> RingSlice {
        RingSlice(title: title, subtitle: url, sfSymbol: "globe", kind: .website, action: nil, payload: url)
    }

    static func shortcut(name: String) -> RingSlice {
        RingSlice(title: name, subtitle: "Apple Shortcut", sfSymbol: "bolt.square", kind: .shortcut, action: nil, payload: name)
    }

    static func keyCombo(_ combo: KeyComboPayload, title: String? = nil) -> RingSlice {
        let data = try? JSONEncoder().encode(combo)
        let json = data.flatMap { String(data: $0, encoding: .utf8) }
        return RingSlice(
            title: title ?? combo.displayString,
            subtitle: "Key Shortcut \(combo.displayString)",
            sfSymbol: "command.square",
            kind: .keyCombo,
            action: nil,
            payload: json
        )
    }
}

extension Color {
    init(hex: String) {
        let cleaned = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var int: UInt64 = 0
        Scanner(string: cleaned).scanHexInt64(&int)
        let r, g, b: UInt64
        switch cleaned.count {
        case 6:
            (r, g, b) = ((int >> 16) & 0xFF, (int >> 8) & 0xFF, int & 0xFF)
        default:
            (r, g, b) = (245, 142, 43)
        }
        self.init(.sRGB, red: Double(r) / 255, green: Double(g) / 255, blue: Double(b) / 255, opacity: 1)
    }

    func toHexString() -> String {
        guard let ns = NSColor(self).usingColorSpace(.sRGB) else { return "#F58E2B" }
        let r = Int(round(ns.redComponent * 255))
        let g = Int(round(ns.greenComponent * 255))
        let b = Int(round(ns.blueComponent * 255))
        return String(format: "#%02X%02X%02X", r, g, b)
    }

    var isLightColor: Bool {
        guard let ns = NSColor(self).usingColorSpace(.sRGB) else { return false }
        let lum = 0.299 * ns.redComponent + 0.587 * ns.greenComponent + 0.114 * ns.blueComponent
        return lum > 0.62
    }
}
