import AppKit
import Combine
import Foundation

enum MusicPlayerSource: String, Sendable {
    case appleMusic = "Music"
    case spotify = "Spotify"
    case web = "Web"
    case none = ""
}

private struct SupportedBrowser: Sendable {
    let name: String
    let bundleID: String
    let isChromium: Bool
}

private struct WebMediaSite: Sendable {
    let name: String
    let urlPatterns: [String]
    let titleSuffixes: [String]
}

/// Controlador nativo de música para Apple Music, Spotify y sitios multimedia en navegadores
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
        duration > 0 && (source == .appleMusic || source == .spotify || (source == .web && webJSAvailable))
    }

    private static let supportedBrowsers: [SupportedBrowser] = [
        SupportedBrowser(name: "Safari", bundleID: "com.apple.Safari", isChromium: false),
        SupportedBrowser(name: "Google Chrome", bundleID: "com.google.Chrome", isChromium: true),
        SupportedBrowser(name: "Arc", bundleID: "company.thebrowser.Browser", isChromium: true),
        SupportedBrowser(name: "Brave Browser", bundleID: "com.brave.Browser", isChromium: true),
        SupportedBrowser(name: "Microsoft Edge", bundleID: "com.microsoft.edgemac", isChromium: true)
    ]

    private nonisolated static let supportedSites: [WebMediaSite] = [
        WebMediaSite(name: "YouTube Music", urlPatterns: ["music.youtube.com"], titleSuffixes: [" - YouTube Music"]),
        WebMediaSite(name: "YouTube", urlPatterns: ["youtube.com/watch", "youtube.com/shorts", "youtu.be/"], titleSuffixes: [" - YouTube"]),
        WebMediaSite(name: "Spotify Web", urlPatterns: ["open.spotify.com"], titleSuffixes: [" | Spotify", " - Spotify"]),
        WebMediaSite(name: "Twitch", urlPatterns: ["twitch.tv/"], titleSuffixes: [" - Twitch"]),
        WebMediaSite(name: "SoundCloud", urlPatterns: ["soundcloud.com/"], titleSuffixes: [" - SoundCloud", " | SoundCloud"]),
        WebMediaSite(name: "Netflix", urlPatterns: ["netflix.com/watch"], titleSuffixes: [" | Netflix", " - Netflix"]),
        WebMediaSite(name: "Prime Video", urlPatterns: ["primevideo.com/", "amazon.com/gp/video"], titleSuffixes: [" - Prime Video", " | Prime Video"]),
        WebMediaSite(name: "Disney+", urlPatterns: ["disneyplus.com/"], titleSuffixes: [" | Disney+", " - Disney+"]),
        WebMediaSite(name: "Max", urlPatterns: ["max.com/", "play.max.com/"], titleSuffixes: [" | Max", " - Max"]),
        WebMediaSite(name: "Vimeo", urlPatterns: ["vimeo.com/"], titleSuffixes: [" on Vimeo", " - Vimeo"]),
        WebMediaSite(name: "Kick", urlPatterns: ["kick.com/"], titleSuffixes: [" | Kick", " - Kick"]),
        WebMediaSite(name: "Apple Music Web", urlPatterns: ["music.apple.com/"], titleSuffixes: [" - Apple Music"])
    ]

    private var progressTimer: Timer?
    private var browserPollTimer: Timer?
    private var lastArtworkKey: String = ""
    private var lastWebURL: String = ""
    private var activeBrowser: SupportedBrowser?
    private var webJSAvailable: Bool = false
    private var lastVolumeBeforeMute: Double = 0.75
    private var lastVolumeDispatch: Date = .distantPast
    private var ticksSinceSync: Int = 0
    private var isPollingBrowsers: Bool = false
    private var observers: [NSObjectProtocol] = []

    init() {
        registerDistributedNotifications()
        refreshNowPlaying()
        startBrowserPolling()
    }

    deinit {
        for observer in observers {
            DistributedNotificationCenter.default().removeObserver(observer)
        }
        progressTimer?.invalidate()
        browserPollTimer?.invalidate()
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

        if target == .web {
            isPlaying.toggle()
            updateProgressTimerState()
            controlWebMedia(action: .playPause)
            return
        }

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

        if target == .web {
            controlWebMedia(action: .next)
            return
        }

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

        if target == .web {
            controlWebMedia(action: .previous)
            return
        }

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

        switch source {
        case .spotify:
            let pos = String(format: "%.2f", clamped)
            runAppleScriptAsync("tell application \"Spotify\" to set player position to \(pos)")
        case .appleMusic:
            let pos = String(format: "%.2f", clamped)
            runAppleScriptAsync("tell application \"Music\" to set player position to \(pos)")
        case .web:
            guard webJSAvailable else { return }
            let pos = String(format: "%.2f", clamped)
            let js = "(function(){\(Self.pickActiveMediaJS)var v=pick();if(v){v.currentTime=\(pos);return 'OK';}return 'NO';})()"
            runWebJavaScript(js)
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
        case .web:
            if webJSAvailable {
                let volStr = String(format: "%.2f", clamped)
                let js = "(function(){\(Self.pickActiveMediaJS)var v=pick();if(v){v.volume=\(volStr);v.muted=(\(volStr)==0);return 'OK';}return 'NO';})()"
                runWebJavaScript(js)
            } else {
                runAppleScriptAsync("set volume output volume \(percent)")
            }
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
        } else {
            syncWebMediaFromBrowsersAsync()
        }
    }

    /// Trae al frente (y desminimiza si aplica) la app de música o navegador actualmente activo.
    func openActivePlayerApp() {
        let target = activeOrRunningSource()
        let bundleID: String
        switch target {
        case .spotify:
            bundleID = "com.spotify.client"
        case .appleMusic:
            bundleID = "com.apple.Music"
        case .web:
            bundleID = activeBrowser?.bundleID ?? "com.apple.Safari"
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

        case .web:
            syncWebMediaFromBrowsersAsync()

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

    // MARK: - Detección y Control de Sitios Multimedia en Navegadores
    private func startBrowserPolling() {
        browserPollTimer = Timer.scheduledTimer(withTimeInterval: 2.5, repeats: true) { [weak self] _ in
            Task { @MainActor in
                guard let self else { return }
                let nativePlaying = (self.source == .appleMusic || self.source == .spotify) && self.isPlaying
                if !nativePlaying {
                    self.syncWebMediaFromBrowsersAsync()
                }
            }
        }
    }

    private func syncWebMediaFromBrowsersAsync() {
        guard !isPollingBrowsers else { return }
        let runningBrowsers = Self.supportedBrowsers.filter { isAppRunning(bundleID: $0.bundleID) }
        guard !runningBrowsers.isEmpty else {
            clearWebMediaIfNeeded()
            return
        }

        isPollingBrowsers = true
        DispatchQueue.global(qos: .utility).async { [weak self] in
            var foundResult: (browser: SupportedBrowser, title: String, url: String, jsInfo: String, sysVol: Double?)?

            for browser in runningBrowsers {
                let scriptSource = Self.browserInspectScript(for: browser)
                var error: NSDictionary?
                if let script = NSAppleScript(source: scriptSource),
                   let output = script.executeAndReturnError(&error).stringValue,
                   !output.isEmpty,
                   error == nil {
                    let parts = output.components(separatedBy: "||")
                    if parts.count >= 2, !parts[1].isEmpty {
                        let jsInfo = parts.count >= 3 ? parts[2] : ""
                        let sysVol: Double? = parts.count >= 4 ? Double(parts[3].replacingOccurrences(of: ",", with: ".")) : nil
                        foundResult = (browser, parts[0], parts[1], jsInfo, sysVol)
                        break
                    }
                }
            }

            Task { @MainActor [weak self] in
                guard let self else { return }
                self.isPollingBrowsers = false
                if let found = foundResult {
                    self.applyWebMediaResult(
                        browser: found.browser,
                        rawTitle: found.title,
                        urlString: found.url,
                        jsInfo: found.jsInfo,
                        systemVolume: found.sysVol
                    )
                } else {
                    self.clearWebMediaIfNeeded()
                }
            }
        }
    }

    private nonisolated static let pickActiveMediaJS = "var pick=function(){var l=[].slice.call(document.querySelectorAll('video,audio'));if(!l.length)return null;var s=document.querySelector('ytd-reel-video-renderer[is-active] video,#shorts-player video');if(s&&(s.currentSrc||s.readyState>0))return s;var b=null,bs=-1,vw=window.innerWidth||0,vh=window.innerHeight||0;for(var i=0;i<l.length;i++){var v=l[i];if(!v.currentSrc&&!v.src&&v.readyState===0)continue;var r=v.getBoundingClientRect();var ix=Math.max(0,Math.min(r.right,vw)-Math.max(r.left,0));var iy=Math.max(0,Math.min(r.bottom,vh)-Math.max(r.top,0));var sc=(!v.paused&&!v.ended?100:0)+(ix*iy>0?50:0)+(v.duration>0?10:0);if(sc>bs){bs=sc;b=v;}}return b||l[0];};"

    private nonisolated static func urlMatchCondition() -> String {
        let allPatterns = supportedSites.flatMap(\.urlPatterns)
        return allPatterns.map { "u contains \"\($0)\"" }.joined(separator: " or ")
    }

    private nonisolated static func browserInspectScript(for browser: SupportedBrowser) -> String {
        let condition = urlMatchCondition()
        let jsSnippet = "(function(){\(pickActiveMediaJS)var v=pick();var m=document.querySelector('meta[property=og:image]');var art=m?m.content:'';if(!v)return '';return (v.paused?'paused':'playing')+'|'+(isFinite(v.duration)?v.duration:0)+'|'+(isFinite(v.currentTime)?v.currentTime:0)+'|'+(v.muted?0:v.volume)+'|'+art;})()"

        if browser.isChromium {
            return """
            tell application "\(browser.name)"
                if (count of windows) = 0 then return ""
                set targetTab to missing value
                try
                    set t to active tab of front window
                    set u to URL of t
                    if \(condition) then
                        set targetTab to t
                    end if
                end try
                if targetTab is missing value then
                    repeat with w in windows
                        repeat with t in tabs of w
                            set u to URL of t
                            if \(condition) then
                                set targetTab to t
                                exit repeat
                            end if
                        end repeat
                        if targetTab is not missing value then exit repeat
                    end repeat
                end if
                if targetTab is missing value then return ""
                set tName to title of targetTab
                set tURL to URL of targetTab
                set jsInfo to ""
                try
                    set jsInfo to execute targetTab javascript "\(jsSnippet)"
                end try
                set sysVol to output volume of (get volume settings)
                return tName & "||" & tURL & "||" & jsInfo & "||" & sysVol
            end tell
            """
        } else {
            return """
            tell application "\(browser.name)"
                if (count of windows) = 0 then return ""
                set targetTab to missing value
                try
                    set t to current tab of front window
                    set u to URL of t
                    if \(condition) then
                        set targetTab to t
                    end if
                end try
                if targetTab is missing value then
                    repeat with w in windows
                        repeat with t in tabs of w
                            set u to URL of t
                            if \(condition) then
                                set targetTab to t
                                exit repeat
                            end if
                        end repeat
                        if targetTab is not missing value then exit repeat
                    end repeat
                end if
                if targetTab is missing value then return ""
                set tName to name of targetTab
                set tURL to URL of targetTab
                set jsInfo to ""
                try
                    set jsInfo to do JavaScript "\(jsSnippet)" in targetTab
                end try
                set sysVol to output volume of (get volume settings)
                return tName & "||" & tURL & "||" & jsInfo & "||" & sysVol
            end tell
            """
        }
    }

    private func applyWebMediaResult(
        browser: SupportedBrowser,
        rawTitle: String,
        urlString: String,
        jsInfo: String,
        systemVolume: Double?
    ) {
        if (source == .appleMusic || source == .spotify) && isPlaying { return }

        let site = Self.supportedSites.first { site in
            site.urlPatterns.contains { urlString.contains($0) }
        }
        let siteName = site?.name ?? "Web"
        let cleanedTitle = cleanWebTitle(rawTitle, site: site)
        guard !cleanedTitle.isEmpty else { return }

        let isNewMedia = (urlString != lastWebURL) || (source != .web)
        source = .web
        activeBrowser = browser
        title = cleanedTitle
        artist = "\(siteName) • \(browser.name)"
        album = browser.name

        var ogImageURL: String = ""
        if !jsInfo.isEmpty {
            let jsParts = jsInfo.components(separatedBy: "|")
            if jsParts.count >= 4 {
                webJSAvailable = true
                isPlaying = (jsParts[0] == "playing")
                duration = Double(jsParts[1].replacingOccurrences(of: ",", with: ".")) ?? 0
                if !isSeeking {
                    currentTime = Double(jsParts[2].replacingOccurrences(of: ",", with: ".")) ?? 0
                }
                if let vol = Double(jsParts[3].replacingOccurrences(of: ",", with: ".")) {
                    volume = max(0, min(vol, 1))
                }
                if jsParts.count >= 5 {
                    ogImageURL = jsParts[4]
                }
            }
        } else {
            webJSAvailable = false
            if isNewMedia {
                isPlaying = true
                duration = 0
                currentTime = 0
            }
            if let systemVolume {
                volume = max(0, min(systemVolume / 100.0, 1))
            }
        }

        lastWebURL = urlString

        if let videoID = extractYouTubeVideoID(from: urlString) {
            fetchWebThumbnailIfNeeded(
                key: "yt:\(videoID)",
                urlString: "https://i.ytimg.com/vi/\(videoID)/hqdefault.jpg"
            )
        } else if !ogImageURL.isEmpty {
            fetchWebThumbnailIfNeeded(key: "web:\(ogImageURL)", urlString: ogImageURL)
        } else if isNewMedia {
            artwork = nil
            lastArtworkKey = ""
        }

        updateProgressTimerState()
    }

    private func clearWebMediaIfNeeded() {
        guard source == .web else { return }
        source = .none
        title = ""
        artist = ""
        album = ""
        isPlaying = false
        duration = 0
        currentTime = 0
        artwork = nil
        lastArtworkKey = ""
        lastWebURL = ""
        activeBrowser = nil
        webJSAvailable = false
        stopProgressTimer()
    }

    private func cleanWebTitle(_ raw: String, site: WebMediaSite?) -> String {
        var result = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if let suffixes = site?.titleSuffixes {
            for suffix in suffixes where result.hasSuffix(suffix) {
                result = String(result.dropLast(suffix.count))
                break
            }
        }
        if result.hasPrefix("▶ ") {
            result = String(result.dropFirst(2))
        }
        return result.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private func extractYouTubeVideoID(from urlString: String) -> String? {
        guard urlString.contains("youtube.com") || urlString.contains("youtu.be"),
              let url = URL(string: urlString) else { return nil }
        if let components = URLComponents(url: url, resolvingAgainstBaseURL: false),
           let v = components.queryItems?.first(where: { $0.name == "v" })?.value,
           !v.isEmpty {
            return v
        }
        let pathParts = url.pathComponents.filter { $0 != "/" }
        if url.host?.contains("youtu.be") == true, let first = pathParts.first {
            return first
        }
        if let idx = pathParts.firstIndex(where: { $0 == "shorts" || $0 == "live" }),
           pathParts.indices.contains(idx + 1) {
            return pathParts[idx + 1]
        }
        return nil
    }

    private enum WebControlAction {
        case playPause
        case next
        case previous
    }

    private func controlWebMedia(action: WebControlAction) {
        let jsCommand: String
        let mediaKey: Int32
        switch action {
        case .playPause:
            jsCommand = "(function(){\(Self.pickActiveMediaJS)var v=pick();if(!v)return 'NO';if(v.paused){v.play();}else{v.pause();}return 'OK';})()"
            mediaKey = 16 // NX_KEYTYPE_PLAY
        case .next:
            jsCommand = "(function(){var b=document.querySelector('.ytp-next-button,[data-testid=control-button-skip-forward]');if(b){b.click();return 'OK';}return 'NO';})()"
            mediaKey = 17 // NX_KEYTYPE_NEXT
        case .previous:
            jsCommand = "(function(){\(Self.pickActiveMediaJS)var v=pick();if(v&&v.currentTime>3){v.currentTime=0;return 'OK';}var b=document.querySelector('.ytp-prev-button,[data-testid=control-button-skip-back]');if(b){b.click();return 'OK';}history.back();return 'OK';})()"
            mediaKey = 18 // NX_KEYTYPE_PREVIOUS
        }

        runWebJavaScript(jsCommand) { [weak self] ok in
            if ok {
                Task { @MainActor in
                    try? await Task.sleep(nanoseconds: 250_000_000)
                    self?.syncWebMediaFromBrowsersAsync()
                }
            } else {
                self?.sendSystemMediaKey(mediaKey)
                if action != .playPause {
                    Task { @MainActor in
                        try? await Task.sleep(nanoseconds: 450_000_000)
                        self?.syncWebMediaFromBrowsersAsync()
                    }
                }
            }
        }
    }

    private func runWebJavaScript(_ jsCommand: String, completion: (@Sendable (Bool) -> Void)? = nil) {
        let browser = activeBrowser ?? Self.supportedBrowsers.first { isAppRunning(bundleID: $0.bundleID) }
        guard let browser else {
            completion?(false)
            return
        }

        let condition = Self.urlMatchCondition()
        let scriptSource: String
        if browser.isChromium {
            scriptSource = """
            tell application "\(browser.name)"
                repeat with w in windows
                    repeat with t in tabs of w
                        set u to URL of t
                        if \(condition) then
                            return execute t javascript "\(jsCommand)"
                        end if
                    end repeat
                end repeat
            end tell
            """
        } else {
            scriptSource = """
            tell application "\(browser.name)"
                repeat with w in windows
                    repeat with t in tabs of w
                        set u to URL of t
                        if \(condition) then
                            return do JavaScript "\(jsCommand)" in t
                        end if
                    end repeat
                end repeat
            end tell
            """
        }

        evaluateScript(scriptSource) { result in
            completion?(result == "OK")
        }
    }

    private nonisolated func sendSystemMediaKey(_ key: Int32) {
        func postKeyEvent(down: Bool) {
            let flags = NSEvent.ModifierFlags(rawValue: down ? 0xa00 : 0xb00)
            let data1 = Int((key << 16) | (down ? 0xa00 : 0xb00))
            let event = NSEvent.otherEvent(
                with: .systemDefined,
                location: .zero,
                modifierFlags: flags,
                timestamp: 0,
                windowNumber: 0,
                context: nil,
                subtype: 8,
                data1: data1,
                data2: -1
            )
            event?.cgEvent?.post(tap: .cghidEventTap)
        }
        postKeyEvent(down: true)
        postKeyEvent(down: false)
    }

    private func fetchWebThumbnailIfNeeded(key: String, urlString: String) {
        guard key != lastArtworkKey, let url = URL(string: urlString) else { return }
        lastArtworkKey = key

        Task.detached(priority: .utility) {
            guard let (data, _) = try? await URLSession.shared.data(from: url),
                  let image = NSImage(data: data) else { return }
            await MainActor.run { [weak self] in
                guard self?.lastArtworkKey == key else { return }
                self?.artwork = image
            }
        }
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
