import AppKit
import AVFoundation
import CoreGraphics
import PDFKit
import XCTest
@testable import LumaRing

final class LumaRingCoreTests: XCTestCase {
    private var tempDir: URL!

    override func setUp() {
        super.setUp()
        tempDir = FileManager.default.temporaryDirectory.appendingPathComponent("LumaRingTests_\(UUID().uuidString)", isDirectory: true)
        try? FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
    }

    override func tearDown() {
        try? FileManager.default.removeItem(at: tempDir)
        super.tearDown()
    }

    // 1. Ring Angle Math (12 o'clock divider & dead zone)
    func testRingAngleMath() {
        let center = CGPoint(x: 150, y: 150)
        // Center dead zone -> nil
        XCTAssertNil(RingAngleMath.sectorIndex(point: CGPoint(x: 155, y: 145), center: center, count: 8, deadZoneRadius: 42))

        // Slightly right of 12 o'clock (22.5°) -> sector 0
        let s0 = RingAngleMath.iconPosition(index: 0, count: 8, radius: 90, center: center)
        XCTAssertEqual(RingAngleMath.sectorIndex(point: s0, center: center, count: 8, deadZoneRadius: 42), 0)

        // Check all 8 sectors round-trip
        for i in 0..<8 {
            let pt = RingAngleMath.iconPosition(index: i, count: 8, radius: 90, center: center)
            XCTAssertEqual(RingAngleMath.sectorIndex(point: pt, center: center, count: 8, deadZoneRadius: 42), i)
        }
    }

    func testRingHysteresisAndShortestUnwrappedAngle() {
        let center = CGPoint(x: 150, y: 150)
        // Starting from nil: dist=40 is still inside exit threshold (46)
        XCTAssertNil(RingAngleMath.sectorIndexWithHysteresis(point: CGPoint(x: 150, y: 110), center: center, count: 8, currentIndex: nil))
        // When already hovering sector 0: dist=40 stays in sector 0 (above innerDeadEnter=36)
        XCTAssertEqual(RingAngleMath.sectorIndexWithHysteresis(point: CGPoint(x: 165, y: 112), center: center, count: 8, currentIndex: 0), 0)
        // Deep inside center (dist=20 < 36) -> returns nil
        XCTAssertNil(RingAngleMath.sectorIndexWithHysteresis(point: CGPoint(x: 150, y: 130), center: center, count: 8, currentIndex: 0))

        // Shortest angle unwrap across +/- pi: from +170° to -170° should move +20°, not -340°
        let a1 = 170.0 * .pi / 180.0
        let a2 = -170.0 * .pi / 180.0
        let unwrapped = RingAngleMath.shortestUnwrappedAngle(from: a1, to: a2)
        XCTAssertEqual(unwrapped - a1, 20.0 * .pi / 180.0, accuracy: 0.0001)
    }

    // 2. File Classifier
    func testFileClassifier() {
        XCTAssertEqual(FileClassifier.classify(urls: []), .starter)
        XCTAssertEqual(FileClassifier.classify(urls: [URL(fileURLWithPath: "/tmp/photo.heic")]), .images)
        XCTAssertEqual(FileClassifier.classify(urls: [URL(fileURLWithPath: "/tmp/clip.mov")]), .video)
        XCTAssertEqual(FileClassifier.classify(urls: [URL(fileURLWithPath: "/tmp/voice.m4a")]), .audio)
        XCTAssertEqual(FileClassifier.classify(urls: [URL(fileURLWithPath: "/tmp/doc.pdf")]), .pdf)
        XCTAssertEqual(FileClassifier.classify(urls: [URL(fileURLWithPath: "/tmp/notes.docx")]), .files)
        XCTAssertEqual(FileClassifier.classify(urls: [URL(fileURLWithPath: "/Applications/Safari.app")]), .files)
        XCTAssertTrue(FileClassifier.isAppBundle(URL(fileURLWithPath: "/Applications/Safari.app")))
    }

    // 3. Image Processor: Convert, Shrink-to-Size, Resize, Crop, Collage, Images-to-PDF
    func testImageProcessorWorkflows() throws {
        let imgURL = try createSamplePNG(named: "sample.png", width: 800, height: 600)

        // Convert to JPG
        let jpgOutputs = try ImageProcessor.convert(urls: [imgURL], to: .jpg, quality: 0.85)
        XCTAssertEqual(jpgOutputs.count, 1)
        XCTAssertTrue(FileManager.default.fileExists(atPath: jpgOutputs[0].path))

        // Shrink to Size (< 40 KB)
        let shrunk = ImageProcessor.shrinkToTargetSize(url: imgURL, targetBytes: 40_000, format: .jpg)
        XCTAssertNotNil(shrunk)
        XCTAssertLessThanOrEqual(shrunk?.data.count ?? Int.max, 40_000)

        // Resize & Crop
        let cg = try XCTUnwrap(ImageProcessor.loadCGImage(from: imgURL))
        let resized = try XCTUnwrap(ImageProcessor.resizeCGImage(cg, width: 320, height: 240))
        XCTAssertEqual(resized.width, 320)
        XCTAssertEqual(resized.height, 240)

        let cropped = try XCTUnwrap(ImageProcessor.crop(cg, normalizedRect: CGRect(x: 0.25, y: 0.25, width: 0.5, height: 0.5), rotationDegrees: 0, flipH: false, flipV: false))
        XCTAssertEqual(cropped.width, 400)
        XCTAssertEqual(cropped.height, 300)

        // Collage & Images to PDF
        let img2 = try createSamplePNG(named: "sample2.png", width: 400, height: 400)
        let collage = ImageProcessor.createCollage(urls: [imgURL, img2], layout: .horizontal)
        XCTAssertNotNil(collage)

        let pdfOut = try ImageProcessor.imagesToPDF(urls: [imgURL, img2])
        XCTAssertEqual(PDFDocument(url: pdfOut)?.pageCount, 2)
    }

    // 4. Share Safely Luhn & Redaction Render
    func testShareSafelyLuhnAndRender() throws {
        XCTAssertTrue(ShareSafelyEngine.passesLuhn("4532015112830366"))
        XCTAssertFalse(ShareSafelyEngine.passesLuhn("4532015112830367"))

        let imgURL = try createSamplePNG(named: "chat.png", width: 400, height: 300)
        let cg = try XCTUnwrap(ImageProcessor.loadCGImage(from: imgURL))
        let det = SensitiveDetection(kind: .card, normalizedRect: CGRect(x: 0.1, y: 0.4, width: 0.6, height: 0.12), label: "4532 0151 1283 0366")
        let rendered = ShareSafelyEngine.renderSafeImage(source: cg, detections: [det], style: .blackBar)
        XCTAssertNotNil(rendered)
    }

    // 5. PDF Processor: Merge, Split, Compress, Password, Page Numbers, Pages to Images
    func testPDFProcessorWorkflows() throws {
        let p1 = try createSamplePDF(named: "a.pdf", text: "Hello Luma Ring Page One")
        let p2 = try createSamplePDF(named: "b.pdf", text: "Second Page Document")

        // Merge
        let merged = tempDir.appendingPathComponent("merged.pdf")
        try PDFProcessor.merge(urls: [p1, p2], output: merged)
        XCTAssertEqual(PDFDocument(url: merged)?.pageCount, 2)

        // Copy all text
        let (text, count) = PDFProcessor.copyAllText(url: merged)
        XCTAssertGreaterThan(count, 10)
        XCTAssertTrue(text.contains("Hello Luma Ring"))

        // Split
        let splitOuts = try PDFProcessor.split(url: merged, pageIndices: [0], separateFiles: true)
        XCTAssertEqual(splitOuts.count, 1)
        XCTAssertEqual(PDFDocument(url: splitOuts[0])?.pageCount, 1)

        // Compress
        let compressed = tempDir.appendingPathComponent("compressed.pdf")
        try PDFProcessor.compress(url: merged, preset: .medium, output: compressed)
        XCTAssertEqual(PDFDocument(url: compressed)?.pageCount, 2)

        // Password Lock & Unlock
        let locked = tempDir.appendingPathComponent("locked.pdf")
        try PDFProcessor.addPassword(url: p1, password: "secret123", output: locked)
        let lockedDoc = try XCTUnwrap(PDFDocument(url: locked))
        XCTAssertTrue(lockedDoc.isLocked)

        let unlocked = tempDir.appendingPathComponent("unlocked.pdf")
        try PDFProcessor.removePassword(url: locked, password: "secret123", output: unlocked)
        XCTAssertFalse(try XCTUnwrap(PDFDocument(url: unlocked)).isLocked)

        // Page Numbers & Pages to Images
        let numbered = tempDir.appendingPathComponent("numbered.pdf")
        try PDFProcessor.addPageNumbers(url: merged, position: .bottomCenter, format: .ofTotal, output: numbered)
        XCTAssertEqual(PDFDocument(url: numbered)?.pageCount, 2)

        let images = try PDFProcessor.pagesToImages(url: merged, format: .png, dpi: 72)
        XCTAssertEqual(images.count, 2)
    }

    // 6. Organize Folder + Undo round-trip
    func testOrganizeFolderAndUndo() throws {
        let messyDir = tempDir.appendingPathComponent("MessyDownloads", isDirectory: true)
        try FileManager.default.createDirectory(at: messyDir, withIntermediateDirectories: true)

        let f1 = messyDir.appendingPathComponent("photo.jpg")
        let f2 = messyDir.appendingPathComponent("report.pdf")
        let f3 = messyDir.appendingPathComponent("archive.zip")
        try Data("img".utf8).write(to: f1)
        try Data("pdf".utf8).write(to: f2)
        try Data("zip".utf8).write(to: f3)

        let plan = FileOperations.planOrganizeFolder(messyDir)
        XCTAssertEqual(plan.totalFiles, 3)
        XCTAssertEqual(plan.groups.count, 3)

        let undo = try FileOperations.executeOrganize(plan)
        XCTAssertFalse(FileManager.default.fileExists(atPath: f1.path))
        XCTAssertTrue(FileManager.default.fileExists(atPath: messyDir.appendingPathComponent("Images/photo.jpg").path))
        XCTAssertTrue(FileManager.default.fileExists(atPath: messyDir.appendingPathComponent("Documents/report.pdf").path))

        // Undo must put every file back and remove empty created subfolders
        try undo.performUndo()
        XCTAssertTrue(FileManager.default.fileExists(atPath: f1.path))
        XCTAssertTrue(FileManager.default.fileExists(atPath: f2.path))
        XCTAssertTrue(FileManager.default.fileExists(atPath: f3.path))
        XCTAssertFalse(FileManager.default.fileExists(atPath: messyDir.appendingPathComponent("Images").path))
    }

    // 7. App Uninstaller Bundle Scanner
    func testAppUninstallerBundleScan() throws {
        let fakeApp = tempDir.appendingPathComponent("TestUtility.app", isDirectory: true)
        let contents = fakeApp.appendingPathComponent("Contents", isDirectory: true)
        try FileManager.default.createDirectory(at: contents, withIntermediateDirectories: true)
        let plist: NSDictionary = [
            "CFBundleIdentifier": "com.example.testutility.nonexistent",
            "CFBundleName": "TestUtility"
        ]
        plist.write(to: contents.appendingPathComponent("Info.plist"), atomically: true)

        let plan = FileOperations.scanAppLeftovers(appURL: fakeApp)
        XCTAssertEqual(plan.appName, "TestUtility")
        XCTAssertEqual(plan.bundleID, "com.example.testutility.nonexistent")
    }

    // 8. Clipboard Manager filtering, starring & Paste Queue
    @MainActor
    func testClipboardManager() {
        let clipDir = tempDir.appendingPathComponent("clip_store", isDirectory: true)
        let mgr = ClipboardManager(customDirectory: clipDir)

        let item1 = ClipboardItem(kind: .text, title: "Hello world", textContent: "Hello world", sourceAppName: "Notes")
        let item2 = ClipboardItem(kind: .link, title: "https://lumaring.app", textContent: "https://lumaring.app", sourceAppName: "Safari", isStarred: true)
        mgr.addItem(item1)
        mgr.addItem(item2)

        XCTAssertEqual(mgr.filteredItems(tab: .all, query: "").count, 2)
        XCTAssertEqual(mgr.filteredItems(tab: .links, query: "").count, 1)
        XCTAssertEqual(mgr.filteredItems(tab: .starred, query: "").count, 1)
        XCTAssertEqual(mgr.filteredItems(tab: .all, query: "luma").count, 1)

        mgr.toggleQueue(item1)
        mgr.toggleQueue(item2)
        XCTAssertEqual(mgr.pasteQueue, [item1.id, item2.id])
    }

    // 9. Fast Non-Blocking Summary for Directories + Async Size
    func testFastSummaryNoBlockingDirectoryWalk() async throws {
        let folder = tempDir.appendingPathComponent("BigFolder", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let payload = Data(repeating: 0x41, count: 16_384)
        try payload.write(to: folder.appendingPathComponent("a.bin"))
        try payload.write(to: folder.appendingPathComponent("b.bin"))

        let t0 = Date()
        let summary = SafeFileOutput.fastSummaryForFiles([folder])
        let elapsedMs = Date().timeIntervalSince(t0) * 1000.0
        XCTAssertEqual(summary.title, "BigFolder")
        XCTAssertEqual(summary.subtitle, "Папка")
        XCTAssertTrue(summary.needsAsyncSize)
        XCTAssertLessThan(elapsedMs, 25.0)

        let computed = await SafeFileOutput.computeTotalSizeAsync([folder])
        XCTAssertEqual(computed, 32_768)
    }

    // 10. Real-File Video Compress (HEVC hvc1 & H.264 avc1 QuickTime Playability)
    func testVideoCompressHEVCAndH264QuickTimeCompatible() async throws {
        // Test silent 60fps video (like a macOS screen recording)
        if let silentClip = makeSyntheticTestVideo(named: "silent_60fps.mp4", durationSec: 3, fps: 60, withAudio: false) {
            try await verifyCompressPair(on: silentClip, label: "silent60fps")
        }
        // Test 60fps video WITH audio track
        if let audioClip = makeSyntheticTestVideo(named: "av_60fps.mp4", durationSec: 3, fps: 60, withAudio: true) {
            try await verifyCompressPair(on: audioClip, label: "withAudio60fps")
        }
    }

    private func verifyCompressPair(on input: URL, label: String) async throws {
        let origSize = SafeFileOutput.fileSize(at: input)

        // HEVC (default) -> MUST have tag `hvc1`, `yuv420p`, and AVURLAsset.isPlayable == true!
        let hevcOut = try await VideoProcessor.compress(url: input, resolution: .p720, quality: .standard, useHEVC: true, targetMB: nil)
        let hevcAsset = AVURLAsset(url: hevcOut)
        let hevcPlayable = try await hevcAsset.load(.isPlayable)
        let hevcTracks = try await hevcAsset.loadTracks(withMediaType: .video)
        XCTAssertTrue(hevcPlayable, "\(label) HEVC output must be QuickTime/AVFoundation playable")
        XCTAssertFalse(hevcTracks.isEmpty, "\(label) HEVC output must contain video track")
        let hevcSize = SafeFileOutput.fileSize(at: hevcOut)
        XCTAssertGreaterThan(hevcSize, 1_000)
        XCTAssertLessThan(hevcSize, origSize, "\(label) HEVC compressed size should be smaller than original")

        if let probe = ffprobeStreamInfo(hevcOut) {
            print("[REAL_TEST] \(label) HEVC: orig=\(origSize)B -> out=\(hevcSize)B, tag=\(probe.tag), pix_fmt=\(probe.pixFmt), playable=\(hevcPlayable)")
            XCTAssertEqual(probe.tag, "hvc1", "HEVC MP4 MUST use hvc1 tag for QuickTime Player!")
            XCTAssertEqual(probe.pixFmt, "yuv420p")
        }

        // H.264 -> MUST have tag `avc1`, `yuv420p`, and AVURLAsset.isPlayable == true!
        let h264Out = try await VideoProcessor.compress(url: input, resolution: .p720, quality: .standard, useHEVC: false, targetMB: nil)
        let h264Asset = AVURLAsset(url: h264Out)
        let h264Playable = try await h264Asset.load(.isPlayable)
        XCTAssertTrue(h264Playable, "\(label) H.264 output must be playable")
        let h264Size = SafeFileOutput.fileSize(at: h264Out)
        XCTAssertGreaterThan(h264Size, 1_000)

        if let probe = ffprobeStreamInfo(h264Out) {
            print("[REAL_TEST] \(label) H264: orig=\(origSize)B -> out=\(h264Size)B, tag=\(probe.tag), pix_fmt=\(probe.pixFmt), playable=\(h264Playable)")
            XCTAssertEqual(probe.tag, "avc1")
            XCTAssertEqual(probe.pixFmt, "yuv420p")
        }
    }

    // 11. Real-File Video Speed 2x / 4x / 0.5x — NEVER produces >= 120fps Apple Slo-Mo!
    func testVideoSpeed2xNoAppleSloMo() async throws {
        // Unit check atempo chains
        XCTAssertEqual(VideoProcessor.atempoFilterChain(for: 2.0), "atempo=2.0000")
        XCTAssertEqual(VideoProcessor.atempoFilterChain(for: 4.0), "atempo=2.0,atempo=2.0000")
        XCTAssertEqual(VideoProcessor.atempoFilterChain(for: 0.25), "atempo=0.5,atempo=0.5000")
        XCTAssertEqual(VideoProcessor.atempoFilterChain(for: 1.5), "atempo=1.5000")

        // Test 1: 60fps audio-less screen recording at 2.0x and 4.0x
        if let local6s = makeSyntheticTestVideo(named: "spd_sample6s.mp4", durationSec: 4, fps: 60, withAudio: false) {
            let origDur = try await AVURLAsset(url: local6s).load(.duration).seconds

            let out2x = try await VideoProcessor.changeSpeed(url: local6s, rate: 2.0)
            let asset2x = AVURLAsset(url: out2x)
            let playable2x = try await asset2x.load(.isPlayable)
            let dur2x = try await asset2x.load(.duration).seconds
            let fps2x = await VideoProcessor.nominalFPS(url: out2x)
            XCTAssertTrue(playable2x)
            XCTAssertEqual(dur2x, origDur / 2.0, accuracy: 0.35)
            XCTAssertLessThanOrEqual(fps2x, 60.5, "2x sped-up 60fps video must NEVER exceed 60fps (otherwise macOS treats it as Apple Slo-Mo!)")

            let out4x = try await VideoProcessor.changeSpeed(url: local6s, rate: 4.0)
            let dur4x = try await AVURLAsset(url: out4x).load(.duration).seconds
            let fps4x = await VideoProcessor.nominalFPS(url: out4x)
            XCTAssertEqual(dur4x, origDur / 4.0, accuracy: 0.35)
            XCTAssertLessThanOrEqual(fps4x, 60.5)
        }

        // Test 2: 60fps video WITH audio at 2.0x and 0.5x
        if let local4s = makeSyntheticTestVideo(named: "spda_sample4s.mp4", durationSec: 4, fps: 60, withAudio: true) {
            let origDur = try await AVURLAsset(url: local4s).load(.duration).seconds

            let out2x = try await VideoProcessor.changeSpeed(url: local4s, rate: 2.0)
            let asset2x = AVURLAsset(url: out2x)
            let playable = try await asset2x.load(.isPlayable)
            let dur2x = try await asset2x.load(.duration).seconds
            let fps2x = await VideoProcessor.nominalFPS(url: out2x)
            let hasAudio = await VideoProcessor.hasAudioTrack(url: out2x)
            XCTAssertTrue(playable)
            XCTAssertTrue(hasAudio)
            XCTAssertEqual(dur2x, origDur / 2.0, accuracy: 0.35)
            XCTAssertLessThanOrEqual(fps2x, 60.5)

            let outHalf = try await VideoProcessor.changeSpeed(url: local4s, rate: 0.5)
            let durHalf = try await AVURLAsset(url: outHalf).load(.duration).seconds
            XCTAssertEqual(durHalf, origDur * 2.0, accuracy: 0.45)
        }
    }

    // 12. Real-File Video Trim, Split, Join (no-audio!), Crop, GIF, Frame, RemoveSound, ExtractAudio
    func testVideoTrimSplitJoinCropExtractAudio() async throws {
        if let local = makeSyntheticTestVideo(named: "ops_noaudio.mp4", durationSec: 3, fps: 30, withAudio: false) {

            // Split into 2 parts
            let parts = try await VideoProcessor.split(url: local, atSeconds: 1.5)
            XCTAssertEqual(parts.count, 2)
            let p0Playable = try await AVURLAsset(url: parts[0]).load(.isPlayable)
            let p1Playable = try await AVURLAsset(url: parts[1]).load(.isPlayable)
            XCTAssertTrue(p0Playable)
            XCTAssertTrue(p1Playable)

            // Join 2 audio-less parts (previously failed due to empty compA track!)
            let joined = try await VideoProcessor.join(urls: parts)
            let joinedPlayable = try await AVURLAsset(url: joined).load(.isPlayable)
            XCTAssertTrue(joinedPlayable)

            // Crop audio-less video
            let cropped = try await VideoProcessor.crop(url: local, normalizedRect: CGRect(x: 0.1, y: 0.1, width: 0.6, height: 0.6))
            let croppedPlayable = try await AVURLAsset(url: cropped).load(.isPlayable)
            XCTAssertTrue(croppedPlayable)

            // Save Frame & Video to GIF
            let frame = try await VideoProcessor.saveFrame(url: local, at: 0.5)
            XCTAssertGreaterThan(SafeFileOutput.fileSize(at: frame), 1_000)
            let gif = try await VideoProcessor.videoToGIF(url: local, fps: 8, maxWidth: 240)
            XCTAssertGreaterThan(SafeFileOutput.fileSize(at: gif), 1_000)

            // ExtractAudio on audio-less video must throw clear error, not crash
            do {
                _ = try await VideoProcessor.extractAudio(url: local, toWAV: false)
                XCTFail("Expected error when extracting audio from silent video")
            } catch {
                XCTAssertTrue(error.localizedDescription.contains("звуковой дорожки"))
            }
        }

        // ExtractAudio & RemoveSound on video WITH audio
        if let local = makeSyntheticTestVideo(named: "ops_withaudio.mp4", durationSec: 2, fps: 30, withAudio: true) {
            let m4a = try await VideoProcessor.extractAudio(url: local, toWAV: false)
            let m4aPlayable = try await AVURLAsset(url: m4a).load(.isPlayable)
            XCTAssertTrue(m4aPlayable)

            let muted = try await VideoProcessor.removeSound(url: local)
            let mutedHasAudio = await VideoProcessor.hasAudioTrack(url: muted)
            let mutedPlayable = try await AVURLAsset(url: muted).load(.isPlayable)
            XCTAssertFalse(mutedHasAudio)
            XCTAssertTrue(mutedPlayable)
        }
    }

    // 13. Real-File Audio Processor Workflows
    func testAudioProcessorRealFile() async throws {
        guard let sample = makeSyntheticTestAudio(named: "audio_sample.m4a", durationSec: 4) else { return }

        let wav = try await AudioProcessor.convert(url: sample, to: .wav)
        XCTAssertGreaterThan(SafeFileOutput.fileSize(at: wav), 10_000)

        let flac = try await AudioProcessor.convert(url: sample, to: .flac)
        XCTAssertGreaterThan(SafeFileOutput.fileSize(at: flac), 5_000)

        let compressed = try await AudioProcessor.compress(url: sample, bitrateKbps: 96)
        let compPlayable = try await AVURLAsset(url: compressed).load(.isPlayable)
        XCTAssertTrue(compPlayable)

        let fast = try await AudioProcessor.changeSpeed(url: sample, rate: 1.5)
        let fastDur = await AudioProcessor.duration(of: fast)
        XCTAssertEqual(fastDur, 4.0 / 1.5, accuracy: 0.35)

        let parts = try await AudioProcessor.split(url: sample, at: 2.0)
        XCTAssertEqual(parts.count, 2)
        let joined = try await AudioProcessor.join(urls: parts)
        let joinedDur = await AudioProcessor.duration(of: joined)
        XCTAssertEqual(joinedDur, 4.0, accuracy: 0.4)

        let wave = await AudioProcessor.extractWaveform(url: sample, sampleCount: 32)
        XCTAssertEqual(wave.count, 32)
    }

    private func makeSyntheticTestVideo(named: String, durationSec: Int, fps: Int, withAudio: Bool) -> URL? {
        guard let ffmpeg = SafeFileOutput.ffmpegPath() else { return nil }
        let out = tempDir.appendingPathComponent(named)
        var args = [
            "-nostats", "-loglevel", "error", "-y",
            "-f", "lavfi", "-i", "testsrc2=size=1280x720:rate=\(fps):duration=\(durationSec)"
        ]
        if withAudio {
            args += ["-f", "lavfi", "-i", "sine=frequency=440:duration=\(durationSec)"]
        }
        args += ["-c:v", "libx264", "-preset", "ultrafast", "-crf", "16", "-pix_fmt", "yuv420p", "-tag:v", "avc1"]
        args += withAudio ? ["-c:a", "aac", "-b:a", "128k"] : ["-an"]
        args += ["-movflags", "+faststart", out.path]
        let res = SafeFileOutput.runProcess(executable: ffmpeg, arguments: args)
        return (res.status == 0 && SafeFileOutput.fileSize(at: out) > 0) ? out : nil
    }

    private func makeSyntheticTestAudio(named: String, durationSec: Int) -> URL? {
        guard let ffmpeg = SafeFileOutput.ffmpegPath() else { return nil }
        let out = tempDir.appendingPathComponent(named)
        let res = SafeFileOutput.runProcess(
            executable: ffmpeg,
            arguments: [
                "-nostats", "-loglevel", "error", "-y",
                "-f", "lavfi", "-i", "sine=frequency=440:duration=\(durationSec)",
                "-c:a", "aac", "-b:a", "192k", out.path
            ]
        )
        return (res.status == 0 && SafeFileOutput.fileSize(at: out) > 0) ? out : nil
    }

    // 14. SoundEngine playHover must NEVER block MainActor (< 5ms, previously 626ms with NSSound!)
    @MainActor
    func testSoundEnginePlayHoverIsInstant() {
        let t0 = CFAbsoluteTimeGetCurrent()
        SoundEngine.shared.playHover(.crisp)
        let elapsedMs = (CFAbsoluteTimeGetCurrent() - t0) * 1000.0
        print("[REAL_TEST] SoundEngine.playHover MainActor time: \(String(format: "%.3f", elapsedMs)) ms")
        XCTAssertLessThan(elapsedMs, 5.0, "SoundEngine.playHover must return instantaneously on MainActor!")
    }

    // 15. KeepAwake closed-lid watchdog script guarantees pmset disablesleep 0 cleanup & PID guard
    func testKeepAwakeClosedLidWatchdogScript() {
        let script = KeepAwakeController.buildClosedLidWatchdogScript(
            flagPath: "/tmp/test dir/clamshell_123.active",
            sleepMarkerPath: "/tmp/test dir/clamshell_123.sleep",
            ownerPID: 4242,
            durationSeconds: 3600
        )
        XCTAssertTrue(script.contains("/usr/bin/nohup /bin/sh -c"))
        XCTAssertTrue(script.contains("</dev/null >/dev/null 2>&1 &"))
        XCTAssertTrue(script.contains("/usr/bin/pmset -a disablesleep 1"))
        XCTAssertTrue(script.contains("/usr/bin/pmset -a disablesleep 0"))
        XCTAssertTrue(script.contains("trap cleanup EXIT INT TERM HUP"))
        XCTAssertTrue(script.contains("OWNER_PID=4242"))
        XCTAssertTrue(script.contains("+ 3600"))
        XCTAssertTrue(script.contains("/usr/bin/pmset sleepnow"))
    }

    private func ffprobeStreamInfo(_ url: URL) -> (tag: String, pixFmt: String)? {
        let ffprobe = "/opt/homebrew/bin/ffprobe"
        guard FileManager.default.isExecutableFile(atPath: ffprobe) else { return nil }
        let res = SafeFileOutput.runProcess(
            executable: ffprobe,
            arguments: [
                "-v", "error", "-select_streams", "v:0",
                "-show_entries", "stream=codec_tag_string,pix_fmt",
                "-of", "default=noprint_wrappers=1:nokey=1",
                url.path
            ]
        )
        let lines = res.stdout.components(separatedBy: .newlines).map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
        guard lines.count >= 2 else { return nil }
        return (lines[0], lines[1])
    }

    // MARK: - Helpers

    private func createSamplePNG(named: String, width: Int, height: Int) throws -> URL {
        let cs = CGColorSpaceCreateDeviceRGB()
        let ctx = try XCTUnwrap(CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0, space: cs, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        ctx.setFillColor(CGColor(red: 0.25, green: 0.55, blue: 0.85, alpha: 1))
        ctx.fill(CGRect(x: 0, y: 0, width: width, height: height))
        ctx.setFillColor(CGColor(red: 0.95, green: 0.65, blue: 0.15, alpha: 1))
        ctx.fillEllipse(in: CGRect(x: width / 4, y: height / 4, width: width / 2, height: height / 2))
        let cg = try XCTUnwrap(ctx.makeImage())
        let data = try XCTUnwrap(ImageProcessor.encode(cg, format: .png))
        let out = tempDir.appendingPathComponent(named)
        try data.write(to: out)
        return out
    }

    private func createSamplePDF(named: String, text: String) throws -> URL {
        let out = tempDir.appendingPathComponent(named)
        var box = CGRect(x: 0, y: 0, width: 400, height: 400)
        let consumer = try XCTUnwrap(CGDataConsumer(url: out as CFURL))
        let ctx = try XCTUnwrap(CGContext(consumer: consumer, mediaBox: &box, nil))
        ctx.beginPage(mediaBox: &box)
        let nsCtx = NSGraphicsContext(cgContext: ctx, flipped: false)
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = nsCtx
        (text as NSString).draw(at: CGPoint(x: 36, y: 200), withAttributes: [.font: NSFont.systemFont(ofSize: 16), .foregroundColor: NSColor.black])
        NSGraphicsContext.restoreGraphicsState()
        ctx.endPage()
        ctx.closePDF()
        return out
    }
}
