import AppKit
import Foundation
import SwiftUI

struct NowPlayingTrack: Equatable {
    var title: String
    var artist: String
    var album: String
    var sourceApp: String
    var isPlaying: Bool
    var position: Double
    var duration: Double
    var artworkURL: String?

    var sourceDisplayName: String {
        sourceApp == "Spotify" ? "Spotify" : "Apple Music"
    }
}

struct LyricLine: Identifiable, Equatable {
    let id = UUID()
    let timeSeconds: Double
    let text: String
}

@MainActor
private final class NewTrackPillModel: ObservableObject {
    @Published var title: String = ""
    @Published var artist: String = ""
    @Published var artwork: NSImage? = nil
    @Published var isPresented: Bool = false
}

@MainActor
final class MusicEdgeController: ObservableObject {
    static let shared = MusicEdgeController()

    @Published var isVisible: Bool = false
    @Published var isPresented: Bool = false
    @Published var isExpanded: Bool = false
    @Published var isOnRightEdge: Bool = true
    @Published var track: NowPlayingTrack? = nil
    @Published var artworkImage: NSImage? = nil
    @Published var showLyrics: Bool = false
    @Published var isLoadingLyrics: Bool = false
    @Published var lyrics: [LyricLine] = []

    private var edgePanel: FloatingVisualPanel?
    private var dragContainer: ClickOrDragContainerView?
    private var moveObserver: NSObjectProtocol?

    private var pillPanel: FloatingVisualPanel?
    private let pillModel = NewTrackPillModel()
    private var pillDismissTask: Task<Void, Never>?

    private var pollTimer: Timer?
    private var progressTimer: Timer?
    private var collapseResizeWorkItem: DispatchWorkItem?
    private var hideOrderOutWorkItem: DispatchWorkItem?
    private var artworkTask: Task<Void, Never>?
    private var lyricsTask: Task<Void, Never>?

    private var isPollInFlight = false
    private var lastTrackKey: String = ""
    private var artworkCache: [String: NSImage] = [:]

    // Saved free position of the compact orb's center on screen
    private var savedOrbCenter: CGPoint?
    private let posXKey = "ringoring.music.orbCenterX"
    private let posYKey = "ringoring.music.orbCenterY"

    // Visual sizes + transparent padding for shadows and spring overshoot
    private let orbVisualSize: CGFloat = 52
    private let orbPadding: CGFloat = 12
    private var orbPanelSize: CGSize { CGSize(width: orbVisualSize + orbPadding * 2, height: orbVisualSize + orbPadding * 2) }

    private let cardVisualWidth: CGFloat = 304
    private let cardPadding: CGFloat = 12
    private var cardVisualHeight: CGFloat { showLyrics ? 326 : 172 }
    private var cardPanelSize: CGSize { CGSize(width: cardVisualWidth + cardPadding * 2, height: cardVisualHeight + cardPadding * 2) }

    private init() {
        let defaults = UserDefaults.standard
        if defaults.object(forKey: posXKey) != nil && defaults.object(forKey: posYKey) != nil {
            savedOrbCenter = CGPoint(x: defaults.double(forKey: posXKey), y: defaults.double(forKey: posYKey))
        }
    }

    func toggle() {
        if isVisible { hide() } else { show() }
    }

    func show() {
        hideOrderOutWorkItem?.cancel()
        isVisible = true
        AppState.shared.isMusicPlayerVisible = true
        ensureEdgePanel()
        isPresented = false
        edgePanel?.orderFrontRegardless()
        DispatchQueue.main.async { [weak self] in
            guard let self, self.isVisible else { return }
            self.isPresented = true
        }
        startPolling()
        syncProgressTicker()
    }

    func hide() {
        hideOrderOutWorkItem?.cancel()
        collapseResizeWorkItem?.cancel()
        isVisible = false
        isPresented = false
        AppState.shared.isMusicPlayerVisible = false

        pollTimer?.invalidate(); pollTimer = nil
        progressTimer?.invalidate(); progressTimer = nil
        artworkTask?.cancel()
        lyricsTask?.cancel()
        pillDismissTask?.cancel()
        pillModel.isPresented = false

        let item = DispatchWorkItem { [weak self] in
            guard let self, !self.isVisible else { return }
            self.edgePanel?.orderOut(nil)
            self.pillPanel?.orderOut(nil)
        }
        hideOrderOutWorkItem = item
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.19, execute: item)
    }

    func toggleExpanded() {
        setExpanded(!isExpanded)
    }

    func setExpanded(_ expand: Bool) {
        guard isExpanded != expand else { return }
        collapseResizeWorkItem?.cancel()
        guard let p = edgePanel else {
            isExpanded = expand
            return
        }

        // Remember current center before resizing
        let currentCenter = CGPoint(x: p.frame.midX, y: p.frame.midY)
        if !isExpanded {
            saveOrbCenter(currentCenter)
        }

        if expand {
            let targetSize = cardPanelSize
            let targetOrigin = clampedOrigin(forCenter: savedOrbCenter ?? currentCenter, size: targetSize)
            dragContainer?.interceptDrag = false
            p.isMovableByWindowBackground = true
            p.setFrame(NSRect(origin: targetOrigin, size: targetSize), display: true, animate: false)
            withAnimation(.spring(response: 0.30, dampingFraction: 0.80)) {
                isExpanded = true
            }
        } else {
            // Update saved center from expanded card so orb collapses smoothly right where user dragged the card
            saveOrbCenter(currentCenter)
            withAnimation(.spring(response: 0.24, dampingFraction: 0.85)) {
                isExpanded = false
            }
            let item = DispatchWorkItem { [weak self] in
                guard let self, !self.isExpanded, let panel = self.edgePanel else { return }
                let targetSize = self.orbPanelSize
                let targetOrigin = self.clampedOrigin(forCenter: self.savedOrbCenter ?? currentCenter, size: targetSize)
                panel.isMovableByWindowBackground = false
                self.dragContainer?.interceptDrag = true
                panel.setFrame(NSRect(origin: targetOrigin, size: targetSize), display: true, animate: false)
            }
            collapseResizeWorkItem = item
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.25, execute: item)
        }
        syncProgressTicker()
    }

    func toggleLyrics() {
        withAnimation(.spring(response: 0.28, dampingFraction: 0.82)) {
            showLyrics.toggle()
        }
        guard isExpanded, let p = edgePanel else { return }
        let targetSize = cardPanelSize
        let anchorTop = p.frame.maxY
        let rawOrigin = CGPoint(x: p.frame.minX, y: anchorTop - targetSize.height)
        let clamped = clampPanelOrigin(rawOrigin, size: targetSize, margin: 4)
        p.setFrame(NSRect(origin: clamped, size: targetSize), display: true, animate: false)
    }

    /// Optional one-click dock to left or right screen edge (never forced on drag!).
    func dockToEdge(right: Bool) {
        isOnRightEdge = right
        guard let p = edgePanel else { return }
        let center = CGPoint(x: p.frame.midX, y: p.frame.midY)
        let screen = NSScreen.screens.first(where: { $0.frame.contains(center) }) ?? NSScreen.main
        let vis = screen?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        let size = p.frame.size
        let targetX = right ? (vis.maxX - size.width - 6) : (vis.minX + 6)
        let targetY = min(vis.maxY - size.height - 6, max(vis.minY + 6, p.frame.minY))
        p.setFrameOrigin(CGPoint(x: targetX, y: targetY))
        saveOrbCenter(CGPoint(x: targetX + size.width / 2, y: targetY + size.height / 2))
    }

    func playPause() {
        let app = track?.sourceApp ?? preferredRunningPlayer() ?? "Music"
        // Optimistic instant UI toggle
        if var t = track {
            t.isPlaying.toggle()
            track = t
            syncProgressTicker()
        }
        Task {
            _ = await SafeFileOutput.runAppleScriptAsync("tell application \"\(app)\" to playpause", timeoutSeconds: 1.5)
            try? await Task.sleep(nanoseconds: 180_000_000)
            await pollNowPlaying()
        }
    }

    func nextTrack() {
        let app = track?.sourceApp ?? preferredRunningPlayer() ?? "Music"
        Task {
            _ = await SafeFileOutput.runAppleScriptAsync("tell application \"\(app)\" to next track", timeoutSeconds: 1.5)
            try? await Task.sleep(nanoseconds: 280_000_000)
            await pollNowPlaying()
        }
    }

    func previousTrack() {
        let app = track?.sourceApp ?? preferredRunningPlayer() ?? "Music"
        Task {
            _ = await SafeFileOutput.runAppleScriptAsync("tell application \"\(app)\" to previous track", timeoutSeconds: 1.5)
            try? await Task.sleep(nanoseconds: 280_000_000)
            await pollNowPlaying()
        }
    }

    func seek(to fraction: Double) {
        guard var t = track, t.duration > 1 else { return }
        let clamped = max(0, min(1, fraction))
        let targetSeconds = clamped * t.duration
        t.position = targetSeconds
        track = t
        let app = t.sourceApp
        let secStr = String(format: "%.2f", targetSeconds)
        Task {
            _ = await SafeFileOutput.runAppleScriptAsync("tell application \"\(app)\" to set player position to \(secStr)", timeoutSeconds: 1.5)
        }
    }

    private func preferredRunningPlayer() -> String? {
        let running = Set(NSWorkspace.shared.runningApplications.compactMap(\.bundleIdentifier))
        if running.contains("com.spotify.client") { return "Spotify" }
        if running.contains("com.apple.Music") { return "Music" }
        return nil
    }

    // MARK: - Energy-Efficient Async Polling & Progress Ticker

    private func startPolling() {
        pollTimer?.invalidate()
        Task { await pollNowPlaying() }
        scheduleNextPoll(interval: 2.5, tolerance: 0.6)
    }

    private func scheduleNextPoll(interval: TimeInterval, tolerance: TimeInterval) {
        pollTimer?.invalidate()
        guard isVisible else { return }
        let t = Timer.scheduledTimer(withTimeInterval: interval, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                await self?.pollNowPlaying()
            }
        }
        t.tolerance = tolerance
        pollTimer = t
    }

    private func syncProgressTicker() {
        let shouldTick = isVisible && isExpanded && (track?.isPlaying ?? false)
        if shouldTick {
            guard progressTimer == nil else { return }
            let t = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] _ in
                MainActor.assumeIsolated {
                    guard let self, var current = self.track, current.isPlaying else { return }
                    current.position = min(current.duration, current.position + 0.5)
                    self.track = current
                }
            }
            t.tolerance = 0.15
            progressTimer = t
        } else {
            progressTimer?.invalidate()
            progressTimer = nil
        }
    }

    private func pollNowPlaying() async {
        guard isVisible, !isPollInFlight else { return }
        let running = Set(NSWorkspace.shared.runningApplications.compactMap(\.bundleIdentifier))
        let hasSpotify = running.contains("com.spotify.client")
        let hasMusic = running.contains("com.apple.Music")

        // Zero osascript spawning when neither player is running!
        guard hasSpotify || hasMusic else {
            if track != nil {
                track = nil
                artworkImage = nil
                syncProgressTicker()
            }
            if pollTimer?.timeInterval != 4.0 {
                scheduleNextPoll(interval: 4.0, tolerance: 1.5)
            }
            return
        }

        isPollInFlight = true
        defer { isPollInFlight = false }

        var fetched: NowPlayingTrack? = nil
        if hasSpotify {
            fetched = await querySpotify()
        }
        if fetched == nil && hasMusic {
            fetched = await queryAppleMusic()
        }

        handleTrackUpdate(fetched)

        let desiredInterval: TimeInterval = (fetched?.isPlaying ?? false) ? 2.5 : 4.0
        let desiredTolerance: TimeInterval = (fetched?.isPlaying ?? false) ? 0.6 : 1.5
        if pollTimer?.timeInterval != desiredInterval {
            scheduleNextPoll(interval: desiredInterval, tolerance: desiredTolerance)
        }
    }

    private func querySpotify() async -> NowPlayingTrack? {
        let script = """
        tell application "Spotify"
            if player state is playing or player state is paused then
                return (player state as string) & "||" & (name of current track) & "||" & (artist of current track) & "||" & (album of current track) & "||" & (player position as string) & "||" & ((duration of current track) / 1000 as string) & "||" & (artwork url of current track)
            end if
        end tell
        """
        guard let raw = await SafeFileOutput.runAppleScriptAsync(script, timeoutSeconds: 1.5), !raw.isEmpty else {
            return nil
        }
        let parts = raw.components(separatedBy: "||")
        guard parts.count >= 6 else { return nil }
        return NowPlayingTrack(
            title: parts[1],
            artist: parts[2],
            album: parts[3],
            sourceApp: "Spotify",
            isPlaying: parts[0] == "playing",
            position: Double(parts[4].replacingOccurrences(of: ",", with: ".")) ?? 0,
            duration: max(1, Double(parts[5].replacingOccurrences(of: ",", with: ".")) ?? 1),
            artworkURL: parts.count > 6 ? parts[6] : nil
        )
    }

    private func queryAppleMusic() async -> NowPlayingTrack? {
        let script = """
        tell application "Music"
            if player state is playing or player state is paused then
                return (player state as string) & "||" & (name of current track) & "||" & (artist of current track) & "||" & (album of current track) & "||" & (player position as string) & "||" & (duration of current track as string)
            end if
        end tell
        """
        guard let raw = await SafeFileOutput.runAppleScriptAsync(script, timeoutSeconds: 1.5), !raw.isEmpty else {
            return nil
        }
        let parts = raw.components(separatedBy: "||")
        guard parts.count >= 6 else { return nil }
        return NowPlayingTrack(
            title: parts[1],
            artist: parts[2],
            album: parts[3],
            sourceApp: "Music",
            isPlaying: parts[0] == "playing",
            position: Double(parts[4].replacingOccurrences(of: ",", with: ".")) ?? 0,
            duration: max(1, Double(parts[5].replacingOccurrences(of: ",", with: ".")) ?? 1),
            artworkURL: nil
        )
    }

    private func handleTrackUpdate(_ newTrack: NowPlayingTrack?) {
        self.track = newTrack
        syncProgressTicker()
        guard let t = newTrack else { return }

        let key = "\(t.artist)—\(t.title)"
        if key != lastTrackKey {
            lastTrackKey = key
            if let cached = artworkCache[key] {
                self.artworkImage = cached
                showNewTrackPill(t, artwork: cached)
            } else {
                self.artworkImage = nil
                showNewTrackPill(t, artwork: nil)
                loadArtwork(for: t, cacheKey: key)
            }
            fetchLyrics(artist: t.artist, title: t.title)
        }
    }

    private func loadArtwork(for track: NowPlayingTrack, cacheKey: String) {
        artworkTask?.cancel()
        artworkTask = Task { [weak self] in
            var imageURL: URL? = track.artworkURL.flatMap { URL(string: $0) }
            if imageURL == nil {
                // Apple Music fallback: fetch crisp album art via iTunes Search API
                var comps = URLComponents(string: "https://itunes.apple.com/search")
                comps?.queryItems = [
                    URLQueryItem(name: "term", value: "\(track.artist) \(track.title)"),
                    URLQueryItem(name: "entity", value: "song"),
                    URLQueryItem(name: "limit", value: "1")
                ]
                if let searchURL = comps?.url,
                   let (data, _) = try? await URLSession.shared.data(from: searchURL),
                   let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                   let results = json["results"] as? [[String: Any]],
                   let rawArt = results.first?["artworkUrl100"] as? String {
                    let hiRes = rawArt.replacingOccurrences(of: "100x100bb", with: "300x300bb")
                    imageURL = URL(string: hiRes)
                }
            }
            guard !Task.isCancelled, let url = imageURL,
                  let (data, _) = try? await URLSession.shared.data(from: url),
                  let img = NSImage(data: data) else { return }
            await MainActor.run {
                guard let self else { return }
                if self.artworkCache.count > 40 { self.artworkCache.removeAll() }
                self.artworkCache[cacheKey] = img
                if self.lastTrackKey == cacheKey {
                    self.artworkImage = img
                    if self.pillModel.isPresented {
                        self.pillModel.artwork = img
                    }
                }
            }
        }
    }

    private func fetchLyrics(artist: String, title: String) {
        lyricsTask?.cancel()
        lyrics = []
        guard !artist.isEmpty, !title.isEmpty else {
            isLoadingLyrics = false
            return
        }
        isLoadingLyrics = true
        var comps = URLComponents(string: "https://lrclib.net/api/get")
        comps?.queryItems = [
            URLQueryItem(name: "artist_name", value: artist),
            URLQueryItem(name: "track_name", value: title)
        ]
        guard let url = comps?.url else {
            isLoadingLyrics = false
            return
        }
        lyricsTask = Task { [weak self] in
            defer { Task { @MainActor in self?.isLoadingLyrics = false } }
            guard let (data, _) = try? await URLSession.shared.data(from: url),
                  !Task.isCancelled,
                  let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return }
            let parsed: [LyricLine]
            if let synced = json["syncedLyrics"] as? String {
                parsed = Self.parseLRC(synced)
            } else if let plain = json["plainLyrics"] as? String {
                parsed = plain
                    .components(separatedBy: .newlines)
                    .map { $0.trimmingCharacters(in: .whitespaces) }
                    .filter { !$0.isEmpty }
                    .enumerated()
                    .map { LyricLine(timeSeconds: Double($0.offset) * 3.0, text: $0.element) }
            } else {
                parsed = []
            }
            await MainActor.run {
                self?.lyrics = parsed
            }
        }
    }

    static func parseLRC(_ lrc: String) -> [LyricLine] {
        var result: [LyricLine] = []
        let regex = try? NSRegularExpression(pattern: #"\[(\d+):(\d+(?:\.\d+)?)\]\s*(.*)"#)
        for line in lrc.components(separatedBy: .newlines) {
            let range = NSRange(line.startIndex..<line.endIndex, in: line)
            if let m = regex?.firstMatch(in: line, range: range),
               let rMin = Range(m.range(at: 1), in: line),
               let rSec = Range(m.range(at: 2), in: line),
               let rTxt = Range(m.range(at: 3), in: line),
               let mins = Double(line[rMin]),
               let secs = Double(line[rSec]) {
                let text = String(line[rTxt]).trimmingCharacters(in: .whitespaces)
                if !text.isEmpty {
                    result.append(LyricLine(timeSeconds: mins * 60 + secs, text: text))
                }
            }
        }
        return result
    }

    // MARK: - Panel Layout & Persistence

    private func saveOrbCenter(_ center: CGPoint) {
        savedOrbCenter = center
        let defaults = UserDefaults.standard
        defaults.set(Double(center.x), forKey: posXKey)
        defaults.set(Double(center.y), forKey: posYKey)
    }

    private func clampedOrigin(forCenter center: CGPoint, size: CGSize) -> CGPoint {
        let raw = CGPoint(x: center.x - size.width / 2, y: center.y - size.height / 2)
        return clampPanelOrigin(raw, size: size, margin: 4)
    }

    private func ensureEdgePanel() {
        if edgePanel == nil {
            let screen = NSScreen.main?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
            let initialSize = isExpanded ? cardPanelSize : orbPanelSize
            let defaultCenter = CGPoint(x: screen.maxX - initialSize.width / 2 - 12, y: screen.midY)
            let origin = clampedOrigin(forCenter: savedOrbCenter ?? defaultCenter, size: initialSize)

            let p = FloatingVisualPanel(contentRect: NSRect(origin: origin, size: initialSize), level: .floating, hasShadow: false)
            p.isMovableByWindowBackground = isExpanded

            let container = ClickOrDragContainerView(frame: NSRect(origin: .zero, size: initialSize))
            container.interceptDrag = !isExpanded
            container.onTap = { [weak self] in
                self?.toggleExpanded()
            }
            container.onDragEnded = { [weak self] newOrigin in
                guard let self, let panel = self.edgePanel else { return }
                let center = CGPoint(x: newOrigin.x + panel.frame.width / 2, y: newOrigin.y + panel.frame.height / 2)
                self.saveOrbCenter(center)
            }

            let hosting = NSHostingView(rootView: MusicEdgeView(controller: self))
            hosting.frame = container.bounds
            hosting.autoresizingMask = [.width, .height]
            container.addSubview(hosting)

            p.contentView = container
            edgePanel = p
            dragContainer = container

            moveObserver = NotificationCenter.default.addObserver(
                forName: NSWindow.didMoveNotification,
                object: p,
                queue: .main
            ) { [weak self] _ in
                Task { @MainActor [weak self] in
                    guard let self, self.isExpanded, let panel = self.edgePanel else { return }
                    let center = CGPoint(x: panel.frame.midX, y: panel.frame.midY)
                    self.saveOrbCenter(center)
                }
            }
        }
    }

    private func showNewTrackPill(_ track: NowPlayingTrack, artwork: NSImage?) {
        pillDismissTask?.cancel()
        let screen = NSScreen.main?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        let w: CGFloat = 296
        let h: CGFloat = 64
        let frame = NSRect(x: screen.midX - w / 2, y: screen.maxY - h - 4, width: w, height: h)

        if pillPanel == nil {
            let p = FloatingVisualPanel(contentRect: frame, level: .statusBar, hasShadow: false)
            p.contentView = NSHostingView(rootView: NewTrackPillView(model: pillModel))
            pillPanel = p
        } else {
            pillPanel?.setFrame(frame, display: true)
        }

        pillModel.title = track.title
        pillModel.artist = track.artist
        pillModel.artwork = artwork
        pillModel.isPresented = false
        pillPanel?.orderFrontRegardless()

        DispatchQueue.main.async { [weak self] in
            self?.pillModel.isPresented = true
        }

        pillDismissTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 3_200_000_000)
            guard !Task.isCancelled else { return }
            await MainActor.run {
                self?.pillModel.isPresented = false
            }
            try? await Task.sleep(nanoseconds: 200_000_000)
            guard !Task.isCancelled else { return }
            await MainActor.run {
                if self?.pillModel.isPresented == false {
                    self?.pillPanel?.orderOut(nil)
                }
            }
        }
    }
}

// MARK: - Equalizer Bars (animates ONLY when playing)

private struct MiniEqualizerBars: View {
    let isPlaying: Bool
    var color: Color = Color(hex: "#A4F22E")
    @State private var phase: Bool = false

    var body: some View {
        HStack(alignment: .bottom, spacing: 2) {
            bar(height: isPlaying ? (phase ? 12 : 5) : 4, delay: 0.0)
            bar(height: isPlaying ? (phase ? 6 : 13) : 6, delay: 0.12)
            bar(height: isPlaying ? (phase ? 10 : 4) : 4, delay: 0.22)
        }
        .frame(width: 12, height: 13, alignment: .bottom)
        .onAppear {
            if isPlaying { startLoop() }
        }
        .onChange(of: isPlaying) { _, playing in
            if playing {
                startLoop()
            } else {
                withAnimation(.easeOut(duration: 0.18)) { phase = false }
            }
        }
    }

    private func bar(height: CGFloat, delay: Double) -> some View {
        Capsule()
            .fill(color)
            .frame(width: 2.5, height: height)
            .animation(
                isPlaying
                    ? .easeInOut(duration: 0.42).repeatForever(autoreverses: true).delay(delay)
                    : .easeOut(duration: 0.18),
                value: phase
            )
    }

    private func startLoop() {
        phase = false
        DispatchQueue.main.async {
            phase = true
        }
    }
}

// MARK: - New Track Notification Pill

private struct NewTrackPillView: View {
    @ObservedObject var model: NewTrackPillModel

    var body: some View {
        HStack(spacing: 10) {
            if let art = model.artwork {
                Image(nsImage: art)
                    .resizable()
                    .scaledToFill()
                    .frame(width: 30, height: 30)
                    .clipShape(RoundedRectangle(cornerRadius: 7))
            } else {
                ZStack {
                    Circle().fill(Color.white.opacity(0.1))
                    Image(systemName: "music.note")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(Color(hex: "#A4F22E"))
                }
                .frame(width: 30, height: 30)
            }

            VStack(alignment: .leading, spacing: 1) {
                Text(model.title)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                Text(model.artist)
                    .font(.system(size: 10.5))
                    .foregroundStyle(.white.opacity(0.65))
                    .lineLimit(1)
            }
            Spacer(minLength: 4)
            MiniEqualizerBars(isPlaying: true)
        }
        .padding(.horizontal, 12)
        .frame(width: 274, height: 44)
        .background(
            Capsule()
                .fill(Color(red: 0.08, green: 0.08, blue: 0.10).opacity(0.92))
                .overlay(Capsule().stroke(Color.white.opacity(0.16), lineWidth: 1))
                .shadow(color: .black.opacity(0.32), radius: 10, y: 4)
        )
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .floatingSpringAppear(isPresented: model.isPresented, slideOffsetY: -16, collapsedScale: 0.88)
    }
}

// MARK: - Main Floating Orb / Expanded Player Card

private struct MusicEdgeView: View {
    @ObservedObject var controller: MusicEdgeController
    @State private var isHovered = false

    private var activeLyricIndex: Int? {
        guard !controller.lyrics.isEmpty else { return nil }
        let pos = controller.track?.position ?? 0
        return controller.lyrics.lastIndex(where: { $0.timeSeconds <= pos })
    }

    var body: some View {
        ZStack {
            if controller.isExpanded {
                expandedPlayerCard
                    .transition(.asymmetric(
                        insertion: .scale(scale: 0.72).combined(with: .opacity),
                        removal: .scale(scale: 0.72).combined(with: .opacity)
                    ))
            } else {
                compactOrb
                    .transition(.asymmetric(
                        insertion: .scale(scale: 0.75).combined(with: .opacity),
                        removal: .scale(scale: 0.75).combined(with: .opacity)
                    ))
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .floatingSpringAppear(isPresented: controller.isPresented, slideOffsetY: 6, collapsedScale: 0.78)
    }

    private var compactOrb: some View {
        ZStack {
            if let art = controller.artworkImage {
                Image(nsImage: art)
                    .resizable()
                    .scaledToFill()
                    .frame(width: 52, height: 52)
                    .clipShape(Circle())
                    .overlay(Circle().fill(Color.black.opacity((controller.track?.isPlaying ?? false) ? 0.22 : 0.35)))
            } else {
                Circle()
                    .fill(Color(red: 0.10, green: 0.10, blue: 0.12).opacity(0.94))
            }

            Circle()
                .stroke(
                    (controller.track?.isPlaying ?? false)
                        ? Color(hex: "#A4F22E").opacity(0.55)
                        : Color.white.opacity(0.24),
                    lineWidth: 1.5
                )
                .frame(width: 52, height: 52)

            if controller.track?.isPlaying ?? false {
                MiniEqualizerBars(isPlaying: true)
                    .shadow(color: .black.opacity(0.6), radius: 3)
            } else {
                Image(systemName: "music.note")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(Color(hex: "#A4F22E"))
                    .shadow(color: .black.opacity(0.5), radius: 3)
            }
        }
        .frame(width: 52, height: 52)
        .scaleEffect(isHovered ? 1.07 : 1.0)
        .shadow(color: .black.opacity(0.35), radius: 8, y: 4)
        .animation(.spring(response: 0.22, dampingFraction: 0.75), value: isHovered)
        .onHover { isHovered = $0 }
        .help(controller.track.map { "\($0.artist) — \($0.title)\nКлик — открыть · Перетащите куда угодно" } ?? "Музыка · Перетащите куда угодно")
    }

    private var expandedPlayerCard: some View {
        VStack(spacing: 10) {
            // Top row: artwork + title/artist + collapse & close
            HStack(spacing: 11) {
                ZStack {
                    RoundedRectangle(cornerRadius: 12).fill(Color.white.opacity(0.10))
                    if let art = controller.artworkImage {
                        Image(nsImage: art)
                            .resizable()
                            .scaledToFill()
                            .clipShape(RoundedRectangle(cornerRadius: 12))
                    } else {
                        Image(systemName: "music.note")
                            .font(.system(size: 18, weight: .medium))
                            .foregroundStyle(.white.opacity(0.75))
                    }
                }
                .frame(width: 52, height: 52)
                .shadow(color: .black.opacity(0.28), radius: 5, y: 2)

                VStack(alignment: .leading, spacing: 2.5) {
                    HStack(spacing: 5) {
                        Text(controller.track?.title ?? "Ничего не играет")
                            .font(.system(size: 13.5, weight: .semibold))
                            .foregroundStyle(.white)
                            .lineLimit(1)
                        if controller.track?.isPlaying ?? false {
                            MiniEqualizerBars(isPlaying: true)
                        }
                    }
                    Text(controller.track?.artist ?? "Откройте Apple Music или Spotify")
                        .font(.system(size: 11.5))
                        .foregroundStyle(.white.opacity(0.68))
                        .lineLimit(1)
                    if let src = controller.track?.sourceDisplayName {
                        Text(src)
                            .font(.system(size: 9.5, weight: .medium))
                            .foregroundStyle(Color(hex: "#A4F22E").opacity(0.85))
                    }
                }

                Spacer(minLength: 4)

                VStack(spacing: 6) {
                    Button { controller.hide() } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 14))
                            .foregroundStyle(.white.opacity(0.55))
                    }
                    .buttonStyle(.plain)
                    .help("Закрыть плеер")

                    Button { controller.setExpanded(false) } label: {
                        Image(systemName: "chevron.down.circle.fill")
                            .font(.system(size: 14))
                            .foregroundStyle(.white.opacity(0.55))
                    }
                    .buttonStyle(.plain)
                    .help("Свернуть в ярлык")
                }
            }

            // Interactive Progress Bar & Timestamps
            VStack(spacing: 4) {
                GeometryReader { geo in
                    let dur = max(1, controller.track?.duration ?? 1)
                    let pos = min(dur, max(0, controller.track?.position ?? 0))
                    let frac = controller.track == nil ? 0 : (pos / dur)
                    ZStack(alignment: .leading) {
                        Capsule()
                            .fill(Color.white.opacity(0.14))
                            .frame(height: 5)
                        Capsule()
                            .fill(Color(hex: "#A4F22E"))
                            .frame(width: max(5, geo.size.width * frac), height: 5)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .contentShape(Rectangle())
                    .gesture(
                        DragGesture(minimumDistance: 0)
                            .onEnded { val in
                                let f = val.location.x / max(1, geo.size.width)
                                controller.seek(to: Double(f))
                            }
                    )
                }
                .frame(height: 12)

                HStack {
                    Text(formatTime(controller.track?.position ?? 0))
                    Spacer()
                    Text(formatTime(controller.track?.duration ?? 0))
                }
                .font(.system(size: 10, design: .monospaced))
                .foregroundStyle(.white.opacity(0.52))
            }

            // Transport & Utility Controls
            HStack(spacing: 18) {
                Button { controller.previousTrack() } label: {
                    Image(systemName: "backward.fill").font(.system(size: 14))
                }
                Button { controller.playPause() } label: {
                    Image(systemName: (controller.track?.isPlaying ?? false) ? "pause.circle.fill" : "play.circle.fill")
                        .font(.system(size: 28))
                }
                Button { controller.nextTrack() } label: {
                    Image(systemName: "forward.fill").font(.system(size: 14))
                }

                Spacer()

                Button { controller.toggleLyrics() } label: {
                    Image(systemName: "quote.bubble")
                        .font(.system(size: 14))
                        .foregroundStyle(controller.showLyrics ? Color(hex: "#A4F22E") : .white.opacity(0.72))
                }
                .help("Текст песни")

                Button { controller.dockToEdge(right: !controller.isOnRightEdge) } label: {
                    Image(systemName: controller.isOnRightEdge ? "arrow.left.to.line" : "arrow.right.to.line")
                        .font(.system(size: 13))
                        .foregroundStyle(.white.opacity(0.65))
                }
                .help("Прижать к краю экрана")
            }
            .foregroundStyle(.white)
            .buttonStyle(.plain)

            // Auto-Scrolling Synced Lyrics
            if controller.showLyrics {
                Divider().background(Color.white.opacity(0.15))
                ScrollViewReader { proxy in
                    ScrollView(showsIndicators: false) {
                        VStack(alignment: .leading, spacing: 6) {
                            if controller.isLoadingLyrics {
                                HStack(spacing: 6) {
                                    ProgressView().controlSize(.small)
                                    Text("Загрузка текста...")
                                        .font(.caption)
                                        .foregroundStyle(.white.opacity(0.55))
                                }
                            } else if controller.lyrics.isEmpty {
                                Text("Синхронизированный текст для этого трека не найден.")
                                    .font(.caption)
                                    .foregroundStyle(.white.opacity(0.52))
                            } else {
                                ForEach(Array(controller.lyrics.enumerated()), id: \.element.id) { idx, line in
                                    Text(line.text)
                                        .font(.system(size: 12.5, weight: idx == activeLyricIndex ? .bold : .regular))
                                        .foregroundStyle(idx == activeLyricIndex ? Color(hex: "#A4F22E") : .white.opacity(0.55))
                                        .id(idx)
                                }
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.vertical, 2)
                    }
                    .onChange(of: activeLyricIndex) { _, newIdx in
                        if let idx = newIdx {
                            withAnimation(.easeInOut(duration: 0.3)) {
                                proxy.scrollTo(idx, anchor: .center)
                            }
                        }
                    }
                }
            }
        }
        .padding(14)
        .frame(width: 304, height: controller.showLyrics ? 326 : 172)
        .background(
            ZStack {
                RingVisualEffectView(material: .hudWindow, blendingMode: .behindWindow, state: .active)
                RoundedRectangle(cornerRadius: 20).fill(Color(red: 0.08, green: 0.08, blue: 0.11).opacity(0.76))
            }
            .clipShape(RoundedRectangle(cornerRadius: 20))
            .overlay(RoundedRectangle(cornerRadius: 20).stroke(Color.white.opacity(0.16), lineWidth: 1))
            .shadow(color: .black.opacity(0.38), radius: 14, y: 6)
        )
    }

    private func formatTime(_ seconds: Double) -> String {
        guard seconds.isFinite && seconds >= 0 else { return "0:00" }
        let total = Int(seconds)
        return String(format: "%d:%02d", total / 60, total % 60)
    }
}
