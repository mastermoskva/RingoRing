<div align="center">

<img src="docs/assets/AppMascot.png" width="128" height="128" alt="RingoRing Logo" />

# RingoRing

**Нативная macOS-утилита с контекстным радиальным меню прямо под курсором.**  
55+ локальных инструментов для фото, видео, аудио, PDF, файлов и macOS — с нулевым расходом батареи в фоне и нулём сторонних зависимостей.

[![macOS 14+](https://img.shields.io/badge/macOS-14.0%2B-000000?style=for-the-badge&logo=apple&logoColor=white)](https://github.com/mastermoskva/RingoRing/releases/latest)
[![Swift 5.10](https://img.shields.io/badge/Swift-5.10-F05138?style=for-the-badge&logo=swift&logoColor=white)](#архитектура-и-стек)
[![Zero Dependencies](https://img.shields.io/badge/Dependencies-0-10B981?style=for-the-badge)](#архитектура-и-стек)
[![Idle CPU 0.0%](https://img.shields.io/badge/Idle%20CPU-0.0%25-3B82F6?style=for-the-badge)](#инженерные-решения-и-производительность)
[![Tests 16/16](https://img.shields.io/badge/Tests-16%2F16%20Passing-22C55E?style=for-the-badge)](#сборка-и-тестирование)
[![License MIT](https://img.shields.io/badge/License-MIT-6B7280?style=for-the-badge)](LICENSE)

<br/>

**[🌐 Открыть страницу-витрину (GitHub Pages)](https://mastermoskva.github.io/RingoRing/)** · **[⬇️ Скачать RingoRing.dmg (v1.0.0)](https://github.com/mastermoskva/RingoRing/releases/download/v1.0.0/RingoRing.dmg)** · **[🎬 Промо-видео (1080p 60fps)](https://github.com/mastermoskva/RingoRing/releases/download/v1.0.0/RingoRing_Promo.mp4)** · **[📄 Презентация PDF](https://github.com/mastermoskva/RingoRing/releases/download/v1.0.0/RingoRing_Presentation.pdf)**

</div>

---

<p align="center">
  <img src="docs/assets/starter_ring.png" width="460" alt="RingoRing Starter Ring — Liquid Style" />
</p>

## О проекте

**RingoRing** — пет-проект и практическая работа по разработке нативного macOS-приложения с нуля на **Swift / SwiftUI / AppKit**. Вдохновлён идеей быстрых радиальных меню под курсором: вместо поиска программ и онлайн-конвертеров достаточно потянуть любой файл и нажать `⌥ Option` — кольцо мгновенно определит тип файла и откроет нужный набор инструментов прямо под указателем мыши.

Всё работает **100% локально на устройстве**: изображения, PDF, видео и конфиденциальные данные никогда не отправляются в облако, а оригиналы файлов никогда не перезаписываются.

---

## Визуальная витрина

### 5 стилей кольца (`Ring`, `Solar`, `Glass`, `Liquid`, `Mono`)
<p align="center">
  <img src="docs/assets/styles_grid.png" width="840" alt="5 стилей RingoRing" />
</p>

### 3 материала подложки (`Прозрачное`, `Матовое`, `Плотное`) и акценты
<p align="center">
  <img src="docs/assets/materials_grid.png" width="840" alt="Материалы RingoRing" />
</p>
<p align="center">
  <img src="docs/assets/accents_grid.png" width="840" alt="Акцентные цвета RingoRing" />
</p>

### Встроенные редакторы, Буфер обмена и Конструктор колец
<table>
  <tr>
    <td align="center" width="50%">
      <img src="docs/assets/video_compress_card.png" alt="Сжатие видео" /><br/>
      <sub><b>Сжатие видео</b> — живой прогноз веса, 1080p/720p/480p, QuickTime-совместимый HEVC (<code>hvc1</code>)</sub>
    </td>
    <td align="center" width="50%">
      <img src="docs/assets/clipboard_window.png" alt="Буфер обмена" /><br/>
      <sub><b>Буфер обмена</b> — история текста, ссылок, фото и файлов + избранное и Paste Queue</sub>
    </td>
  </tr>
  <tr>
    <td colspan="2" align="center">
      <img src="docs/assets/customizer_window.png" width="760" alt="Конструктор колец" /><br/>
      <sub><b>Конструктор колец</b> — переназначение любого сектора на инструменты, приложения, хоткеи, Shortcuts, папки и сайты</sub>
    </td>
  </tr>
</table>

---

## 6 контекстных колец (55+ инструментов)

| Кольцо | Триггер | Ключевые инструменты |
| :--- | :---: | :--- |
| **Быстрые (Старт)** | `⌥ + ⌘` | История буфера обмена + Paste Queue, Скриншоты/Запись, **Режим фокуса** (размытие фона + скрытие Dock), **Не спать** (обычный и с закрытой крышкой + автосон по таймеру + защита `<15%` и от перегрева), **Плавающий музыкальный плеер** (Apple Music / Spotify, обложки, перемотка, тексты LRCLIB), **Чистка клавиатуры**, Пипетка HEX, Тёмная тема |
| **Фото** | `Файл + ⌥` | Конвертация (`JPG / PNG / HEIC / WebP / TIFF / PDF`), Сжатие и подгонка под целевой размер (бинарный поиск качества), **Удаление/замена фона** (Apple Vision), Кадрирование + EXIF-ориентация, Аннотации, **Поделиться безопасно** (автоблюр лиц, имён `NLTagger`, телефонов, адресов и карт с проверкой Луна), Ресайз, Коллаж, QR-сканер, Фото в PDF |
| **Видео** | `Файл + ⌥` | Конвертация (`MP4 / MOV / GIF / M4A / WAV`), Сжатие с прогнозом веса (`HEVC hvc1` / `H.264 avc1`), Обрезка (`AVPlayer`), Ускорение/замедление (`0.25×–4.0×` без эффекта Apple Slo-Mo), Кадрирование, Разделение, Склейка (в т.ч. беззвучных записей экрана), Видео в GIF, Стоп-кадр, Удаление/извлечение звука |
| **Аудио** | `Файл + ⌥` | Конвертация (`M4A / WAV / AIFF / FLAC`), Сжатие по битрейту, Обрезка по вейвформе, Изменение скорости с сохранением тона, Разделение, Склейка, Метаданные |
| **PDF** | `Файл + ⌥` | Конвертация (`PNG / JPG / DOCX / TXT`), Объединение, Разделение, Перестановка/поворот страниц, **Подпись и заполнение** (рукописная подпись, текст, дата, галочки ✓), Сжатие с прогнозом, Пароль (установка/снятие), **Локальный OCR** (невидимый текстовый слой через Vision), Нумерация, Копирование всего текста |
| **Файлы, папки и `.app`** | `Файл + ⌥` | **Полка файлов поверх всех окон** (`Float` + Quick Look + drag-and-drop), AirDrop, Переместить/Копировать с **Undo**, Терминал, Путь/Имя, Переименование, Дубликат, ZIP, Инфо + SHA-256, **Порядок в папке** (сортировка по типам + Undo), **Деинсталлятор приложений** (поиск хвостов в `~/Library` + безопасный перенос в Корзину) |

---

## Инженерные решения и производительность

Проект намеренно написан на **чистом Swift без сторонних пакетов** (только системные фреймворки Apple: `SwiftUI`, `AppKit`, `Vision`, `AVFoundation`, `PDFKit`, `CoreImage`, `NaturalLanguage`, `CryptoKit`, `IOKit`, `QuickLookThumbnailing`, `Carbon`) и оптимизирован под реальную повседневную работу на MacBook:

- **0.0% CPU и 0 idle wakeups в фоне:** событийный движок глобальных триггеров (`CGEventTap` + `NSEvent` + резервный Carbon hotkey `⌃⌥Space`) без фоновых таймеров в простое, с kernel timer coalescing (`tolerance`) в буфере обмена. Замер `top` в покое: `0.0% CPU`, `0 IDLEW`, `0.0 Energy Impact`.
- **Нулевые фризы при наведении (`0.05 мс` на MainActor):** вместо синхронного `NSSound` (который блокировал главный поток и `CoreDrag` до 626 мс при пробуждении аудиочипа) реализован фоновый `AVAudioEngine` + предзагруженные `AVAudioPCMBuffer` с автоостановкой через 2.5с простоя.
- **Плавный 120 Гц UI без артефактов:** единый `Animatable` `Canvas` в стиле `Liquid`, угловой гистерезис с кратчайшей развёрткой угла `shortestUnwrappedAngle`, 65мс grace-таймер прохода через центр, нативный AppKit `ClickOrDragContainerView` для перетаскивания плавающих виджетов и spring-анимации для всех HUD-панелей.
- **QuickTime-совместимый медиапайплайн:** HEVC-сжатие с обязательным тегом `-tag:v hvc1` и `-pix_fmt yuv420p`; ускорение видео с жёстким лимитом `<= 60 fps CFR` (не создаёт 120fps Apple Slo-Mo) и цепочкой `atempo`; параллельное чтение `stdout`/`stderr` в `SafeFileOutput.runProcessAsync`, полностью исключающее 64 КБ POSIX pipe deadlock.
- **Безопасный режим «Не спать с закрытой крышкой»:** один запрос Touch ID / пароля запускает изолированный root-watchdog (`pmset -a disablesleep 1`), который сам гарантированно возвращает `disablesleep 0` (без повторного пароля) при выключении, окончании таймера, заряде `<15%`, перегреве или аварийном завершении процесса (`kill -0`).

---

## Архитектура и стек

```text
Sources/LumaRing/
├── App/          # AppDelegate (Menu Bar с кастомной иконкой), AppState, рендер промо-видео
├── Core/         # GlobalTriggerManager, ActionRouter, SoundEngine, SafeFileOutput, FloatingPanelSupport
├── Models/       # RingModels, DefaultRings (6 колец + сабринги), UndoRecord
├── RingUI/       # RingPanelController, RingOverlayView (5 стилей), RingShapes (геометрия + гистерезис)
├── Settings/     # SettingsWindowView, RingCustomizerView, OnboardingView
└── Tools/
    ├── Image/    # ImageProcessor, ShareSafelyEngine (Vision + OCR + NLTagger + Luhn), Crop/Annotate/BG
    ├── Media/    # VideoProcessor, AudioProcessor, VideoCompressView, редакторы видео/аудио
    ├── PDF/      # PDFProcessor (Vision OCR, шифрование, сжатие), PDFSignView
    ├── Files/    # FileOperations (Organize + AppUninstaller), FloatShelfManager, UndoToastController
    └── System/   # MusicEdgeController, KeepAwakeController, FocusModeController, CleanKeyboardController, ClipboardManager
```

---

## Установка

### Готовая сборка (macOS 14+ Apple Silicon / Intel)
1. Скачайте [**RingoRing.dmg**](https://github.com/mastermoskva/RingoRing/releases/download/v1.0.0/RingoRing.dmg) со страницы релизов.
2. Перетащите **RingoRing.app** в папку **Программы (Applications)**.
3. При первом запуске выдайте разрешение **Универсальный доступ (Accessibility)** в *Системные настройки → Конфиденциальность и безопасность* для работы глобальных жестов `Drag + ⌥` и `⌥ + ⌘`.
4. *(Опционально)* Для ускоренного видео/аудио-пайплайна рекомендуется `brew install ffmpeg` (при отсутствии `ffmpeg` приложение автоматически использует нативный `AVFoundation`).

---

## Сборка и тестирование

Требуется **macOS 14+** и **Xcode 16 / Swift 5.10+**.

```bash
# 1. Запуск 16 unit- и интеграционных тестов (включая реальную обработку видео/аудио/PDF/фото)
swift test

# 2. Генерация иконки, звуков и релизная сборка RingoRing.app
./scripts/build_app.sh

# 3. Упаковка в RingoRing.dmg
./scripts/build_dmg.sh

# 4. Запуск приложения
open "build/RingoRing.app"
```

---

<div align="center">
<sub>Сделано с нуля на Swift для macOS · <a href="https://mastermoskva.github.io/RingoRing/">Портфолио-страница RingoRing</a> · MIT License</sub>
</div>
