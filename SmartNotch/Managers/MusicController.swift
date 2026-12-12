import AppKit
import Combine
import Foundation

enum MusicPlayerSource: String, Sendable {
    case appleMusic = "Music"
    case spotify = "Spotify"
    case none = ""
}

/// Controlador nativo de música para Apple Music y Spotify
/// usando `DistributedNotificationCenter` + `NSAppleScript` (compatible con macOS 14+ y 15.4+).
@MainActor
final class MusicController: ObservableObject {
    @Published var source: MusicPlayerSource = .none
    @Published var title: String = ""
    @Published var artist: String = ""
    @Published var album: String = ""
    @Published var isPlaying: Bool = false
    @Published var duration: TimeInterval = 0
    @Published var currentTime: TimeInterval = 0
    @Published var volume: Double = 0.75
    @Published var isSeeking: Bool = false
    @Published var artwork: NSImage? = nil

    var hasTrack: Bool {
        !title.isEmpty && source != .none
    }

    var canSeek: Bool {
        duration > 0 && (source == .appleMusic || source == .spotify)
    }

    private var progressTimer: Timer?
    private var appWatchTimer: Timer?
    private var lastArtworkKey: String = ""
    private var lastVolumeBeforeMute: Double = 0.75
    private var lastVolumeDispatch: Date = .distantPast
    private var ticksSinceSync: Int = 0
    private var watchTickCount: Int = 0
    private var observers: [NSObjectProtocol] = []

    init() {
        registerDistributedNotifications()
        refreshNowPlaying()
        startAppWatcher()
    }

    deinit {
        for observer in observers {
            DistributedNotificationCenter.default().removeObserver(observer)
        }
        progressTimer?.invalidate()
        appWatchTimer?.invalidate()
    }

    // MARK: - Distributed Notifications
    private func registerDistributedNotifications() {
        let center = DistributedNotificationCenter.default()

        let musicObs = center.addObserver(
            forName: NSNotification.Name("com.apple.Music.playerInfo"),
            object: nil,
            queue: .main
        ) { [weak self] notification in
            let userInfo = notification.userInfo
            Task { @MainActor in
                self?.handleAppleMusicNotification(userInfo)
            }
        }

        let spotifyObs = center.addObserver(
            forName: NSNotification.Name("com.spotify.client.PlaybackStateChanged"),
            object: nil,
            queue: .main
        ) { [weak self] notification in
            let userInfo = notification.userInfo
            Task { @MainActor in
                self?.handleSpotifyNotification(userInfo)
            }
        }

        observers = [musicObs, spotifyObs]
    }

    private func handleAppleMusicNotification(_ userInfo: [AnyHashable: Any]?) {
        guard let info = userInfo else { return }
        let state = info["Player State"] as? String ?? ""
        if state == "Stopped" {
            if source == .appleMusic {
                isPlaying = false
                stopProgressTimer()
            }
            return
        }

        source = .appleMusic
        title = info["Name"] as? String ?? title
        artist = info["Artist"] as? String ?? artist
        album = info["Album"] as? String ?? album
        if let totalMs = info["Total Time"] as? Double {
            duration = totalMs / 1000.0
        }
        isPlaying = (state == "Playing")
        updateProgressTimerState()
        syncPlayerStateAsync(for: .appleMusic)
    }

    private func handleSpotifyNotification(_ userInfo: [AnyHashable: Any]?) {
        guard let info = userInfo else { return }
        let state = info["Player State"] as? String ?? ""
        if state == "Stopped" {
            if source == .spotify {
                isPlaying = false
                stopProgressTimer()
            }
            return
        }

        source = .spotify
        title = info["Name"] as? String ?? title
        artist = info["Artist"] as? String ?? artist
        album = info["Album"] as? String ?? album
        if let dur = info["Duration"] as? Double {
            duration = dur > 1000 ? dur / 1000.0 : dur
        }
        if let pos = info["Playback Position"] as? Double {
            currentTime = pos
        }
        isPlaying = (state == "Playing")
        updateProgressTimerState()
        syncPlayerStateAsync(for: .spotify)
    }

    // MARK: - Controles de Reproducción, Seek y Volumen
    func togglePlayPause() {
        let target = activeOrRunningSource()
        guard target != .none else { return }

        isPlaying.toggle()
        updateProgressTimerState()
        runAppleScriptAsync("tell application \"\(target.rawValue)\" to playpause") { [weak self] in
            Task { @MainActor in
                self?.syncPlayerStateAsync(for: target)
            }
        }
    }

    func nextTrack() {
        let target = activeOrRunningSource()
        guard target != .none else { return }

        runAppleScriptAsync("tell application \"\(target.rawValue)\" to next track") { [weak self] in
            Task { @MainActor in
                try? await Task.sleep(nanoseconds: 250_000_000)
                self?.syncPlayerStateAsync(for: target)
            }
        }
    }

    func previousTrack() {
        let target = activeOrRunningSource()
        guard target != .none else { return }

        runAppleScriptAsync("tell application \"\(target.rawValue)\" to previous track") { [weak self] in
            Task { @MainActor in
                try? await Task.sleep(nanoseconds: 250_000_000)
                self?.syncPlayerStateAsync(for: target)
            }
        }
    }

    func seek(to seconds: TimeInterval) {
        let clamped = max(0, min(seconds, duration))
        currentTime = clamped

        let pos = String(format: "%.2f", clamped)
        switch source {
        case .spotify:
            runAppleScriptAsync("tell application \"Spotify\" to set player position to \(pos)")
        case .appleMusic:
            runAppleScriptAsync("tell application \"Music\" to set player position to \(pos)")
        case .none:
            break
        }
    }

    func setVolume(_ newVolume: Double, forceImmediate: Bool = false) {
        let clamped = max(0, min(newVolume, 1))
        volume = clamped
        if clamped > 0.01 {
            lastVolumeBeforeMute = clamped
        }

        let now = Date()
        guard forceImmediate || now.timeIntervalSince(lastVolumeDispatch) >= 0.08 else { return }
        lastVolumeDispatch = now

        let percent = Int((clamped * 100).rounded())
        switch source {
        case .spotify:
            runAppleScriptAsync("tell application \"Spotify\" to set sound volume to \(percent)")
        case .appleMusic:
            runAppleScriptAsync("tell application \"Music\" to set sound volume to \(percent)")
        case .none:
            runAppleScriptAsync("set volume output volume \(percent)")
        }
    }

    func toggleMute() {
        if volume > 0.01 {
            lastVolumeBeforeMute = volume
            setVolume(0, forceImmediate: true)
        } else {
            setVolume(max(lastVolumeBeforeMute, 0.35), forceImmediate: true)
        }
    }

    func refreshNowPlaying() {
        if isAppRunning(bundleID: "com.spotify.client") {
            syncPlayerStateAsync(for: .spotify)
        } else if isAppRunning(bundleID: "com.apple.Music") {
            syncPlayerStateAsync(for: .appleMusic)
        }
    }

    /// Trae al frente (y desminimiza si aplica) la app de música actualmente activa.
    func openActivePlayerApp() {
        let target = activeOrRunningSource()
        let bundleID: String
        switch target {
        case .spotify:
            bundleID = "com.spotify.client"
        case .appleMusic:
            bundleID = "com.apple.Music"
        case .none:
            return
        }

        if let appURL = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) {
            let config = NSWorkspace.OpenConfiguration()
            config.activates = true
            NSWorkspace.shared.openApplication(at: appURL, configuration: config)
        } else if let runningApp = NSRunningApplication.runningApplications(withBundleIdentifier: bundleID).first {
            runningApp.activate()
        }
    }

    // MARK: - Sincronización AppleScript (sin bloquear UI)
    private func activeOrRunningSource() -> MusicPlayerSource {
        if source != .none { return source }
        if isAppRunning(bundleID: "com.spotify.client") { return .spotify }
        if isAppRunning(bundleID: "com.apple.Music") { return .appleMusic }
        return .none
    }

    private func isAppRunning(bundleID: String) -> Bool {
        !NSRunningApplication.runningApplications(withBundleIdentifier: bundleID).isEmpty
    }

    private func startAppWatcher() {
        appWatchTimer = Timer.scheduledTimer(withTimeInterval: 3.0, repeats: true) { [weak self] _ in
            Task { @MainActor in
                guard let self else { return }
                self.watchTickCount += 1

                if self.source == .spotify && !self.isAppRunning(bundleID: "com.spotify.client") {
                    self.clearMediaState()
                    return
                }
                if self.source == .appleMusic && !self.isAppRunning(bundleID: "com.apple.Music") {
                    self.clearMediaState()
                    return
                }

                // Respaldo ligero por si se perdió una notificación distribuida.
                if !self.isPlaying && self.watchTickCount % 2 == 0 {
                    if self.source != .none {
                        self.syncPlayerStateAsync(for: self.source)
                    } else {
                        self.refreshNowPlaying()
                    }
                }
            }
        }
    }

    private func clearMediaState() {
        source = .none
        title = ""
        artist = ""
        album = ""
        isPlaying = false
        duration = 0
        currentTime = 0
        artwork = nil
        lastArtworkKey = ""
        stopProgressTimer()
    }

    private func syncPlayerStateAsync(for player: MusicPlayerSource) {
        switch player {
        case .spotify:
            let script = """
            if application "Spotify" is running then
                tell application "Spotify"
                    if player state is stopped then return "STOPPED"
                    set tName to name of current track
                    set tArtist to artist of current track
                    set tAlbum to album of current track
                    set tDur to (duration of current track) / 1000
                    set tPos to player position
                    set tState to (player state as string)
                    set tArt to artwork url of current track
                    set tVol to sound volume
                    return tState & "||" & tName & "||" & tArtist & "||" & tAlbum & "||" & tDur & "||" & tPos & "||" & tArt & "||" & tVol
                end tell
            end if
            """
            evaluateScript(script) { [weak self] result in
                Task { @MainActor in
                    self?.applySyncResult(result, source: .spotify)
                }
            }

        case .appleMusic:
            let script = """
            if application "Music" is running then
                tell application "Music"
                    if player state is stopped then return "STOPPED"
                    set tName to name of current track
                    set tArtist to artist of current track
                    set tAlbum to album of current track
                    set tDur to duration of current track
                    set tPos to player position
                    set tState to (player state as string)
                    set tVol to sound volume
                    return tState & "||" & tName & "||" & tArtist & "||" & tAlbum & "||" & tDur & "||" & tPos & "||" & tVol
                end tell
            end if
            """
            evaluateScript(script) { [weak self] result in
                Task { @MainActor in
                    self?.applySyncResult(result, source: .appleMusic)
                    self?.fetchAppleMusicArtworkIfNeeded()
                }
            }

        case .none:
            break
        }
    }

    private func applySyncResult(_ raw: String?, source: MusicPlayerSource) {
        guard let raw, !raw.isEmpty else { return }
        if raw == "STOPPED" {
            if self.source == source {
                self.isPlaying = false
                stopProgressTimer()
            }
            return
        }

        let parts = raw.components(separatedBy: "||")
        guard parts.count >= 6 else { return }

        self.source = source
        self.isPlaying = parts[0].lowercased().contains("playing")
        self.title = parts[1]
        self.artist = parts[2]
        self.album = parts[3]
        self.duration = Double(parts[4].replacingOccurrences(of: ",", with: ".")) ?? self.duration
        if !self.isSeeking {
            self.currentTime = Double(parts[5].replacingOccurrences(of: ",", with: ".")) ?? self.currentTime
        }

        if source == .spotify {
            if parts.count >= 7 {
                fetchSpotifyArtworkIfNeeded(urlString: parts[6])
            }
            if parts.count >= 8, let vol = Double(parts[7].replacingOccurrences(of: ",", with: ".")) {
                self.volume = max(0, min(vol / 100.0, 1))
            }
        } else if source == .appleMusic {
            if parts.count >= 7, let vol = Double(parts[6].replacingOccurrences(of: ",", with: ".")) {
                self.volume = max(0, min(vol / 100.0, 1))
            }
        }

        updateProgressTimerState()
    }

    private func fetchSpotifyArtworkIfNeeded(urlString: String) {
        let key = "spotify:\(urlString)"
        guard !urlString.isEmpty, key != lastArtworkKey, let url = URL(string: urlString) else { return }
        lastArtworkKey = key

        Task.detached(priority: .utility) {
            guard let (data, _) = try? await URLSession.shared.data(from: url),
                  let image = NSImage(data: data) else { return }
            await MainActor.run { [weak self] in
                self?.artwork = image
            }
        }
    }

    private func fetchAppleMusicArtworkIfNeeded() {
        let key = "music:\(title)-\(album)"
        guard !title.isEmpty, key != lastArtworkKey else { return }
        lastArtworkKey = key

        Task.detached(priority: .utility) {
            let scriptSource = """
            tell application "Music"
                if (count of artworks of current track) > 0 then
                    return raw data of artwork 1 of current track
                end if
            end tell
            """
            var error: NSDictionary?
            guard let script = NSAppleScript(source: scriptSource) else { return }
            let descriptor = script.executeAndReturnError(&error)
            guard error == nil else { return }
            let data = descriptor.data
            guard !data.isEmpty, let image = NSImage(data: data) else { return }
            await MainActor.run { [weak self] in
                self?.artwork = image
            }
        }
    }

    // MARK: - Temporizador ligero de progreso
    private func updateProgressTimerState() {
        if isPlaying {
            if progressTimer == nil {
                progressTimer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
                    Task { @MainActor in
                        guard let self, self.isPlaying else { return }
                        if self.duration > 0 && !self.isSeeking {
                            self.currentTime = min(self.currentTime + 1.0, self.duration)
                        }
                        self.ticksSinceSync += 1
                        if self.ticksSinceSync >= 12 {
                            self.ticksSinceSync = 0
                            self.syncPlayerStateAsync(for: self.source)
                        }
                    }
                }
            }
        } else {
            stopProgressTimer()
        }
    }

    private func stopProgressTimer() {
        progressTimer?.invalidate()
        progressTimer = nil
    }

    private func runAppleScriptAsync(_ source: String, completion: (@Sendable () -> Void)? = nil) {
        DispatchQueue.global(qos: .userInitiated).async {
            var error: NSDictionary?
            let script = NSAppleScript(source: source)
            script?.executeAndReturnError(&error)
            completion?()
        }
    }

    private func evaluateScript(_ source: String, completion: @escaping @Sendable (String?) -> Void) {
        DispatchQueue.global(qos: .userInitiated).async {
            var error: NSDictionary?
            let script = NSAppleScript(source: source)
            let output = script?.executeAndReturnError(&error)
            completion(error == nil ? output?.stringValue : nil)
        }
    }
}
