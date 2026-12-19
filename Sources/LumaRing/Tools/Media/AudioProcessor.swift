import AVFoundation
import Foundation

enum AudioOutputFormat: String, CaseIterable, Identifiable {
    case m4a = "M4A"
    case wav = "WAV"
    case aiff = "AIFF"
    case flac = "FLAC"

    var id: String { rawValue }
    var fileExtension: String { rawValue.lowercased() }
}

enum AudioProcessor {
    static func duration(of url: URL) async -> Double {
        let asset = AVURLAsset(url: url)
        let d = (try? await asset.load(.duration))?.seconds ?? 0
        return d.isFinite ? d : 0
    }

    static func extractWaveform(url: URL, sampleCount: Int = 80) async -> [Float] {
        await Task.detached(priority: .userInitiated) {
            guard let file = try? AVAudioFile(forReading: url) else {
                return Array(repeating: 0.25, count: sampleCount)
            }
            let totalFrames = Int(file.length)
            guard totalFrames > 0 else { return Array(repeating: 0.2, count: sampleCount) }

            let format = file.processingFormat
            let framesPerBucket = max(1, totalFrames / sampleCount)
            var peaks: [Float] = []
            peaks.reserveCapacity(sampleCount)

            let chunkCapacity = AVAudioFrameCount(min(framesPerBucket, 4096))
            guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: chunkCapacity) else {
                return Array(repeating: 0.25, count: sampleCount)
            }

            for i in 0..<sampleCount {
                file.framePosition = AVAudioFramePosition(i * framesPerBucket)
                do {
                    try file.read(into: buffer, frameCount: chunkCapacity)
                    if let ch = buffer.floatChannelData?[0] {
                        var maxVal: Float = 0.05
                        let n = Int(buffer.frameLength)
                        for j in stride(from: 0, to: n, by: max(1, n / 64)) {
                            maxVal = max(maxVal, abs(ch[j]))
                        }
                        peaks.append(min(1.0, maxVal))
                    } else {
                        peaks.append(0.1)
                    }
                } catch {
                    peaks.append(0.1)
                }
            }
            return peaks
        }.value
    }

    static func convert(url: URL, to format: AudioOutputFormat) async throws -> URL {
        let out = SafeFileOutput.uniqueURL(near: url, suffix: "", newExtension: format.fileExtension)
        if let ffmpeg = SafeFileOutput.ffmpegPath() {
            var args = ["-nostats", "-loglevel", "error", "-y", "-i", url.path]
            switch format {
            case .m4a: args += ["-c:a", "aac", "-b:a", "192k"]
            case .wav: args += ["-c:a", "pcm_s16le"]
            case .aiff: args += ["-c:a", "pcm_s16be"]
            case .flac: args += ["-c:a", "flac"]
            }
            args.append(out.path)
            let res = await SafeFileOutput.runProcessAsync(executable: ffmpeg, arguments: args)
            if res.status == 0 && SafeFileOutput.fileSize(at: out) > 0 {
                return out
            }
            try? FileManager.default.removeItem(at: out)
        }
        let asset = AVURLAsset(url: url)
        guard let session = AVAssetExportSession(asset: asset, presetName: AVAssetExportPresetAppleM4A) else {
            throw NSError(domain: "RingoRing.Audio", code: 1, userInfo: [NSLocalizedDescriptionKey: "Конвертация аудио недоступна"])
        }
        session.outputURL = out
        session.outputFileType = .m4a
        await session.export()
        if let err = session.error { throw err }
        return out
    }

    static func estimateCompressedSize(duration: Double, bitrateKbps: Int) -> Int64 {
        Int64((Double(bitrateKbps) * 1000.0 / 8.0) * max(1.0, duration))
    }

    static func compress(url: URL, bitrateKbps: Int) async throws -> URL {
        let out = SafeFileOutput.uniqueURL(near: url, suffix: "\(bitrateKbps)k", newExtension: "m4a")
        if let ffmpeg = SafeFileOutput.ffmpegPath() {
            let res = await SafeFileOutput.runProcessAsync(
                executable: ffmpeg,
                arguments: ["-nostats", "-loglevel", "error", "-y", "-i", url.path, "-c:a", "aac", "-b:a", "\(bitrateKbps)k", out.path]
            )
            if res.status == 0 && SafeFileOutput.fileSize(at: out) > 0 { return out }
            try? FileManager.default.removeItem(at: out)
        }
        return try await convert(url: url, to: .m4a)
    }

    static func trim(url: URL, start: Double, end: Double, suffix: String = "trimmed") async throws -> URL {
        let safeStart = max(0, start)
        let safeEnd = max(safeStart + 0.1, end)
        let out = SafeFileOutput.uniqueURL(near: url, suffix: suffix, newExtension: "m4a")

        // Prefer ffmpeg so FLAC, OGG, WAV, MP3 all trim reliably
        if let ffmpeg = SafeFileOutput.ffmpegPath() {
            let res = await SafeFileOutput.runProcessAsync(
                executable: ffmpeg,
                arguments: [
                    "-nostats", "-loglevel", "error", "-y",
                    "-ss", String(format: "%.3f", safeStart),
                    "-to", String(format: "%.3f", safeEnd),
                    "-i", url.path,
                    "-c:a", "aac", "-b:a", "192k",
                    out.path
                ]
            )
            if res.status == 0 && SafeFileOutput.fileSize(at: out) > 0 {
                return out
            }
            try? FileManager.default.removeItem(at: out)
        }

        let asset = AVURLAsset(url: url)
        guard let session = AVAssetExportSession(asset: asset, presetName: AVAssetExportPresetAppleM4A) else {
            throw NSError(domain: "RingoRing.Audio", code: 2, userInfo: [NSLocalizedDescriptionKey: "Обрезка аудио недоступна"])
        }
        session.outputURL = out
        session.outputFileType = .m4a
        session.timeRange = CMTimeRange(
            start: CMTime(seconds: safeStart, preferredTimescale: 600),
            duration: CMTime(seconds: max(0.1, safeEnd - safeStart), preferredTimescale: 600)
        )
        await session.export()
        if let err = session.error { throw err }
        return out
    }

    static func changeSpeed(url: URL, rate: Float) async throws -> URL {
        let safeRate = max(0.25, min(4.0, Double(rate)))
        let rateLabel = String(format: "%.2gx", safeRate)
        let out = SafeFileOutput.uniqueURL(near: url, suffix: rateLabel, newExtension: "m4a")

        if let ffmpeg = SafeFileOutput.ffmpegPath() {
            let atempo = VideoProcessor.atempoFilterChain(for: safeRate)
            let res = await SafeFileOutput.runProcessAsync(
                executable: ffmpeg,
                arguments: ["-nostats", "-loglevel", "error", "-y", "-i", url.path, "-filter:a", atempo, "-c:a", "aac", "-b:a", "192k", out.path]
            )
            if res.status == 0 && SafeFileOutput.fileSize(at: out) > 0 { return out }
            try? FileManager.default.removeItem(at: out)
        }

        // Native AVAudioEngine offline rendering with pitch-preserving AVAudioUnitTimePitch
        return try await Task.detached(priority: .userInitiated) {
            let inputFile = try AVAudioFile(forReading: url)
            let format = inputFile.processingFormat
            let engine = AVAudioEngine()
            let player = AVAudioPlayerNode()
            let timePitch = AVAudioUnitTimePitch()
            timePitch.rate = Float(safeRate)
            engine.attach(player)
            engine.attach(timePitch)
            engine.connect(player, to: timePitch, format: format)
            engine.connect(timePitch, to: engine.mainMixerNode, format: format)
            try engine.enableManualRenderingMode(.offline, format: format, maximumFrameCount: 4096)
            try engine.start()
            player.scheduleFile(inputFile, at: nil, completionHandler: nil)
            player.play()

            let outWav = SafeFileOutput.uniqueURL(near: url, suffix: rateLabel, newExtension: "wav")
            let outputFile = try AVAudioFile(forWriting: outWav, settings: format.settings)
            let buffer = AVAudioPCMBuffer(pcmFormat: engine.manualRenderingFormat, frameCapacity: engine.manualRenderingMaximumFrameCount)!
            let targetFrames = AVAudioFramePosition(Double(inputFile.length) / safeRate)

            while engine.manualRenderingSampleTime < targetFrames {
                let framesToRender = min(buffer.frameCapacity, AVAudioFrameCount(targetFrames - engine.manualRenderingSampleTime))
                let status = try engine.renderOffline(framesToRender, to: buffer)
                if status == .success {
                    try outputFile.write(from: buffer)
                } else {
                    break
                }
            }
            player.stop()
            engine.stop()
            return outWav
        }.value
    }

    static func split(url: URL, at seconds: Double) async throws -> [URL] {
        let dur = await duration(of: url)
        let splitPoint = max(0.1, min(dur - 0.1, seconds))
        let p1 = try await trim(url: url, start: 0, end: splitPoint, suffix: "part1")
        let p2 = try await trim(url: url, start: splitPoint, end: dur, suffix: "part2")
        return [p1, p2]
    }

    static func join(urls: [URL]) async throws -> URL {
        guard let first = urls.first else {
            throw NSError(domain: "RingoRing.Audio", code: 3, userInfo: [NSLocalizedDescriptionKey: "Не выбраны аудиофайлы"])
        }
        let comp = AVMutableComposition()
        let compA = comp.addMutableTrack(withMediaType: .audio, preferredTrackID: kCMPersistentTrackID_Invalid)
        var cursor = CMTime.zero
        for u in urls {
            let asset = AVURLAsset(url: u)
            let dur = try await asset.load(.duration)
            if let track = try await asset.loadTracks(withMediaType: .audio).first {
                try compA?.insertTimeRange(CMTimeRange(start: .zero, duration: dur), of: track, at: cursor)
                cursor = CMTimeAdd(cursor, dur)
            }
        }
        let out = SafeFileOutput.uniqueURL(near: first, suffix: "joined", newExtension: "m4a")
        guard let session = AVAssetExportSession(asset: comp, presetName: AVAssetExportPresetAppleM4A) else {
            throw NSError(domain: "RingoRing.Audio", code: 4, userInfo: [NSLocalizedDescriptionKey: "Склейка аудио недоступна"])
        }
        session.outputURL = out
        session.outputFileType = .m4a
        await session.export()
        if let err = session.error { throw err }
        return out
    }
}
