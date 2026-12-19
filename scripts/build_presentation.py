#!/usr/bin/env python3
"""
Builds a 12-slide Apple Keynote-style 16:9 PDF presentation for RingoRing
using real Retina Russian UI renders and Chrome headless --print-to-pdf.
"""
import base64
import os
import subprocess
import tempfile

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
PREVIEW_DIR = "/tmp/ringo_ru_preview"
OUT_DIR = os.path.join(ROOT, "deliverables")
os.makedirs(OUT_DIR, exist_ok=True)
OUT_PDF = os.path.join(OUT_DIR, "RingoRing_Presentation.pdf")


def b64_img(path):
    with open(path, "rb") as f:
        data = base64.b64encode(f.read()).decode("ascii")
    return f"data:image/png;base64,{data}"


def build_html():
    mascot = b64_img(os.path.join(ROOT, "Sources", "LumaRing", "Resources", "AppMascot.png"))
    styles_grid = b64_img(os.path.join(PREVIEW_DIR, "styles_grid.png"))
    materials_grid = b64_img(os.path.join(PREVIEW_DIR, "materials_grid.png"))
    accents_grid = b64_img(os.path.join(PREVIEW_DIR, "accents_grid.png"))
    starter_ring = b64_img(os.path.join(PREVIEW_DIR, "starter_ring.png"))
    accents_img = b64_img(os.path.join(PREVIEW_DIR, "accents_grid.png"))

    return f"""<!DOCTYPE html>
<html lang="ru">
<head>
<meta charset="UTF-8">
<title>RingoRing — Презентация</title>
<style>
  @page {{
    size: 16in 9in;
    margin: 0;
  }}
  * {{
    box-sizing: border-box;
    margin: 0;
    padding: 0;
  }}
  body {{
    font-family: -apple-system, BlinkMacSystemFont, "SF Pro Display", "SF Pro Text", "Helvetica Neue", sans-serif;
    -webkit-font-smoothing: antialiased;
    background: #0d0f14;
  }}
  .slide {{
    width: 16in;
    height: 9in;
    padding: 0.72in 0.85in;
    position: relative;
    overflow: hidden;
    display: flex;
    flex-direction: column;
    justify-content: space-between;
    page-break-after: always;
    break-after: page;
  }}
  .slide:last-child {{
    page-break-after: auto;
    break-after: auto;
  }}
  .light {{
    background: linear-gradient(180deg, #f5f5f7 0%, #ffffff 100%);
    color: #1d1d1f;
  }}
  .dark {{
    background: radial-gradient(circle at 80% 15%, rgba(245, 142, 43, 0.16), transparent 45%),
                radial-gradient(circle at 18% 85%, rgba(116, 167, 255, 0.14), transparent 45%),
                linear-gradient(180deg, #13151d 0%, #090a0f 100%);
    color: #f5f5f7;
  }}
  .eyebrow {{
    font-size: 13pt;
    font-weight: 700;
    letter-spacing: 0.14em;
    text-transform: uppercase;
    margin-bottom: 10px;
  }}
  .amber {{ color: #f58e2b; }}
  .blue {{ color: #007aff; }}
  .purple {{ color: #af52de; }}
  .green {{ color: #34c759; }}
  .red {{ color: #ff3b30; }}
  .ice {{ color: #74a7ff; }}

  h1 {{
    font-size: 56pt;
    font-weight: 700;
    letter-spacing: -0.03em;
    line-height: 1.05;
  }}
  h2 {{
    font-size: 36pt;
    font-weight: 700;
    letter-spacing: -0.025em;
    line-height: 1.1;
  }}
  .lead {{
    font-size: 18pt;
    line-height: 1.45;
    color: #6e6e73;
    max-width: 11in;
  }}
  .dark .lead {{
    color: rgba(245, 245, 247, 0.72);
  }}
  .footer {{
    display: flex;
    justify-content: space-between;
    align-items: center;
    font-size: 11pt;
    color: #86868b;
    padding-top: 12px;
    border-top: 1px solid rgba(0,0,0,0.06);
  }}
  .dark .footer {{
    color: rgba(255,255,255,0.42);
    border-top: 1px solid rgba(255,255,255,0.08);
  }}
  .footer-brand {{
    display: flex;
    align-items: center;
    gap: 8px;
    font-weight: 600;
  }}
  .footer-brand img {{
    width: 20px;
    height: 20px;
    border-radius: 5px;
  }}

  /* Cards & Grids */
  .grid-2 {{ display: grid; grid-template-columns: 1fr 1fr; gap: 26px; }}
  .grid-3 {{ display: grid; grid-template-columns: repeat(3, 1fr); gap: 22px; }}
  .grid-4 {{ display: grid; grid-template-columns: repeat(4, 1fr); gap: 18px; }}
  .split-55-45 {{ display: grid; grid-template-columns: 1.18fr 0.82fr; gap: 34px; align-items: center; }}
  .split-45-55 {{ display: grid; grid-template-columns: 0.88fr 1.12fr; gap: 34px; align-items: center; }}

  .card {{
    background: #ffffff;
    border-radius: 22px;
    padding: 24px 26px;
    border: 1.5px solid rgba(0, 0, 0, 0.08);
  }}
  .dark .card {{
    background: rgba(255, 255, 255, 0.055);
    border: 1px solid rgba(255, 255, 255, 0.12);
  }}
  .card h3 {{
    font-size: 17pt;
    font-weight: 700;
    margin-bottom: 8px;
    letter-spacing: -0.015em;
  }}
  .card p, .card li {{
    font-size: 13pt;
    line-height: 1.45;
    color: #515154;
  }}
  .dark .card p, .dark .card li {{
    color: rgba(245, 245, 247, 0.76);
  }}
  .card ul {{
    list-style: none;
    display: flex;
    flex-direction: column;
    gap: 7px;
  }}
  .card ul li::before {{
    content: "• ";
    color: #f58e2b;
    font-weight: 700;
  }}

  .pill-row {{
    display: flex;
    flex-wrap: wrap;
    gap: 10px;
    margin-top: 14px;
  }}
  .pill {{
    display: inline-flex;
    align-items: center;
    padding: 7px 15px;
    border-radius: 999px;
    font-size: 12pt;
    font-weight: 600;
    background: rgba(0,0,0,0.06);
    color: #1d1d1f;
  }}
  .dark .pill {{
    background: rgba(255,255,255,0.09);
    color: #f5f5f7;
    border: 1px solid rgba(255,255,255,0.12);
  }}
  .pill-amber {{ background: rgba(245,142,43,0.16) !important; color: #f58e2b !important; border-color: rgba(245,142,43,0.3) !important; }}
  .pill-blue {{ background: rgba(0,122,255,0.14) !important; color: #007aff !important; }}
  .pill-green {{ background: rgba(52,199,89,0.15) !important; color: #248a3d !important; }}
  .dark .pill-green {{ color: #30d158 !important; }}

  .img-frame {{
    border-radius: 22px;
    overflow: hidden;
    background: #f3f4f8;
    border: 1.5px solid rgba(0,0,0,0.08);
  }}
  .img-frame img {{
    width: 100%;
    height: auto;
    display: block;
  }}
  .stat-num {{
    font-size: 40pt;
    font-weight: 800;
    letter-spacing: -0.03em;
    background: linear-gradient(135deg, #ffffff 0%, #ffd89b 60%, #f58e2b 100%);
    -webkit-background-clip: text;
    -webkit-text-fill-color: transparent;
  }}
  .keycap {{
    display: inline-block;
    padding: 6px 14px;
    border-radius: 10px;
    background: #1d1d1f;
    color: #fff;
    font-weight: 700;
    font-size: 15pt;
  }}
  .compact-list {{
    display: grid;
    grid-template-columns: 1fr 1fr;
    gap: 14px 22px;
  }}
  .feat-item {{
    background: #ffffff;
    border-radius: 16px;
    padding: 15px 18px;
    border: 1.5px solid rgba(0,0,0,0.08);
  }}
  .dark .feat-item {{
    background: rgba(255,255,255,0.055);
    border: 1px solid rgba(255,255,255,0.09);
    box-shadow: none;
  }}
  .feat-title {{
    font-size: 13.5pt;
    font-weight: 700;
    margin-bottom: 4px;
  }}
  .feat-desc {{
    font-size: 11.5pt;
    line-height: 1.38;
    color: #6e6e73;
  }}
  .dark .feat-desc {{
    color: rgba(245,245,247,0.72);
  }}
</style>
</head>
<body>

<!-- SLIDE 1: COVER -->
<section class="slide dark">
  <div style="display:flex; justify-content:space-between; align-items:center;">
    <span class="pill pill-amber">Практическая работа · macOS 14+</span>
    <span style="font-size:12pt; color:rgba(255,255,255,0.5);">Swift 5.10 · SwiftUI · AppKit</span>
  </div>

  <div style="display:flex; flex-direction:column; align-items:center; text-align:center; gap:22px; margin:auto 0;">
    <img src="{mascot}" style="width:168px; height:168px; border-radius:38px;">
    <h1 style="font-size:74pt;">RingoRing</h1>
    <p class="lead" style="font-size:23pt; max-width:10.5in; text-align:center;">
      Контекстное радиальное меню для macOS.<br>
      65+ локальных инструментов для фото, PDF, видео, аудио, файлов и управления системой прямо под курсором.
    </p>
    <div class="pill-row" style="justify-content:center; margin-top:8px;">
      <span class="pill">6 контекстных колец</span>
      <span class="pill">5 визуальных стилей</span>
      <span class="pill">100% оффлайн на Mac</span>
      <span class="pill">0 сторонних зависимостей</span>
    </div>
  </div>

  <div class="footer">
    <div class="footer-brand"><img src="{mascot}"> RingoRing</div>
    <span>Презентация функциональности и архитектуры · 01 / 12</span>
  </div>
</section>

<!-- SLIDE 2: CONCEPT & GESTURES -->
<section class="slide light">
  <div>
    <div class="eyebrow amber">Концепция и UX</div>
    <h2>Одно кольцо вместо десятков программ и сайтов</h2>
    <p class="lead" style="margin-top:10px;">
      Повседневные задачи — сжать видео, перевести HEIC в JPG, подписать PDF или размыть карту на скриншоте — выполняются за секунду без открытия тяжёлых редакторов и загрузки файлов в облако.
    </p>
  </div>

  <div class="grid-3" style="margin:auto 0;">
    <div class="card">
      <div style="margin-bottom:14px;"><span class="keycap">Файл + ⌥</span></div>
      <h3>Контекстный вызов</h3>
      <p>Потяните любой файл (или группу файлов) и нажмите <b>⌥ Option</b>. RingoRing определит тип через <code>UniformTypeIdentifiers</code> и откроет нужное кольцо прямо под курсором.</p>
    </div>
    <div class="card">
      <div style="margin-bottom:14px;"><span class="keycap">⌥ + ⌘</span></div>
      <h3>Стартовое кольцо везде</h3>
      <p>Удерживайте <b>⌥ Option + ⌘ Command</b> в любой точке экрана (или резервный <b>⌃⌥Пробел</b>), чтобы мгновенно вызвать системные утилиты, буфер обмена, фокус и плеер.</p>
    </div>
    <div class="card">
      <div style="margin-bottom:14px;"><span class="keycap" style="background:#34c759;">100% Mac</span></div>
      <h3>Безопасно и неразрушающе</h3>
      <p>Оригиналы файлов никогда не перезаписываются — копии сохраняются рядом с уникальным именем. Обработка идёт локально на Apple Silicon без доступа к интернету.</p>
    </div>
  </div>

  <div class="footer">
    <div class="footer-brand"><img src="{mascot}"> RingoRing</div>
    <span>Концепция и жесты · 02 / 12</span>
  </div>
</section>

<!-- SLIDE 3: VISUAL SYSTEM (LOOKS) -->
<section class="slide light">
  <div>
    <div class="eyebrow amber">Оформление · Настройте под себя</div>
    <h2>5 стилей, 3 материала, любые акценты и 4 звука</h2>
  </div>

  <div class="split-55-45" style="margin:auto 0;">
    <div class="img-frame">
      <img src="{styles_grid}" alt="5 стилей кольца">
    </div>
    <div style="display:flex; flex-direction:column; gap:16px;">
      <div class="card" style="padding:18px 22px;">
        <h3>Пять стилей геометрии</h3>
        <ul>
          <li><b>Кольцо</b> — классическое сегментированное колесо</li>
          <li><b>Соляр</b> — орбитальные сферы с мягким свечением</li>
          <li><b>Стекло</b> — скруглённые плитки с открытым центром и пилюлей</li>
          <li><b>Жидкое</b> — параметрический контур с плавной выпуклостью</li>
          <li><b>Моно</b> — минималистичные иконки и радиальные риски</li>
        </ul>
      </div>
      <div class="img-frame">
        <img src="{materials_grid}" alt="3 материала">
      </div>
      <div class="card" style="padding:14px 20px;">
        <p style="font-size:12pt;"><b>Материалы:</b> Прозрачное, Матовое (<code>NSVisualEffectView</code>), Плотное · <b>Акценты:</b> Белый, Шампань, Янтарь, Лёд + <code>ColorPicker</code> · <b>Звуки ховера:</b> Чёткий, Мягкий, Капля, Всплеск (синтез <code>.caf</code>).</p>
      </div>
    </div>
  </div>

  <div class="footer">
    <div class="footer-brand"><img src="{mascot}"> RingoRing</div>
    <span>Визуальная система · 03 / 12</span>
  </div>
</section>

<!-- SLIDE 4: 6 RINGS MAP -->
<section class="slide dark">
  <div>
    <div class="eyebrow ice">Контекстная архитектура</div>
    <h2>Шесть специализированных колец + подкольца</h2>
    <p class="lead" style="margin-top:8px;">Приложение автоматически распознаёт изображения, видео, аудио, PDF, документы, папки и <code>.app</code>-бандлы, подстраивая 8 секторов и вложенные подкольца.</p>
  </div>

  <div class="grid-3" style="margin:auto 0;">
    <div class="card">
      <h3 class="amber">1. Фото (Images)</h3>
      <p>Конверт, Сжать (+ до размера), Фон (Vision), Обрезка, Заметки, Безопасно (Share Safely), Файл, Ещё (Размер, Замазать, Коллаж, QR, В PDF).</p>
    </div>
    <div class="card">
      <h3 class="purple">2. Видео (Video)</h3>
      <p>Конверт, Сжать (1080p/HEVC + прогноз), Обрезать, Скорость, Кадр, Разбить, Склеить, Файл (В GIF, Стоп-кадры, Без звука, Извлечь аудио).</p>
    </div>
    <div class="card">
      <h3 class="ice">3. Аудио (Audio)</h3>
      <p>Конверт (M4A/WAV/AIFF/FLAC), Сжать по битрейту, Обрезать по волне, Скорость с сохранением тона, Разбить, Склеить, Инфо.</p>
    </div>
    <div class="card">
      <h3 class="red">4. PDF и документы</h3>
      <p>Конверт, Склеить, Разбить, Страницы, Подпись и заполнение, Сжать, Файл, Ещё (Пароль, Снять пароль, OCR-поиск, Номера, В фото, Текст).</p>
    </div>
    <div class="card">
      <h3 class="green">5. Файлы, папки и .app</h3>
      <p>Конверт в PDF, Поверх окон (Float), AirDrop, Переместить/Копировать с Undo, Терминал, Путь, Переименовать, ZIP, Инфо, Порядок в папке, Удалить приложение.</p>
    </div>
    <div class="card">
      <h3 style="color:#ffffff;">6. Старт (⌥⌘ везде)</h3>
      <p>Буфер обмена (+ очередь), Скриншот/Запись, Фокус, Не спать, Mission Control, Тёмная тема, Музыка у края + Lyrics, Утилиты (Чистка клавиш, Пипетка и др.).</p>
    </div>
  </div>

  <div class="footer">
    <div class="footer-brand"><img src="{mascot}"> RingoRing</div>
    <span>Карта всех 6 колец · 04 / 12</span>
  </div>
</section>

<!-- SLIDE 5: IMAGES & SHARE SAFELY -->
<section class="slide light">
  <div>
    <div class="eyebrow amber">Кольцо «Фото» · 11 инструментов</div>
    <h2>Обработка изображений и защита приватности</h2>
  </div>

  <div class="split-55-45" style="margin:auto 0; align-items:start;">
    <div class="compact-list">
      <div class="feat-item">
        <div class="feat-title">Конвертация форматов</div>
        <div class="feat-desc">Пакетный перевод между JPG, PNG, HEIC, WebP, TIFF и PDF через <code>ImageIO</code> и <code>ffmpeg</code>.</div>
      </div>
      <div class="feat-item">
        <div class="feat-title">Сжатие и «Под целевой размер»</div>
        <div class="feat-desc">Живой прогноз веса до сохранения + бинарный подбор качества под лимит (например, &lt; 1 МБ).</div>
      </div>
      <div class="feat-item">
        <div class="feat-title">Удаление и замена фона</div>
        <div class="feat-desc">Локальная маска объекта через Apple Vision <code>VNGenerateForegroundInstanceMaskRequest</code> + цвет, градиент и тень.</div>
      </div>
      <div class="feat-item">
        <div class="feat-title">Обрезка и Изменение размера</div>
        <div class="feat-desc">Пресеты 1:1, 4:3, 16:9, 9:16, поворот на 90°, отражение и пакетный ресайз с прогнозом веса.</div>
      </div>
      <div class="feat-item">
        <div class="feat-title">Аннотации и Замазывание</div>
        <div class="feat-desc">Встроенный холст: стрелки, круги, рамки, перо, текстовые заметки и чёрные блоки Redact.</div>
      </div>
      <div class="feat-item">
        <div class="feat-title">Коллаж, QR-код и В PDF</div>
        <div class="feat-desc">Сетки 2×2 / 3×2 / полосы, мгновенное чтение QR (<code>VNDetectBarcodesRequest</code>) и сборка фото в PDF.</div>
      </div>
    </div>

    <div class="card" style="background:linear-gradient(180deg,#161922,#0f1117); color:#fff; border:none;">
      <div class="eyebrow ice" style="font-size:11pt;">Флагманская функция</div>
      <h3 style="font-size:21pt; color:#fff; margin-bottom:12px;">Поделиться безопасно (Share Safely)</h3>
      <p style="color:rgba(255,255,255,0.78); margin-bottom:14px;">
        Перед отправкой скриншота переписки или фото RingoRing полностью локально запускает 2-ступенчатый пайплайн анализа:
      </p>
      <ul style="gap:10px;">
        <li style="color:rgba(255,255,255,0.85);"><b>Лица:</b> <code>VNDetectFaceRectanglesRequest</code> находит лица и размывает их.</li>
        <li style="color:rgba(255,255,255,0.85);"><b>OCR-текст (RU + EN):</b> <code>VNRecognizeTextRequest</code> извлекает координаты слов.</li>
        <li style="color:rgba(255,255,255,0.85);"><b>Имена людей:</b> NLP-разметка через <code>NLTagger (.personalName)</code>.</li>
        <li style="color:rgba(255,255,255,0.85);"><b>Телефоны и адреса:</b> <code>NSDataDetector</code> + проверка e-mail.</li>
        <li style="color:rgba(255,255,255,0.85);"><b>Банковские карты:</b> поиск 13–19 цифр с валидацией по алгоритму Луна.</li>
      </ul>
      <div class="pill-row">
        <span class="pill" style="background:rgba(255,255,255,0.12); color:#fff;">Размытие / Чёрный блок / Пиксели</span>
        <span class="pill pill-amber">Копировать в 1 клик</span>
      </div>
    </div>
  </div>

  <div class="footer">
    <div class="footer-brand"><img src="{mascot}"> RingoRing</div>
    <span>Кольцо «Фото» · 05 / 12</span>
  </div>
</section>

<!-- SLIDE 6: VIDEO & AUDIO -->
<section class="slide dark">
  <div>
    <div class="eyebrow purple">Кольца «Видео» и «Аудио» · 18 инструментов</div>
    <h2>Монтаж, сжатие HEVC и работа со звуком на AVFoundation</h2>
  </div>

  <div class="grid-2" style="margin:auto 0; align-items:start;">
    <div class="card">
      <h3 class="purple" style="margin-bottom:14px;">Видео (11 инструментов)</h3>
      <ul style="gap:9px;">
        <li><b>Сжатие с прогнозом веса:</b> выбор разрешения (<code>Оригинал / 1080p / 720p / 480p</code>), пресетов (<code>Высокое / Стандарт / Компакт</code>), кодека <b>HEVC (H.265)</b> или точного целевого размера в МБ.</li>
        <li><b>Конвертация:</b> MP4, MOV, зацикленный <b>GIF</b>, M4A и WAV (с поддержкой MKV/WebM через ffmpeg).</li>
        <li><b>Обрезка (Trim):</b> живой плеер <code>AVPlayer</code> с точным выбором начала и конца.</li>
        <li><b>Скорость:</b> плавное замедление от 0.25× до ускорения 4× (<code>AVMutableComposition</code>).</li>
        <li><b>Кадрирование, Разделение и Склейка:</b> 1:1 / 9:16 / 16:9, разрез клипа на части и объединение роликов.</li>
        <li><b>Стоп-кадры и звук:</b> сохранение любого кадра в PNG, удаление аудиодорожки или извлечение звука.</li>
      </ul>
    </div>

    <div class="card">
      <h3 class="ice" style="margin-bottom:14px;">Аудио (7 инструментов)</h3>
      <ul style="gap:10px;">
        <li><b>Конвертация аудио:</b> пакетный экспорт в <b>M4A, WAV, AIFF и FLAC</b> без перезаписи исходников.</li>
        <li><b>Сжатие по битрейту:</b> 64 / 96 / 128 / 192 / 256 kbps с мгновенной оценкой итогового размера файла.</li>
        <li><b>Обрезка по волне (Waveform Trim):</b> визуализация звуковой волны из PCM-сэмплов <code>AVAudioFile</code> с выбором фрагмента.</li>
        <li><b>Изменение темпа с сохранением тона:</b> оффлайн-рендеринг через <code>AVAudioEngine</code> + <code>AVAudioUnitTimePitch</code> (0.5×–2.0×).</li>
        <li><b>Разбить, Склеить и Инфо:</b> деление записей на части, склейка нескольких треков и просмотр метаданных.</li>
      </ul>
      <div class="pill-row" style="margin-top:18px;">
        <span class="pill">AVFoundation</span>
        <span class="pill">AVAudioEngine</span>
        <span class="pill">HEVC H.265</span>
        <span class="pill">ImageIO GIF</span>
      </div>
    </div>
  </div>

  <div class="footer">
    <div class="footer-brand"><img src="{mascot}"> RingoRing</div>
    <span>Кольца «Видео» и «Аудио» · 06 / 12</span>
  </div>
</section>

<!-- SLIDE 7: PDF & DOCUMENTS -->
<section class="slide light">
  <div>
    <div class="eyebrow red">Кольцо «PDF и документы» · 12 инструментов</div>
    <h2>Полный цикл работы с PDF на базе PDFKit и Vision OCR</h2>
  </div>

  <div class="compact-list" style="margin:auto 0; grid-template-columns: repeat(3, 1fr); gap:18px;">
    <div class="feat-item">
      <div class="feat-title">Подпись и заполнение (Sign &amp; Fill)</div>
      <div class="feat-desc">Рисование подписи от руки с сохранением для повторного использования + добавление текста, текущей даты и галочек ✓ прямо поверх страниц.</div>
    </div>
    <div class="feat-item">
      <div class="feat-title">Распознавание сканов (OCR)</div>
      <div class="feat-desc">Vision распознаёт текст на отсканированных страницах и вшивает невидимый текстовый слой (<code>.invisible</code>) — документ ищется и копируется в Просмотре.</div>
    </div>
    <div class="feat-item">
      <div class="feat-title">Сжатие PDF с прогнозом</div>
      <div class="feat-desc">Три уровня сжатия (Лёгкое / Баланс / Сильное) с пересжатием страниц и показом итогового размера файла до сохранения.</div>
    </div>
    <div class="feat-item">
      <div class="feat-title">Склейка и Разделение</div>
      <div class="feat-desc">Объединение нескольких PDF с изменением порядка, а также извлечение нужных диапазонов страниц (например, <code>1-3, 5</code>) в один или отдельные файлы.</div>
    </div>
    <div class="feat-item">
      <div class="feat-title">Организация страниц</div>
      <div class="feat-desc">Визуальная сетка миниатюр: перестановка, поворот любой страницы на 90° и удаление лишних листов с сохранением новой копии.</div>
    </div>
    <div class="feat-item">
      <div class="feat-title">Пароль, Нумерация и Экспорт</div>
      <div class="feat-desc">Шифрование и снятие пароля, штамп номеров страниц (<code>1 / N</code>), экспорт страниц в PNG/JPG, копирование всего текста и конвертация DOCX/RTF/TXT в PDF.</div>
    </div>
  </div>

  <div class="footer">
    <div class="footer-brand"><img src="{mascot}"> RingoRing</div>
    <span>Кольцо «PDF» · 07 / 12</span>
  </div>
</section>

<!-- SLIDE 8: FILES, FLOAT, ORGANIZE, UNINSTALL -->
<section class="slide dark">
  <div>
    <div class="eyebrow green">Кольцо «Файлы, папки и приложения»</div>
    <h2>Полка поверх окон, порядок с отменой и чистое удаление .app</h2>
  </div>

  <div class="grid-3" style="margin:auto 0;">
    <div class="card">
      <h3 class="ice">Поверх окон (Float Shelf)</h3>
      <p style="margin-bottom:10px;">Закрепляйте фото, видео и документы в плавающей стопке поверх всех окон и всех рабочих столов (Spaces).</p>
      <ul>
        <li>Веерное раскрытие миниатюр при наведении</li>
        <li>Стеклянная сетка крупных превью</li>
        <li><b>Quick Look</b> по клику на любой файл</li>
        <li>Drag-and-drop в любое приложение и обратно</li>
      </ul>
    </div>
    <div class="card">
      <h3 class="green">Порядок в папке + Отмена</h3>
      <p style="margin-bottom:10px;">Сортирует захламлённые «Загрузки» или любую папку Finder по категориям (Фото, Видео, Документы, Архивы, Код).</p>
      <ul>
        <li>Сначала показывает полный предпросмотр</li>
        <li>После переноса появляется карточка <b>Отменить</b></li>
        <li>Откат в один клик возвращает каждый файл на исходное место и удаляет пустые папки</li>
      </ul>
    </div>
    <div class="card">
      <h3 class="red">Удаление приложений (.app)</h3>
      <p style="margin-bottom:10px;">При перетаскивании <code>.app</code> из Программ автоматически открывается глубокий деинсталлятор.</p>
      <ul>
        <li>Сканирует 10 директорий в <code>~/Library</code> (кэши, настройки, контейнеры, логи, LaunchAgents)</li>
        <li>Показывает точный вес каждого остатка</li>
        <li>Перемещает всё в <b>Корзину</b> — работает «Вернуть»</li>
      </ul>
    </div>
  </div>

  <div class="pill-row">
    <span class="pill">Переместить / Копировать с Undo</span>
    <span class="pill">AirDrop</span>
    <span class="pill">Архив ZIP (ditto)</span>
    <span class="pill">Терминал в папке</span>
    <span class="pill">Копировать путь / имя</span>
    <span class="pill">Переименовать</span>
    <span class="pill">О файле + SHA-256</span>
  </div>

  <div class="footer">
    <div class="footer-brand"><img src="{mascot}"> RingoRing</div>
    <span>Кольцо «Файлы» · 08 / 12</span>
  </div>
</section>

<!-- SLIDE 9: STARTER RING PART 1 -->
<section class="slide light">
  <div>
    <div class="eyebrow blue">Стартовое кольцо (⌥ ⌘) · Часть 1</div>
    <h2>Буфер обмена, Режим фокуса и «Не спать»</h2>
  </div>

  <div class="split-45-55" style="margin:auto 0;">
    <div class="img-frame">
      <img src="{starter_ring}" alt="Стартовое кольцо">
    </div>
    <div style="display:flex; flex-direction:column; gap:18px;">
      <div class="card" style="padding:20px 24px;">
        <h3 class="blue">История буфера обмена и Очередь вставки</h3>
        <p>Запоминает текст, ссылки, изображения и файлы с указанием приложения-источника. Мгновенный поиск, вкладки (<code>Все · Текст · Ссылки · Фото · Избранное</code>), пауза записи и <b>Очередь вставки</b> (последовательная вставка нескольких элементов по порядку).</p>
      </div>
      <div class="card" style="padding:20px 24px;">
        <h3 class="purple">Режим фокуса (Focus)</h3>
        <p>Размывает все фоновые окна на каждом мониторе с помощью динамической маски-выреза точно под активное окно (<code>Accessibility API</code>), автоматически следит за переключением приложений и скрывает Dock.</p>
      </div>
      <div class="card" style="padding:20px 24px;">
        <h3 class="green">Не спать (Keep Awake)</h3>
        <p>Таймер на <b>1, 3, 8 часов</b> или бессрочно (<code>IOPMAssertion</code> + <code>caffeinate</code>). Встроенный сторож каждые 30 сек проверяет батарею и температуру — автоотключение при заряде &lt;15% или перегреве.</p>
      </div>
    </div>
  </div>

  <div class="footer">
    <div class="footer-brand"><img src="{mascot}"> RingoRing</div>
    <span>Стартовое кольцо (1/2) · 09 / 12</span>
  </div>
</section>

<!-- SLIDE 10: STARTER RING PART 2 -->
<section class="slide dark">
  <div>
    <div class="eyebrow amber">Стартовое кольцо (⌥ ⌘) · Часть 2</div>
    <h2>Музыка у края, Чистка клавиш и системные действия</h2>
  </div>

  <div class="grid-2" style="margin:auto 0;">
    <div class="card">
      <h3 class="amber" style="margin-bottom:10px;">Музыкальный плеер у края экрана</h3>
      <ul style="gap:10px;">
        <li>Прячется компактным шариком у левого или правого края — можно перетащить и примагнитить к любой стороне экрана.</li>
        <li>Работает с <b>Apple Music</b> и <b>Spotify</b> через Apple Events; при смене трека выезжает тонкая пилюля-уведомление.</li>
        <li>Загружает синхронизированные тексты песен (<b>Lyrics</b> через открытый LRCLIB API) с подсветкой текущей строчки.</li>
      </ul>
    </div>
    <div class="card">
      <h3 class="ice" style="margin-bottom:10px;">Чистка клавиатуры (Clean Keyboard)</h3>
      <ul style="gap:10px;">
        <li>Перехватывает и блокирует <b>все клавиши</b> (включая системные кнопки яркости и громкости через <code>CGEventTap</code>).</li>
        <li>Опциональная блокировка трекпада на <b>30 сек, 1 или 2 минуты</b> с обратным отсчётом.</li>
        <li>Безопасная разблокировка удержанием <b>обеих клавиш ⌘</b> в течение 1 секунды + автозавершение через 15 минут.</li>
      </ul>
    </div>
  </div>

  <div class="grid-4" style="margin-top:8px;">
    <div class="feat-item">
      <div class="feat-title">Скриншот и Запись</div>
      <div class="feat-desc">Область в буфер, в файл и запись экрана через <code>screencapture</code> без запроса Screen Recording.</div>
    </div>
    <div class="feat-item">
      <div class="feat-title">Пипетка цвета</div>
      <div class="feat-desc">Системный <code>NSColorSampler</code>: выбор любого пикселя и мгновенное копирование HEX / RGB.</div>
    </div>
    <div class="feat-item">
      <div class="feat-title">Тёмная тема и Dock</div>
      <div class="feat-desc">Переключение оформления macOS, автоскрытие Dock, Mission Control и Рабочий стол.</div>
    </div>
    <div class="feat-item">
      <div class="feat-title">Питание и звук</div>
      <div class="feat-desc">Блокировка экрана, режим сна, быстрый Mute и системная панель эмодзи и символов.</div>
    </div>
  </div>

  <div class="footer">
    <div class="footer-brand"><img src="{mascot}"> RingoRing</div>
    <span>Стартовое кольцо (2/2) · 10 / 12</span>
  </div>
</section>

<!-- SLIDE 11: CUSTOMIZER & TECH STACK -->
<section class="slide light">
  <div>
    <div class="eyebrow purple">Кастомизация и архитектура</div>
    <h2>Редактор каждого сектора и нативный стек Apple</h2>
  </div>

  <div style="display:flex; flex-direction:column; gap:24px; margin:auto 0;">
    <div class="img-frame">
      <img src="{accents_img}" alt="Акценты RingoRing">
    </div>
    <div class="grid-2">
      <div class="card" style="padding:20px 24px;">
        <h3>6 источников для любого сектора</h3>
        <ul>
          <li><b>Инструменты</b> — 65+ встроенных действий с поиском</li>
          <li><b>Приложения</b> — запуск любого <code>.app</code> с его реальной иконкой</li>
          <li><b>Клавиши</b> — эмуляция произвольных горячих клавиш</li>
          <li><b>Команды</b> — запуск системных Apple Shortcuts</li>
          <li><b>Папки и Сайты</b> — мгновенное открытие директорий и URL</li>
        </ul>
      </div>
      <div class="card" style="padding:20px 24px;">
        <h3>Технологический стек (0 внешних пакетов)</h3>
        <p style="font-size:12.5pt; line-height:1.55;">
          <b>Swift 5.10 · SwiftUI · AppKit · CoreGraphics · CoreImage · ImageIO · Vision · NaturalLanguage · PDFKit · AVFoundation · AVFAudio · AVKit · QuickLookUI · QuickLookThumbnailing · IOKit · Carbon · ServiceManagement · CryptoKit · UniformTypeIdentifiers</b>
        </p>
      </div>
    </div>
  </div>

  <div class="footer">
    <div class="footer-brand"><img src="{mascot}"> RingoRing</div>
    <span>Кастомизация и стек технологий · 11 / 12</span>
  </div>
</section>

<!-- SLIDE 12: SUMMARY & CLOSING -->
<section class="slide dark">
  <div style="display:flex; justify-content:space-between; align-items:center;">
    <span class="eyebrow amber" style="margin:0;">Итоги практической работы</span>
    <span class="pill pill-green">XCTest: 8 / 8 пройдено · codesign OK</span>
  </div>

  <div class="grid-4" style="margin:26px 0 18px 0;">
    <div class="card" style="text-align:center;">
      <div class="stat-num">6</div>
      <p style="margin-top:6px;">Контекстных радиальных колец + подкольца</p>
    </div>
    <div class="card" style="text-align:center;">
      <div class="stat-num">65+</div>
      <p style="margin-top:6px;">Локальных инструментов без облака и подписок</p>
    </div>
    <div class="card" style="text-align:center;">
      <div class="stat-num">5 × 3</div>
      <p style="margin-top:6px;">Визуальных стилей, материалов и звуков ховера</p>
    </div>
    <div class="card" style="text-align:center;">
      <div class="stat-num">3.7 МБ</div>
      <p style="margin-top:6px;">Компактный нативный дистрибутив <code>RingoRing.dmg</code></p>
    </div>
  </div>

  <div style="display:flex; flex-direction:column; align-items:center; text-align:center; gap:14px; margin:auto 0;">
    <img src="{mascot}" style="width:118px; height:118px; border-radius:28px;">
    <h2 style="font-size:46pt;">RingoRing</h2>
    <p class="lead" style="text-align:center; font-size:17pt;">
      Собранный <code>RingoRing.app</code> установлен в <code>/Applications</code> · Полный исходный код в Swift Package · Промо-видео 1080p 60fps
    </p>
    <p style="font-size:15pt; color:#ffd89b; font-weight:600; margin-top:4px;">Спасибо за внимание!</p>
  </div>

  <div class="footer">
    <div class="footer-brand"><img src="{mascot}"> RingoRing</div>
    <span>Итоги · 12 / 12</span>
  </div>
</section>

</body>
</html>
"""


def main():
    html = build_html()
    with tempfile.NamedTemporaryFile(suffix=".html", delete=False, mode="w", encoding="utf-8") as f:
        f.write(html)
        html_path = f.name
    try:
        chrome = "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome"
        subprocess.run(
            [
                chrome,
                "--headless=new",
                "--disable-gpu",
                "--no-pdf-header-footer",
                f"--print-to-pdf={OUT_PDF}",
                f"file://{html_path}",
            ],
            check=True,
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
        )
        print(f"Created presentation PDF: {OUT_PDF}")
    finally:
        if os.path.exists(html_path):
            os.remove(html_path)


if __name__ == "__main__":
    main()
