import AppKit
import AVFoundation
import CoreImage
import Foundation
import ImageIO
import UniformTypeIdentifiers

enum VideoResolution: String, CaseIterable, Identifiable {
    case original = "Оригинал"
    case p1080 = "1080p"
    case p720 = "720p"
    case p480 = "480p"

    var id: String { rawValue }

    var maxHeight: CGFloat? {
        switch self {
        case .original: return nil
        case .p1080: return 1080
        case .p720: return 720
        case .p480: return 480
        }
    }
}

enum VideoQualityPreset: String, CaseIterable, Identifiable {
    case high = "Высокое"
    case standard = "Стандарт"
    case small = "Компакт"

    var id: String { rawValue }

    var bitsPerPixelFactor: Double {
        switch self {
        case .high: return 0.14
        case .standard: return 0.08
        case .small: return 0.04
        }
    }
}

enum VideoOutputFormat: String, CaseIterable, Identifiable {
    case mp4 = "MP4"
    case mov = "MOV"
    case gif = "GIF"
    case m4a = "M4A (Аудио)"
    case wav = "WAV (Аудио)"

    var id: String { rawValue }
    var fileExtension: String {
        switch self {
        case .mp4: return "mp4"
        case .mov: return "mov"
        case .gif: return "gif"
        case .m4a: return "m4a"
        case .wav: return "wav"
        }
    }
}

struct VideoMetadata {
    let url: URL
    let width: Int
    let height: Int
    let duration: Double
    let fileSize: Int64
    let thumbnail: NSImage?

    var formattedDuration: String {
        let total = Int(max(0, duration))
        let m = total / 60
        let s = total % 60
        return String(format: "%d:%02d", m, s)
    }

    var resolutionLabel: String {
        "\(width) × \(height) · \(formattedDuration)"
    }
}

enum VideoProcessor {
    static func hasAudioTrack(url: URL) async -> Bool {
        let asset = AVURLAsset(url: url)
        let tracks = (try? await asset.loadTracks(withMediaType: .audio)) ?? []
        return !tracks.isEmpty
    }

    static func nominalFPS(url: URL) async -> Double {
        let asset = AVURLAsset(url: url)
        if let vTrack = try? await asset.loadTracks(withMediaType: .video).first,
           let fps = try? await vTrack.load(.nominalFrameRate),
           fps.isFinite && fps > 1 {
            return min(120.0, max(12.0, Double(fps)))
        }
        return 30.0
    }

    /// Builds a valid chained ffmpeg `atempo` filter string for any speed in 0.25...4.0.
    static func atempoFilterChain(for rate: Double) -> String {
        var remaining = max(0.25, min(4.0, rate))
        var stages: [String] = []
        while remaining > 2.0 + 1e-6 {
            stages.append("atempo=2.0")
            remaining /= 2.0
        }
        while remaining < 0.5 - 1e-6 {
            stages.append("atempo=0.5")
            remaining /= 0.5
        }
        stages.append(String(format: "atempo=%.4f", remaining))
        return stages.joined(separator: ",")
    }

    static func loadMetadata(url: URL) async -> VideoMetadata {
        let asset = AVURLAsset(url: url)
        let size = SafeFileOutput.fileSize(at: url)
        let dur = (try? await asset.load(.duration))?.seconds ?? 0
        var w = 1920
        var h = 1080
        if let track = try? await asset.loadTracks(withMediaType: .video).first {
            let nat = (try? await track.load(.naturalSize)) ?? CGSize(width: 1920, height: 1080)
            let tf = (try? await track.load(.preferredTransform)) ?? .identity
            let transformed = nat.applying(tf)
            w = max(1, Int(abs(transformed.width)))
            h = max(1, Int(abs(transformed.height)))
        }

        let thumb: NSImage? = await Task.detached(priority: .userInitiated) {
            let gen = AVAssetImageGenerator(asset: asset)
            gen.appliesPreferredTrackTransform = true
            gen.maximumSize = CGSize(width: 480, height: 270)
            if let cg = try? gen.copyCGImage(at: CMTime(seconds: min(1.0, max(0, dur * 0.1)), preferredTimescale: 600), actualTime: nil) {
                return NSImage(cgImage: cg, size: NSSize(width: cg.width, height: cg.height))
            }
            return nil
        }.value

        return VideoMetadata(url: url, width: w, height: h, duration: dur.isFinite ? dur : 0, fileSize: size, thumbnail: thumb)
    }

    static func estimateCompressedSize(
        meta: VideoMetadata,
        resolution: VideoResolution,
        quality: VideoQualityPreset,
        useHEVC: Bool,
        targetMB: Double?
    ) -> Int64 {
        if let mb = targetMB, mb > 0 {
            return Int64(mb * 1024 * 1024)
        }
        let targetH = min(Double(meta.height), Double(resolution.maxHeight ?? CGFloat(meta.height)))
        let scale = targetH / max(1.0, Double(meta.height))
        let targetW = Double(meta.width) * scale
        let hevcFactor = useHEVC ? 0.65 : 1.0
        let videoBitrate = targetW * targetH * 30.0 * quality.bitsPerPixelFactor * hevcFactor
        let audioBitrate = 128_000.0
        let totalBytes = ((videoBitrate + audioBitrate) / 8.0) * max(1.0, meta.duration)
        return min(meta.fileSize, max(50_000, Int64(totalBytes)))
    }

    static func compress(
        url: URL,
        resolution: VideoResolution,
        quality: VideoQualityPreset,
        useHEVC: Bool,
        targetMB: Double?
    ) async throws -> URL {
        let out = SafeFileOutput.uniqueURL(near: url, suffix: "compressed", newExtension: "mp4")
        let hasAudio = await hasAudioTrack(url: url)

        if let ffmpeg = SafeFileOutput.ffmpegPath() {
            let meta = await loadMetadata(url: url)
            let vf: String
            if let maxH = resolution.maxHeight, Int(maxH) < meta.height {
                vf = "scale=-2:\(Int(maxH)):flags=lanczos"
            } else {
                vf = "scale=trunc(iw/2)*2:trunc(ih/2)*2"
            }

            var args = ["-nostats", "-loglevel", "error", "-y", "-i", url.path, "-vf", vf, "-pix_fmt", "yuv420p"]

            if useHEVC {
                // -tag:v hvc1 is mandatory for Apple QuickTime Player / Finder / Safari compatibility!
                args += ["-c:v", "libx265", "-preset", "fast", "-tag:v", "hvc1", "-x265-params", "log-level=error"]
            } else {
                args += ["-c:v", "libx264", "-preset", "fast", "-profile:v", "high", "-level", "4.1", "-tag:v", "avc1"]
            }

            if let mb = targetMB, mb > 0, meta.duration > 0 {
                let audioReserve = hasAudio ? 128_000 : 0
                let targetBitsPerSec = max(150_000, Int((mb * 8.0 * 1024.0 * 1024.0) / meta.duration) - audioReserve)
                let maxRate = Int(Double(targetBitsPerSec) * 1.25)
                let bufSize = targetBitsPerSec * 2
                args += ["-b:v", "\(targetBitsPerSec)", "-maxrate", "\(maxRate)", "-bufsize", "\(bufSize)"]
            } else {
                let crf: String
                switch quality {
                case .high: crf = useHEVC ? "23" : "19"
                case .standard: crf = useHEVC ? "28" : "24"
                case .small: crf = useHEVC ? "33" : "29"
                }
                args += ["-crf", crf]
            }

            if hasAudio {
                args += ["-c:a", "aac", "-b:a", "128k"]
            } else {
                args += ["-an"]
            }

            args += ["-movflags", "+faststart", out.path]

            let res = await SafeFileOutput.runProcessAsync(executable: ffmpeg, arguments: args)
            if res.status == 0 && SafeFileOutput.fileSize(at: out) > 0 {
                return out
            }
            // Remove partial corrupt output before fallback
            try? FileManager.default.removeItem(at: out)
        }

        // Native AVAssetExportSession fallback
        let asset = AVURLAsset(url: url)
        let preset: String
        switch (resolution, useHEVC) {
        case (.p480, _): preset = AVAssetExportPreset640x480
        case (.p720, _): preset = AVAssetExportPreset1280x720
        case (.p1080, true): preset = AVAssetExportPresetHEVC1920x1080
        case (.p1080, false): preset = AVAssetExportPreset1920x1080
        case (.original, true): preset = AVAssetExportPresetHEVCHighestQuality
        case (.original, false): preset = quality == .small ? AVAssetExportPresetMediumQuality : AVAssetExportPresetHighestQuality
        }
        guard let session = AVAssetExportSession(asset: asset, presetName: preset) else {
            throw NSError(domain: "RingoRing.Video", code: 1, userInfo: [NSLocalizedDescriptionKey: "Не удалось создать сессию экспорта видео"])
        }
        session.outputURL = out
        session.outputFileType = .mp4
        session.shouldOptimizeForNetworkUse = true
        await session.export()
        if let err = session.error { throw err }
        return out
    }

    static func convert(url: URL, to format: VideoOutputFormat) async throws -> URL {
        switch format {
        case .gif:
            return try await videoToGIF(url: url, fps: 12, maxWidth: 480)
        case .m4a:
            return try await extractAudio(url: url, toWAV: false)
        case .wav:
            return try await extractAudio(url: url, toWAV: true)
        case .mp4, .mov:
            let out = SafeFileOutput.uniqueURL(near: url, suffix: "", newExtension: format.fileExtension)
            let ext = url.pathExtension.lowercased()
            let hasAudio = await hasAudioTrack(url: url)
            if ["mkv", "webm", "avi", "flv"].contains(ext), let ffmpeg = SafeFileOutput.ffmpegPath() {
                var args = [
                    "-nostats", "-loglevel", "error", "-y", "-i", url.path,
                    "-vf", "scale=trunc(iw/2)*2:trunc(ih/2)*2",
                    "-c:v", "libx264", "-preset", "fast", "-pix_fmt", "yuv420p", "-tag:v", "avc1"
                ]
                args += hasAudio ? ["-c:a", "aac", "-b:a", "192k"] : ["-an"]
                args += ["-movflags", "+faststart", out.path]
                let res = await SafeFileOutput.runProcessAsync(executable: ffmpeg, arguments: args)
                if res.status == 0 && SafeFileOutput.fileSize(at: out) > 0 { return out }
                try? FileManager.default.removeItem(at: out)
            }
            let asset = AVURLAsset(url: url)
            guard let session = AVAssetExportSession(asset: asset, presetName: AVAssetExportPresetHighestQuality) else {
                throw NSError(domain: "RingoRing.Video", code: 2, userInfo: [NSLocalizedDescriptionKey: "Экспорт видео недоступен"])
            }
            session.outputURL = out
            session.outputFileType = format == .mov ? .mov : .mp4
            session.shouldOptimizeForNetworkUse = true
            await session.export()
            if let err = session.error { throw err }
            return out
        }
    }

    static func videoToGIF(url: URL, fps: Int = 12, maxWidth: CGFloat = 480) async throws -> URL {
        let asset = AVURLAsset(url: url)
        let duration = min(15.0, (try? await asset.load(.duration))?.seconds ?? 5.0)
        let frameCount = max(2, Int(duration * Double(fps)))
        let out = SafeFileOutput.uniqueURL(near: url, suffix: "", newExtension: "gif")

        try await Task.detached(priority: .userInitiated) {
            let gen = AVAssetImageGenerator(asset: asset)
            gen.appliesPreferredTrackTransform = true
            gen.maximumSize = CGSize(width: maxWidth, height: maxWidth)
            gen.requestedTimeToleranceBefore = CMTime(seconds: 0.05, preferredTimescale: 600)
            gen.requestedTimeToleranceAfter = CMTime(seconds: 0.05, preferredTimescale: 600)

            guard let dest = CGImageDestinationCreateWithURL(out as CFURL, UTType.gif.identifier as CFString, frameCount, nil) else {
                throw NSError(domain: "RingoRing.Video", code: 3, userInfo: [NSLocalizedDescriptionKey: "Не удалось создать файл GIF"])
            }
            let fileProps = [kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFLoopCount: 0]] as CFDictionary
            CGImageDestinationSetProperties(dest, fileProps)

            let delay = 1.0 / Double(max(1, fps))
            let frameProps = [kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFDelayTime: delay]] as CFDictionary
            for i in 0..<frameCount {
                let t = CMTime(seconds: Double(i) * delay, preferredTimescale: 600)
                if let cg = try? gen.copyCGImage(at: t, actualTime: nil) {
                    CGImageDestinationAddImage(dest, cg, frameProps)
                }
            }
            guard CGImageDestinationFinalize(dest) else {
                throw NSError(domain: "RingoRing.Video", code: 4, userInfo: [NSLocalizedDescriptionKey: "Не удалось сохранить GIF"])
            }
        }.value

        return out
    }

    static func trim(url: URL, startSeconds: Double, endSeconds: Double, suffix: String = "trimmed") async throws -> URL {
        let asset = AVURLAsset(url: url)
        let out = SafeFileOutput.uniqueURL(near: url, suffix: suffix, newExtension: "mp4")
        guard let session = AVAssetExportSession(asset: asset, presetName: AVAssetExportPresetHighestQuality) else {
            throw NSError(domain: "RingoRing.Video", code: 5, userInfo: [NSLocalizedDescriptionKey: "Обрезка видео недоступна"])
        }
        session.outputURL = out
        session.outputFileType = .mp4
        session.shouldOptimizeForNetworkUse = true
        let start = CMTime(seconds: max(0, startSeconds), preferredTimescale: 600)
        let dur = CMTime(seconds: max(0.1, endSeconds - startSeconds), preferredTimescale: 600)
        session.timeRange = CMTimeRange(start: start, duration: dur)
        await session.export()
        if let err = session.error { throw err }
        return out
    }

    /// Changes video speed cleanly WITHOUT creating ≥120fps Apple Slo-Mo streams.
    static func changeSpeed(url: URL, rate: Double) async throws -> URL {
        let safeRate = max(0.25, min(4.0, rate))
        let hasAudio = await hasAudioTrack(url: url)
        let srcFPS = await nominalFPS(url: url)
        let targetFPS = min(60, max(24, Int(round(srcFPS))))

        let rateLabel = String(format: "%.2gx", safeRate)
        let out = SafeFileOutput.uniqueURL(near: url, suffix: rateLabel, newExtension: "mp4")

        if let ffmpeg = SafeFileOutput.ffmpegPath() {
            let ptsExpr = String(format: "setpts=PTS/%.4f,scale=trunc(iw/2)*2:trunc(ih/2)*2", safeRate)
            var args = ["-nostats", "-loglevel", "error", "-y", "-i", url.path]

            if hasAudio {
                let atempo = atempoFilterChain(for: safeRate)
                args += [
                    "-filter_complex", "[0:v]\(ptsExpr)[v];[0:a]\(atempo)[a]",
                    "-map", "[v]", "-map", "[a]",
                    "-c:a", "aac", "-b:a", "192k"
                ]
            } else {
                args += ["-vf", ptsExpr, "-an"]
            }

            args += [
                "-r", "\(targetFPS)",
                "-fps_mode", "cfr",
                "-c:v", "libx264", "-preset", "fast", "-crf", "19",
                "-pix_fmt", "yuv420p", "-tag:v", "avc1",
                "-movflags", "+faststart",
                out.path
            ]

            let res = await SafeFileOutput.runProcessAsync(executable: ffmpeg, arguments: args)
            if res.status == 0 && SafeFileOutput.fileSize(at: out) > 0 {
                return out
            }
            try? FileManager.default.removeItem(at: out)
        }

        // Native AVFoundation fallback with explicit 60fps-capped AVMutableVideoComposition (prevents Slo-Mo!)
        let asset = AVURLAsset(url: url)
        let comp = AVMutableComposition()
        let duration = try await asset.load(.duration)
        let fullRange = CMTimeRange(start: .zero, duration: duration)
        let scaledDur = CMTimeMultiplyByFloat64(duration, multiplier: 1.0 / safeRate)

        var videoComposition: AVMutableVideoComposition? = nil
        if let vTrack = try await asset.loadTracks(withMediaType: .video).first,
           let compV = comp.addMutableTrack(withMediaType: .video, preferredTrackID: kCMPersistentTrackID_Invalid) {
            try compV.insertTimeRange(fullRange, of: vTrack, at: .zero)
            let prefTransform = try await vTrack.load(.preferredTransform)
            let natSize = try await vTrack.load(.naturalSize)
            compV.preferredTransform = prefTransform
            compV.scaleTimeRange(fullRange, toDuration: scaledDur)

            let transformed = natSize.applying(prefTransform)
            let renderSize = CGSize(width: max(2, abs(transformed.width)), height: max(2, abs(transformed.height)))

            let vComp = AVMutableVideoComposition()
            vComp.frameDuration = CMTime(value: 1, timescale: CMTimeScale(targetFPS))
            vComp.renderSize = renderSize
            let instr = AVMutableVideoCompositionInstruction()
            instr.timeRange = CMTimeRange(start: .zero, duration: scaledDur)
            let layerInstr = AVMutableVideoCompositionLayerInstruction(assetTrack: compV)
            layerInstr.setTransform(prefTransform, at: .zero)
            instr.layerInstructions = [layerInstr]
            vComp.instructions = [instr]
            videoComposition = vComp
        }
        if let aTrack = try await asset.loadTracks(withMediaType: .audio).first,
           let compA = comp.addMutableTrack(withMediaType: .audio, preferredTrackID: kCMPersistentTrackID_Invalid) {
            try compA.insertTimeRange(fullRange, of: aTrack, at: .zero)
            compA.scaleTimeRange(fullRange, toDuration: scaledDur)
        }

        guard let session = AVAssetExportSession(asset: comp, presetName: AVAssetExportPresetHighestQuality) else {
            throw NSError(domain: "RingoRing.Video", code: 6, userInfo: [NSLocalizedDescriptionKey: "Изменение скорости недоступно"])
        }
        session.outputURL = out
        session.outputFileType = .mp4
        session.shouldOptimizeForNetworkUse = true
        session.videoComposition = videoComposition
        await session.export()
        if let err = session.error { throw err }
        return out
    }

    static func crop(url: URL, normalizedRect: CGRect) async throws -> URL {
        let meta = await loadMetadata(url: url)
        let hasAudio = await hasAudioTrack(url: url)
        let out = SafeFileOutput.uniqueURL(near: url, suffix: "cropped", newExtension: "mp4")
        if let ffmpeg = SafeFileOutput.ffmpegPath() {
            let cx = max(0, min(meta.width - 16, Int(CGFloat(meta.width) * normalizedRect.minX) & ~1))
            let cy = max(0, min(meta.height - 16, Int(CGFloat(meta.height) * normalizedRect.minY) & ~1))
            let maxW = max(16, (meta.width - cx) & ~1)
            let maxH = max(16, (meta.height - cy) & ~1)
            let cw = max(16, min(maxW, Int(CGFloat(meta.width) * normalizedRect.width) & ~1))
            let ch = max(16, min(maxH, Int(CGFloat(meta.height) * normalizedRect.height) & ~1))

            var args = [
                "-nostats", "-loglevel", "error", "-y", "-i", url.path,
                "-vf", "crop=\(cw):\(ch):\(cx):\(cy)",
                "-c:v", "libx264", "-preset", "fast", "-crf", "19",
                "-pix_fmt", "yuv420p", "-tag:v", "avc1"
            ]
            args += hasAudio ? ["-c:a", "copy"] : ["-an"]
            args += ["-movflags", "+faststart", out.path]

            let res = await SafeFileOutput.runProcessAsync(executable: ffmpeg, arguments: args)
            if res.status == 0 && SafeFileOutput.fileSize(at: out) > 0 { return out }
            try? FileManager.default.removeItem(at: out)
            throw NSError(domain: "RingoRing.Video", code: 7, userInfo: [NSLocalizedDescriptionKey: res.stderr.isEmpty ? "Не удалось кадрировать видео" : res.stderr])
        }
        throw NSError(domain: "RingoRing.Video", code: 7, userInfo: [NSLocalizedDescriptionKey: "Для кадрирования видео требуется ffmpeg"])
    }

    static func split(url: URL, atSeconds splitPoint: Double) async throws -> [URL] {
        let meta = await loadMetadata(url: url)
        let clampedSplit = max(0.1, min(meta.duration - 0.1, splitPoint))
        let p1 = try await trim(url: url, startSeconds: 0, endSeconds: clampedSplit, suffix: "part1")
        let p2 = try await trim(url: url, startSeconds: clampedSplit, endSeconds: meta.duration, suffix: "part2")
        return [p1, p2]
    }

    static func join(urls: [URL]) async throws -> URL {
        guard let first = urls.first else {
            throw NSError(domain: "RingoRing.Video", code: 8, userInfo: [NSLocalizedDescriptionKey: "Не выбраны видеоклипы"])
        }
        let comp = AVMutableComposition()
        let compV = comp.addMutableTrack(withMediaType: .video, preferredTrackID: kCMPersistentTrackID_Invalid)
        // Lazily create compA ONLY if at least one clip has an audio track (empty audio track fails export!)
        var compA: AVMutableCompositionTrack? = nil
        var appliedTransform = false
        var cursor = CMTime.zero

        for u in urls {
            let asset = AVURLAsset(url: u)
            let dur = try await asset.load(.duration)
            let range = CMTimeRange(start: .zero, duration: dur)
            if let v = try await asset.loadTracks(withMediaType: .video).first {
                try compV?.insertTimeRange(range, of: v, at: cursor)
                if !appliedTransform {
                    compV?.preferredTransform = try await v.load(.preferredTransform)
                    appliedTransform = true
                }
            }
            if let a = try await asset.loadTracks(withMediaType: .audio).first {
                if compA == nil {
                    compA = comp.addMutableTrack(withMediaType: .audio, preferredTrackID: kCMPersistentTrackID_Invalid)
                }
                try compA?.insertTimeRange(range, of: a, at: cursor)
            }
            cursor = CMTimeAdd(cursor, dur)
        }

        let out = SafeFileOutput.uniqueURL(near: first, suffix: "joined", newExtension: "mp4")
        guard let session = AVAssetExportSession(asset: comp, presetName: AVAssetExportPresetHighestQuality) else {
            throw NSError(domain: "RingoRing.Video", code: 9, userInfo: [NSLocalizedDescriptionKey: "Склейка видео недоступна"])
        }
        session.outputURL = out
        session.outputFileType = .mp4
        session.shouldOptimizeForNetworkUse = true
        await session.export()
        if let err = session.error { throw err }
        return out
    }

    static func saveFrame(url: URL, at seconds: Double) async throws -> URL {
        let asset = AVURLAsset(url: url)
        let out = SafeFileOutput.uniqueURL(near: url, suffix: "frame", newExtension: "png")
        try await Task.detached(priority: .userInitiated) {
            let gen = AVAssetImageGenerator(asset: asset)
            gen.appliesPreferredTrackTransform = true
            let cg = try gen.copyCGImage(at: CMTime(seconds: max(0, seconds), preferredTimescale: 600), actualTime: nil)
            guard let data = ImageProcessor.encode(cg, format: .png) else {
                throw NSError(domain: "RingoRing.Video", code: 10, userInfo: [NSLocalizedDescriptionKey: "Не удалось сохранить кадр"])
            }
            try data.write(to: out)
        }.value
        return out
    }

    static func removeSound(url: URL) async throws -> URL {
        let asset = AVURLAsset(url: url)
        let comp = AVMutableComposition()
        let dur = try await asset.load(.duration)
        if let v = try await asset.loadTracks(withMediaType: .video).first,
           let compV = comp.addMutableTrack(withMediaType: .video, preferredTrackID: kCMPersistentTrackID_Invalid) {
            try compV.insertTimeRange(CMTimeRange(start: .zero, duration: dur), of: v, at: .zero)
            compV.preferredTransform = try await v.load(.preferredTransform)
        }
        let out = SafeFileOutput.uniqueURL(near: url, suffix: "muted", newExtension: "mp4")
        guard let session = AVAssetExportSession(asset: comp, presetName: AVAssetExportPresetHighestQuality) else {
            throw NSError(domain: "RingoRing.Video", code: 11, userInfo: [NSLocalizedDescriptionKey: "Удаление звука недоступно"])
        }
        session.outputURL = out
        session.outputFileType = .mp4
        session.shouldOptimizeForNetworkUse = true
        await session.export()
        if let err = session.error { throw err }
        return out
    }

    static func extractAudio(url: URL, toWAV: Bool) async throws -> URL {
        guard await hasAudioTrack(url: url) else {
            throw NSError(domain: "RingoRing.Video", code: 12, userInfo: [NSLocalizedDescriptionKey: "В этом видео нет звуковой дорожки"])
        }
        let ext = toWAV ? "wav" : "m4a"
        let out = SafeFileOutput.uniqueURL(near: url, suffix: "audio", newExtension: ext)
        if toWAV, let ffmpeg = SafeFileOutput.ffmpegPath() {
            let res = await SafeFileOutput.runProcessAsync(
                executable: ffmpeg,
                arguments: ["-nostats", "-loglevel", "error", "-y", "-i", url.path, "-vn", "-acodec", "pcm_s16le", out.path]
            )
            if res.status == 0 && SafeFileOutput.fileSize(at: out) > 0 { return out }
            try? FileManager.default.removeItem(at: out)
        }
        let asset = AVURLAsset(url: url)
        guard let session = AVAssetExportSession(asset: asset, presetName: AVAssetExportPresetAppleM4A) else {
            throw NSError(domain: "RingoRing.Video", code: 12, userInfo: [NSLocalizedDescriptionKey: "Извлечение аудио недоступно"])
        }
        session.outputURL = out
        session.outputFileType = .m4a
        await session.export()
        if let err = session.error { throw err }
        return out
    }
}
