import AppKit
import AVFoundation
import SwiftUI

struct AudioWaveformTrimView: View {
    let url: URL
    var onClose: () -> Void

    @State private var waveform: [Float] = []
    @State private var duration: Double = 10
    @State private var startTime: Double = 0
    @State private var endTime: Double = 10
    @State private var isWorking = false
    @State private var statusMessage: String? = nil
    @State private var isError = false

    var body: some View {
        VStack(spacing: 14) {
            Text("Обрезка аудио — \(url.lastPathComponent)").font(.system(size: 14, weight: .semibold))

            GeometryReader { geo in
                HStack(alignment: .center, spacing: 2) {
                    ForEach(Array(waveform.enumerated()), id: \.offset) { idx, val in
                        let frac = Double(idx) / Double(max(1, waveform.count - 1))
                        let t = frac * duration
                        let inside = t >= startTime && t <= endTime
                        Capsule()
                            .fill(inside ? Color.accentColor : Color.secondary.opacity(0.3))
                            .frame(height: max(4, CGFloat(val) * geo.size.height * 0.9))
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .frame(height: 86)
            .padding(10)
            .background(RoundedRectangle(cornerRadius: 12).fill(Color.primary.opacity(0.05)))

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
                Button(isWorking ? "Сохранение..." : "Обрезать и сохранить") {
                    isWorking = true
                    isError = false
                    Task {
                        do {
                            let out = try await AudioProcessor.trim(url: url, start: startTime, end: endTime)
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
        .frame(width: 480)
        .task {
            duration = max(1, await AudioProcessor.duration(of: url))
            endTime = duration
            waveform = await AudioProcessor.extractWaveform(url: url, sampleCount: 72)
        }
    }
}

struct AudioConvertView: View {
    let urls: [URL]
    var onClose: () -> Void
    @State private var format: AudioOutputFormat = .m4a
    @State private var isWorking = false
    @State private var statusMessage: String? = nil
    @State private var isError = false

    var body: some View {
        VStack(spacing: 14) {
            Text("Конвертировать: \(urls.count == 1 ? urls[0].lastPathComponent : "\(urls.count) аудиофайлов")")
                .font(.system(size: 14, weight: .semibold))
            HStack(spacing: 10) {
                ForEach(AudioOutputFormat.allCases) { f in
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
                    Task {
                        var count = 0
                        var lastErr: String? = nil
                        for u in urls {
                            do {
                                _ = try await AudioProcessor.convert(url: u, to: format)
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
        .frame(width: 390)
    }
}

struct AudioCompressView: View {
    let url: URL
    var onClose: () -> Void
    @State private var bitrate: Int = 128
    @State private var duration: Double = 60
    @State private var isWorking = false
    @State private var statusMessage: String? = nil
    @State private var isError = false

    var body: some View {
        VStack(spacing: 14) {
            HStack {
                Text("Сжать: \(url.lastPathComponent)").font(.system(size: 14, weight: .semibold))
                Spacer()
                Text(SafeFileOutput.formattedByteCount(AudioProcessor.estimateCompressedSize(duration: duration, bitrateKbps: bitrate)))
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(.green)
            }
            Picker("Битрейт", selection: $bitrate) {
                ForEach([64, 96, 128, 192, 256], id: \.self) { b in Text("\(b) кбит/с").tag(b) }
            }
            .pickerStyle(.segmented)
            if let msg = statusMessage {
                Text(msg).font(.system(size: 12)).foregroundStyle(isError ? .red : .green)
            }
            HStack {
                Button("Закрыть") { onClose() }
                Spacer()
                Button(isWorking ? "Сжатие..." : "Сохранить копию") {
                    isWorking = true
                    isError = false
                    Task {
                        do {
                            let out = try await AudioProcessor.compress(url: url, bitrateKbps: bitrate)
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
        .frame(width: 420)
        .task { duration = await AudioProcessor.duration(of: url) }
    }
}

struct AudioSpeedView: View {
    let url: URL
    var onClose: () -> Void
    @State private var rate: Float = 1.25
    @State private var isWorking = false
    @State private var statusMessage: String? = nil
    @State private var isError = false

    var body: some View {
        VStack(spacing: 14) {
            Text("Скорость аудио — \(url.lastPathComponent)").font(.system(size: 14, weight: .semibold))
            Slider(value: $rate, in: 0.5...2.0, step: 0.05)
            Text("Темп: \(rate, specifier: "%.2f")× (тональность сохраняется)").font(.caption).foregroundStyle(.secondary)
            if let msg = statusMessage {
                Text(msg).font(.system(size: 12)).foregroundStyle(isError ? .red : .green)
            }
            HStack {
                Button("Закрыть") { onClose() }
                Spacer()
                Button(isWorking ? "Обработка..." : "Сохранить копию") {
                    isWorking = true
                    isError = false
                    Task {
                        do {
                            let out = try await AudioProcessor.changeSpeed(url: url, rate: rate)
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
        .frame(width: 400)
    }
}
