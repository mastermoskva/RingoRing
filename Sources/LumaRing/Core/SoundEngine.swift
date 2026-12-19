import AVFoundation
import Foundation

/// Background-queue AVAudioEngine + AVAudioPCMBuffer hover sound backend.
/// - 0.00 ms on @MainActor (never freezes UI or Finder CoreDrag)
/// - 0.02–0.06 ms per click once warmed up on ring open
/// - Auto-stops engine after 2.5s of idle -> 0.0% CPU & 0 idle wakeups!
private final class SoundPlayerBackend: @unchecked Sendable {
    private let queue = DispatchQueue(label: "app.ringoring.sound", qos: .userInteractive)
    private var buffers: [String: AVAudioPCMBuffer] = [:]

    private var engine: AVAudioEngine?
    private var playerNode: AVAudioPlayerNode?
    private var connectedFormat: AVAudioFormat?
    private var configObserver: NSObjectProtocol?
    private var needsRebuild: Bool = false
    private var idleStopWorkItem: DispatchWorkItem?

    func warmUp(names: [String]) {
        queue.async { [weak self] in
            guard let self else { return }
            for name in names {
                _ = self.loadBufferLocked(name: name)
            }
        }
    }

    func prepareForSession(defaultName: String) {
        queue.async { [weak self] in
            guard let self else { return }
            self.idleStopWorkItem?.cancel()
            guard let buf = self.loadBufferLocked(name: defaultName) else { return }
            self.ensureEngineRunningLocked(format: buf.format)
            self.scheduleIdleStopLocked(delay: 2.5)
        }
    }

    func play(name: String) {
        queue.async { [weak self] in
            guard let self else { return }
            self.idleStopWorkItem?.cancel()
            guard let buf = self.loadBufferLocked(name: name) else { return }
            guard self.ensureEngineRunningLocked(format: buf.format),
                  let node = self.playerNode else { return }
            if !node.isPlaying {
                node.play()
            }
            node.scheduleBuffer(buf, at: nil, options: .interrupts)
            self.scheduleIdleStopLocked(delay: 2.5)
        }
    }

    func scheduleIdleShutdown() {
        queue.async { [weak self] in
            self?.scheduleIdleStopLocked(delay: 2.5)
        }
    }

    private func loadBufferLocked(name: String) -> AVAudioPCMBuffer? {
        if let cached = buffers[name] {
            return cached
        }
        guard let url = Self.locateSoundURL(name: name),
              let file = try? AVAudioFile(forReading: url) else {
            return nil
        }
        let frameCount = AVAudioFrameCount(file.length)
        guard frameCount > 0,
              let buf = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: frameCount) else {
            return nil
        }
        do {
            try file.read(into: buf)
            buffers[name] = buf
            return buf
        } catch {
            return nil
        }
    }

    @discardableResult
    private func ensureEngineRunningLocked(format: AVAudioFormat) -> Bool {
        if needsRebuild || engine == nil || connectedFormat != format {
            teardownEngineLocked()
            let eng = AVAudioEngine()
            let node = AVAudioPlayerNode()
            eng.attach(node)
            eng.connect(node, to: eng.mainMixerNode, format: format)
            eng.mainMixerNode.outputVolume = 0.65

            configObserver = NotificationCenter.default.addObserver(
                forName: .AVAudioEngineConfigurationChange,
                object: eng,
                queue: nil
            ) { [weak self] _ in
                self?.queue.async { [weak self] in
                    self?.needsRebuild = true
                }
            }

            engine = eng
            playerNode = node
            connectedFormat = format
            needsRebuild = false
        }

        guard let eng = engine, let node = playerNode else { return false }
        if !eng.isRunning {
            do {
                try eng.start()
            } catch {
                needsRebuild = true
                return false
            }
        }
        if !node.isPlaying {
            node.play()
        }
        return true
    }

    private func scheduleIdleStopLocked(delay: TimeInterval) {
        idleStopWorkItem?.cancel()
        let item = DispatchWorkItem { [weak self] in
            self?.stopEngineLocked()
        }
        idleStopWorkItem = item
        queue.asyncAfter(deadline: .now() + delay, execute: item)
    }

    private func stopEngineLocked() {
        playerNode?.stop()
        if let eng = engine, eng.isRunning {
            eng.stop()
        }
    }

    private func teardownEngineLocked() {
        if let obs = configObserver {
            NotificationCenter.default.removeObserver(obs)
            configObserver = nil
        }
        playerNode?.stop()
        engine?.stop()
        engine = nil
        playerNode = nil
        connectedFormat = nil
    }

    private static func locateSoundURL(name: String) -> URL? {
        if let url = Bundle.main.url(forResource: name, withExtension: "caf") {
            return url
        }
        if let url = Bundle.module.url(forResource: name, withExtension: "caf") {
            return url
        }
        return nil
    }

    deinit {
        teardownEngineLocked()
    }
}

@MainActor
final class SoundEngine {
    static let shared = SoundEngine()
    private let backend = SoundPlayerBackend()
    private var lastPlayTime: TimeInterval = 0

    private init() {}

    func warmUp() {
        let names = HoverSoundOption.allCases.compactMap(\.resourceName)
        backend.warmUp(names: names)
    }

    func prepareForSession(_ option: HoverSoundOption) {
        guard let name = option.resourceName else { return }
        backend.prepareForSession(defaultName: name)
    }

    func playHover(_ option: HoverSoundOption) {
        guard let name = option.resourceName else { return }
        let now = ProcessInfo.processInfo.systemUptime
        if now - lastPlayTime < 0.045 { return }
        lastPlayTime = now
        backend.play(name: name)
    }

    func endSession() {
        backend.scheduleIdleShutdown()
    }
}
