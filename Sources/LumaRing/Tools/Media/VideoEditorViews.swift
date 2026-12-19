import AppKit
import AVKit
import SwiftUI

struct VideoConvertView: View {
    let urls: [URL]
    var onClose: () -> Void
    @State private var format: VideoOutputFormat = .mp4
    @State private var isWorking = false
    @State private var statusMessage: String? = nil
    @State private var isError = false

    var body: some View {
        VStack(spacing: 14) {
            Text("Конвертировать: \(urls.count == 1 ? urls[0].lastPathComponent : "\(urls.count) видео")")
                .font(.system(size: 14, weight: .semibold))
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 95))], spacing: 10) {
                ForEach(VideoOutputFormat.allCases) { f in
                    Button(f.rawValue) { format = f }
                        .buttonStyle(.bordered)
                        .tint(format == f ? .accentColor : .secondary)
                }
            }
            if let msg = statusMessage {
                Text(msg).font(.system(size: 12)).foregroundStyle(isError ? .red : .green)
            }
            HStack {
                Button("Закрыть") { onClose() }
                Spacer()
                Button(isWorking ? "Конвертация..." : "Конвертировать") {
                    isWorking = true
                    isError = false
                    statusMessage = nil
                    Task {
                        var count = 0
                        var lastErr: String? = nil
                        for u in urls {
                            do {
                                _ = try await VideoProcessor.convert(url: u, to: format)
                                count += 1
                            } catch {
                                lastErr = error.localizedDescription
                            }
                        }
                        if count > 0 {
                            statusMessage = "Готово: \(count) ф. в \(format.rawValue)"
                        } else if let err = lastErr {
                            isError = true
                            statusMessage = err
                        }
                        isWorking = false
                    }
                }
                .buttonStyle(.borderedProminent)
                .disabled(isWorking)
            }
        }
        .padding(18)
        .frame(width: 400)
    }
}

struct VideoTrimView: View {
    let url: URL
    var onClose: () -> Void
    @State private var player: AVPlayer? = nil
    @State private var duration: Double = 10
    @State private var startTime: Double = 0
    @State private var endTime: Double = 10
    @State private var isWorking = false
    @State private var statusMessage: String? = nil
    @State private var isError = false

    var body: some View {
        VStack(spacing: 12) {
            if let p = player {
                VideoPlayer(player: p)
                    .frame(height: 240)
                    .clipShape(RoundedRectangle(cornerRadius: 10))
            }
            HStack {
                Text("Начало: \(String(format: "%.1fс", startTime))").monospacedDigit()
                Slider(value: $startTime, in: 0...max(0.2, endTime - 0.1))
            }
            HStack {
                Text("Конец: \(String(format: "%.1fс", endTime))").monospacedDigit()
                Slider(value: $endTime, in: min(duration, startTime + 0.1)...max(0.3, duration))
            }
            if let msg = statusMessage {
                Text(msg).font(.system(size: 12)).foregroundStyle(isError ? .red : .green)
            }
            HStack {
                Button("Закрыть") { onClose() }
                Spacer()
                Button("Сохранить кадр") {
                    isError = false
                    Task {
                        let t = player?.currentTime().seconds ?? startTime
                        do {
                            let out = try await VideoProcessor.saveFrame(url: url, at: t)
                            statusMessage = "Кадр сохранён: \(out.lastPathComponent)"
                        } catch {
                            isError = true
                            statusMessage = error.localizedDescription
                        }
                    }
                }
                Button(isWorking ? "Обрезка..." : "Обрезать и сохранить") {
                    isWorking = true
                    isError = false
                    Task {
                        do {
                            let out = try await VideoProcessor.trim(url: url, startSeconds: startTime, endSeconds: endTime)
                            statusMessage = "Сохранено: \(out.lastPathComponent)"
                        } catch {
                            isError = true
                            statusMessage = error.localizedDescription
                        }
                        isWorking = false
                    }
                }
                .buttonStyle(.borderedProminent)
                .disabled(isWorking)
            }
        }
        .padding(18)
        .frame(width: 520)
        .task {
            player = AVPlayer(url: url)
            let meta = await VideoProcessor.loadMetadata(url: url)
            duration = max(1, meta.duration)
            endTime = duration
        }
        .onDisappear {
            player?.pause()
            player = nil
        }
    }
}

struct VideoSpeedView: View {
    let url: URL
    var onClose: () -> Void
    @State private var rate: Double = 1.5
    @State private var isWorking = false
    @State private var statusMessage: String? = nil
    @State private var isError = false

    var body: some View {
        VStack(spacing: 14) {
            Text("Скорость видео — \(url.lastPathComponent)").font(.system(size: 14, weight: .semibold))
            HStack(spacing: 8) {
                ForEach([0.5, 0.75, 1.25, 1.5, 2.0], id: \.self) { r in
                    Button("\(r, specifier: "%.2g")×") { rate = r }
                        .buttonStyle(.bordered)
                        .tint(rate == r ? .accentColor : .secondary)
                }
            }
            Slider(value: $rate, in: 0.25...4.0, step: 0.05)
            Text("Скорость: \(rate, specifier: "%.2f")×").font(.caption).foregroundStyle(.secondary)
            if let msg = statusMessage {
                Text(msg).font(.system(size: 12)).foregroundStyle(isError ? .red : .green)
            }
            HStack {
                Button("Закрыть") { onClose() }
                Spacer()
                Button(isWorking ? "Экспорт..." : "Сохранить копию") {
                    isWorking = true
                    isError = false
                    statusMessage = nil
                    Task {
                        do {
                            let out = try await VideoProcessor.changeSpeed(url: url, rate: rate)
                            statusMessage = "Сохранено: \(out.lastPathComponent)"
                        } catch {
                            isError = true
                            statusMessage = error.localizedDescription
                        }
                        isWorking = false
                    }
                }
                .buttonStyle(.borderedProminent)
                .disabled(isWorking)
            }
        }
        .padding(18)
        .frame(width: 410)
    }
}

struct VideoCropView: View {
    let url: URL
    var onClose: () -> Void
    @State private var aspect: String = "1:1"
    @State private var isWorking = false
    @State private var statusMessage: String? = nil
    @State private var isError = false

    var body: some View {
        VStack(spacing: 14) {
            Text("Кадрировать видео — \(url.lastPathComponent)").font(.system(size: 14, weight: .semibold))
            Picker("Пропорции", selection: $aspect) {
                Text("Квадрат 1:1").tag("1:1")
                Text("Вертикаль 9:16").tag("9:16")
                Text("Широкий 16:9").tag("16:9")
                Text("Центр 80%").tag("80")
            }
            .pickerStyle(.segmented)
            if let msg = statusMessage {
                Text(msg).font(.system(size: 12)).foregroundStyle(isError ? .red : .green)
            }
            HStack {
                Button("Закрыть") { onClose() }
                Spacer()
                Button(isWorking ? "Кадрирование..." : "Сохранить копию") {
                    isWorking = true
                    isError = false
                    Task {
                        let rect: CGRect
                        switch aspect {
                        case "1:1": rect = CGRect(x: 0.22, y: 0.0, width: 0.56, height: 1.0)
                        case "9:16": rect = CGRect(x: 0.34, y: 0.0, width: 0.32, height: 1.0)
                        case "16:9": rect = CGRect(x: 0.0, y: 0.1, width: 1.0, height: 0.8)
                        default: rect = CGRect(x: 0.1, y: 0.1, width: 0.8, height: 0.8)
                        }
                        do {
                            let out = try await VideoProcessor.crop(url: url, normalizedRect: rect)
                            statusMessage = "Сохранено: \(out.lastPathComponent)"
                        } catch {
                            isError = true
                            statusMessage = error.localizedDescription
                        }
                        isWorking = false
                    }
                }
                .buttonStyle(.borderedProminent)
                .disabled(isWorking)
            }
        }
        .padding(18)
        .frame(width: 460)
    }
}

struct VideoSplitView: View {
    let url: URL
    var onClose: () -> Void
    @State private var duration: Double = 10
    @State private var splitAt: Double = 5
    @State private var isWorking = false
    @State private var statusMessage: String? = nil
    @State private var isError = false

    var body: some View {
        VStack(spacing: 14) {
            Text("Разделить видео — \(url.lastPathComponent)").font(.system(size: 14, weight: .semibold))
            HStack {
                Text("Точка: \(String(format: "%.1fс", splitAt))")
                Slider(value: $splitAt, in: 0.2...max(0.4, duration - 0.2))
            }
            if let msg = statusMessage {
                Text(msg).font(.system(size: 12)).foregroundStyle(isError ? .red : .green)
            }
            HStack {
                Button("Закрыть") { onClose() }
                Spacer()
                Button(isWorking ? "Разделение..." : "Разделить на 2 клипа") {
                    isWorking = true
                    isError = false
                    Task {
                        do {
                            let outs = try await VideoProcessor.split(url: url, atSeconds: splitAt)
                            statusMessage = "Сохранено клипов: \(outs.count)"
                        } catch {
                            isError = true
                            statusMessage = error.localizedDescription
                        }
                        isWorking = false
                    }
                }
                .buttonStyle(.borderedProminent)
                .disabled(isWorking)
            }
        }
        .padding(18)
        .frame(width: 410)
        .task {
            let m = await VideoProcessor.loadMetadata(url: url)
            duration = max(1, m.duration)
            splitAt = duration / 2
        }
    }
}

struct VideoJoinView: View {
    @State var urls: [URL]
    var onClose: () -> Void
    @State private var isWorking = false
    @State private var statusMessage: String? = nil
    @State private var isError = false

    var body: some View {
        VStack(spacing: 12) {
            HStack {
                Text("Склеить видео").font(.system(size: 14, weight: .semibold))
                Spacer()
                Button("Добавить клипы...") {
                    let p = NSOpenPanel()
                    p.allowsMultipleSelection = true
                    p.allowedContentTypes = [.movie, .mpeg4Movie, .quickTimeMovie]
                    if p.runModal() == .OK { urls.append(contentsOf: p.urls) }
                }
            }
            List {
                ForEach(Array(urls.enumerated()), id: \.offset) { idx, u in
                    HStack {
                        Text("\(idx + 1). \(u.lastPathComponent)")
                        Spacer()
                        Button { urls.remove(at: idx) } label: { Image(systemName: "xmark") }.buttonStyle(.borderless)
                    }
                }
            }
            .frame(height: 180)
            if let msg = statusMessage {
                Text(msg).font(.system(size: 12)).foregroundStyle(isError ? .red : .green)
            }
            HStack {
                Button("Закрыть") { onClose() }
                Spacer()
                Button(isWorking ? "Склейка..." : "Склеить и сохранить") {
                    isWorking = true
                    isError = false
                    Task {
                        do {
                            let out = try await VideoProcessor.join(urls: urls)
                            statusMessage = "Сохранено: \(out.lastPathComponent)"
                        } catch {
                            isError = true
                            statusMessage = error.localizedDescription
                        }
                        isWorking = false
                    }
                }
                .buttonStyle(.borderedProminent)
                .disabled(urls.count < 2 || isWorking)
            }
        }
        .padding(18)
        .frame(width: 420)
    }
}

struct VideoGIFView: View {
    let url: URL
    var onClose: () -> Void
    @State private var fps: Double = 12
    @State private var width: Double = 480
    @State private var isWorking = false
    @State private var statusMessage: String? = nil
    @State private var isError = false

    var body: some View {
        VStack(spacing: 14) {
            Text("Видео в GIF — \(url.lastPathComponent)").font(.system(size: 14, weight: .semibold))
            HStack { Text("Кадров/с: \(Int(fps))"); Slider(value: $fps, in: 5...24, step: 1) }
            HStack { Text("Ширина: \(Int(width)) px"); Slider(value: $width, in: 240...800, step: 40) }
            if let msg = statusMessage {
                Text(msg).font(.system(size: 12)).foregroundStyle(isError ? .red : .green)
            }
            HStack {
                Button("Закрыть") { onClose() }
                Spacer()
                Button(isWorking ? "Создание GIF..." : "Экспорт GIF") {
                    isWorking = true
                    isError = false
                    Task {
                        do {
                            let out = try await VideoProcessor.videoToGIF(url: url, fps: Int(fps), maxWidth: CGFloat(width))
                            statusMessage = "Сохранено: \(out.lastPathComponent)"
                        } catch {
                            isError = true
                            statusMessage = error.localizedDescription
                        }
                        isWorking = false
                    }
                }
                .buttonStyle(.borderedProminent)
                .disabled(isWorking)
            }
        }
        .padding(18)
        .frame(width: 390)
    }
}
