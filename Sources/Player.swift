import Foundation
import AVFoundation
import MediaPlayer
import UIKit

/// Holds the latest left/right levels from the audio thread, for the VU meters.
final class Meter: @unchecked Sendable {
    private let lock = NSLock()
    private var rms: (Float, Float) = (0, 0)
    private var peak: (Float, Float) = (0, 0)
    private var stamp: CFTimeInterval = 0

    func ingest(_ buf: AVAudioPCMBuffer) {
        guard let data = buf.floatChannelData else { return }
        let n = Int(buf.frameLength)
        guard n > 0 else { return }
        let chans = Int(buf.format.channelCount)
        var r: [Float] = [0, 0], p: [Float] = [0, 0]
        for c in 0..<min(2, chans) {
            let ptr = data[c]
            var sum: Float = 0, pk: Float = 0
            for i in 0..<n {
                let v = ptr[i]
                sum += v * v
                let a = abs(v)
                if a > pk { pk = a }
            }
            r[c] = (sum / Float(n)).squareRoot()
            p[c] = pk
        }
        if chans == 1 { r[1] = r[0]; p[1] = p[0] }
        lock.lock()
        rms = (r[0], r[1]); peak = (p[0], p[1]); stamp = CACurrentMediaTime()
        lock.unlock()
    }

    /// Levels in dBFS, or silence if nothing has played for a moment.
    func read() -> (l: Float, r: Float, peakL: Float, peakR: Float) {
        lock.lock(); defer { lock.unlock() }
        if CACurrentMediaTime() - stamp > 0.35 { return (-90, -90, -90, -90) }
        func db(_ x: Float) -> Float { x > 0 ? 20 * log10(x) : -90 }
        return (db(rms.0), db(rms.1), db(peak.0), db(peak.1))
    }

    static func install(on mixer: AVAudioMixerNode, meter: Meter) {
        mixer.removeTap(onBus: 0)
        mixer.installTap(onBus: 0, bufferSize: 1024, format: nil) { buf, _ in meter.ingest(buf) }
    }
}

@MainActor
final class Player: ObservableObject {
    enum RepeatMode { case off, all, one }

    @Published private(set) var queue: [Track] = []
    @Published private(set) var index = -1
    @Published private(set) var isPlaying = false
    @Published private(set) var shuffle = false
    @Published var repeatMode: RepeatMode = .off
    @Published private(set) var outputName = "iPhone Speaker"
    @Published private(set) var outputIsDAC = false
    @Published private(set) var outputRate: Double = 48_000
    @Published private(set) var artwork: UIImage?
    @Published var errorMessage: String?

    var current: Track? { queue.indices.contains(index) ? queue[index] : nil }
    var rateMatched: Bool {
        guard let t = current else { return false }
        return abs(outputRate - t.sampleRate) < 1
    }

    let meter = Meter()
    private let engine = AVAudioEngine()
    private let node = AVAudioPlayerNode()
    private var file: AVAudioFile?
    private var startFrame: AVAudioFramePosition = 0
    private var generation = 0
    private var pausedAt: Double = 0
    private var original: [Track] = []
    private var observers: [NSObjectProtocol] = []

    init() {
        engine.attach(node)
        let s = AVAudioSession.sharedInstance()
        try? s.setCategory(.playback, mode: .default, options: [])
        setupRemote()
        observe()
        refreshRoute()
    }

    // MARK: - Public controls

    func play(_ tracks: [Track], startAt i: Int) {
        guard tracks.indices.contains(i) else { return }
        original = tracks
        if shuffle {
            var rest = tracks; let first = rest.remove(at: i)
            queue = [first] + rest.shuffled(); index = 0
        } else {
            queue = tracks; index = i
        }
        load(queue[index], at: 0, autoplay: true)
    }

    func toggle() { isPlaying ? pause() : resume() }

    func resume() {
        guard current != nil else { return }
        if file == nil || !engine.isRunning {
            if let t = current { load(t, at: pausedAt, autoplay: true) }
            return
        }
        node.play()
        isPlaying = true
        updateNowPlaying()
    }

    func pause() {
        guard isPlaying else { return }
        pausedAt = currentTime
        node.pause()
        isPlaying = false
        updateNowPlaying()
    }

    func next() { advance(byUser: true) }

    func previous() {
        if currentTime > 3 || index <= 0 { seek(to: 0); return }
        index -= 1
        load(queue[index], at: 0, autoplay: true)
    }

    func jump(to i: Int) {
        guard queue.indices.contains(i) else { return }
        index = i
        load(queue[i], at: 0, autoplay: true)
    }

    func toggleShuffle() {
        shuffle.toggle()
        guard let cur = current else { return }
        if shuffle {
            var rest = queue; rest.remove(at: index)
            queue = [cur] + rest.shuffled(); index = 0
        } else if !original.isEmpty {
            queue = original
            index = original.firstIndex(where: { $0.id == cur.id }) ?? 0
        }
    }

    func cycleRepeat() {
        switch repeatMode { case .off: repeatMode = .all; case .all: repeatMode = .one; case .one: repeatMode = .off }
    }

    var currentTime: Double {
        guard let f = file else { return pausedAt }
        if !isPlaying { return pausedAt }
        let base = Double(startFrame) / f.processingFormat.sampleRate
        if let nt = node.lastRenderTime, nt.isSampleTimeValid, let pt = node.playerTime(forNodeTime: nt) {
            return min(base + Double(pt.sampleTime) / pt.sampleRate, current?.duration ?? .infinity)
        }
        return base
    }

    func seek(to t: Double) {
        guard let f = file else { pausedAt = t; return }
        let wasPlaying = isPlaying
        generation += 1
        node.stop()
        let sr = f.processingFormat.sampleRate
        startFrame = max(0, min(AVAudioFramePosition(t * sr), f.length - 1))
        schedule()
        if wasPlaying { node.play() } else { pausedAt = t }
        updateNowPlaying()
    }

    // MARK: - Engine

    private func load(_ t: Track, at time: Double, autoplay: Bool) {
        generation += 1
        node.stop()
        let f: AVAudioFile
        do { f = try AVAudioFile(forReading: t.url) } catch {
            errorMessage = "Can’t play \(t.title). The file may be damaged or in a format iPhone doesn’t support."
            isPlaying = false
            return
        }
        file = f

        // Ask iOS to run the output (your USB DAC) at the file's own sample rate.
        let s = AVAudioSession.sharedInstance()
        engine.stop()
        if abs(s.sampleRate - f.fileFormat.sampleRate) >= 1 {
            try? s.setActive(false)
        }
        try? s.setPreferredSampleRate(f.fileFormat.sampleRate)
        try? s.setActive(true)

        engine.disconnectNodeOutput(node)
        engine.connect(node, to: engine.mainMixerNode, format: f.processingFormat)
        let out = engine.outputNode.outputFormat(forBus: 0)
        if out.sampleRate > 0 {
            engine.connect(engine.mainMixerNode, to: engine.outputNode, format: out)
        }
        Meter.install(on: engine.mainMixerNode, meter: meter)
        engine.prepare()
        do { try engine.start() } catch {
            errorMessage = "Audio output isn’t available right now."
            isPlaying = false
            return
        }

        let sr = f.processingFormat.sampleRate
        startFrame = max(0, min(AVAudioFramePosition(time * sr), max(0, f.length - 1)))
        schedule()
        refreshRoute()
        if autoplay {
            node.play()
            isPlaying = true
        } else {
            isPlaying = false
            pausedAt = time
        }
        updateNowPlaying()
        artwork = nil
        Task {
            let img = await ArtCache.shared.image(for: t, maxPixel: 1000)
            if self.current?.id == t.id { self.artwork = img; self.updateNowPlaying() }
        }
    }

    private func schedule() {
        guard let f = file else { return }
        let remaining = f.length - startFrame
        guard remaining > 0 else { return }
        let gen = generation
        node.scheduleSegment(f, startingFrame: startFrame, frameCount: AVAudioFrameCount(remaining), at: nil,
                             completionCallbackType: .dataPlayedBack) { [weak self] _ in
            Task { @MainActor in self?.finished(gen) }
        }
    }

    private func finished(_ gen: Int) {
        guard gen == generation else { return }
        if repeatMode == .one, let t = current { load(t, at: 0, autoplay: true); return }
        advance(byUser: false)
    }

    private func advance(byUser: Bool) {
        guard !queue.isEmpty else { return }
        if index + 1 < queue.count {
            index += 1
        } else if repeatMode != .off || byUser {
            index = 0
            if repeatMode == .off {   // end of the list: stop at the top
                if let t = current { load(t, at: 0, autoplay: false) }
                return
            }
        } else {
            isPlaying = false
            pausedAt = 0
            if let t = current { load(t, at: 0, autoplay: false) }
            return
        }
        load(queue[index], at: 0, autoplay: true)
    }

    // MARK: - Output route

    private func refreshRoute() {
        let s = AVAudioSession.sharedInstance()
        outputRate = s.sampleRate
        guard let port = s.currentRoute.outputs.first else { outputName = "No output"; outputIsDAC = false; return }
        outputIsDAC = port.portType == .usbAudio
        switch port.portType {
        case .builtInSpeaker: outputName = "iPhone Speaker"
        case .builtInReceiver: outputName = "iPhone"
        case .headphones: outputName = "Headphones"
        default: outputName = port.portName
        }
    }

    private func observe() {
        let nc = NotificationCenter.default
        let s = AVAudioSession.sharedInstance()
        observers.append(nc.addObserver(forName: AVAudioSession.routeChangeNotification, object: s, queue: .main) { [weak self] n in
            let raw = n.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt ?? 0
            let reason = AVAudioSession.RouteChangeReason(rawValue: raw)
            Task { @MainActor in
                guard let self else { return }
                if reason == .oldDeviceUnavailable { self.pause() }   // DAC or headphones unplugged
                self.refreshRoute()
                // A new DAC: reopen so the output follows the file's sample rate.
                if reason == .newDeviceAvailable, let t = self.current {
                    let was = self.isPlaying, at = self.currentTime
                    self.load(t, at: at, autoplay: was)
                }
            }
        })
        observers.append(nc.addObserver(forName: AVAudioSession.interruptionNotification, object: s, queue: .main) { [weak self] n in
            let type = AVAudioSession.InterruptionType(rawValue: n.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt ?? 0)
            let opts = AVAudioSession.InterruptionOptions(rawValue: n.userInfo?[AVAudioSessionInterruptionOptionKey] as? UInt ?? 0)
            Task { @MainActor in
                guard let self else { return }
                if type == .began { self.pause() }
                else if type == .ended, opts.contains(.shouldResume) { self.resume() }
            }
        })
        observers.append(nc.addObserver(forName: .AVAudioEngineConfigurationChange, object: engine, queue: .main) { [weak self] _ in
            Task { @MainActor in
                guard let self, let t = self.current else { return }
                let was = self.isPlaying, at = self.isPlaying ? self.currentTime : self.pausedAt
                self.load(t, at: at, autoplay: was)
            }
        })
    }

    // MARK: - Lock screen & Control Center

    private func setupRemote() {
        let c = MPRemoteCommandCenter.shared()
        c.playCommand.addTarget { [weak self] _ in Task { @MainActor in self?.resume() }; return .success }
        c.pauseCommand.addTarget { [weak self] _ in Task { @MainActor in self?.pause() }; return .success }
        c.togglePlayPauseCommand.addTarget { [weak self] _ in Task { @MainActor in self?.toggle() }; return .success }
        c.nextTrackCommand.addTarget { [weak self] _ in Task { @MainActor in self?.next() }; return .success }
        c.previousTrackCommand.addTarget { [weak self] _ in Task { @MainActor in self?.previous() }; return .success }
        c.changePlaybackPositionCommand.addTarget { [weak self] e in
            guard let e = e as? MPChangePlaybackPositionCommandEvent else { return .commandFailed }
            let t = e.positionTime
            Task { @MainActor in self?.seek(to: t) }
            return .success
        }
    }

    private func updateNowPlaying() {
        guard let t = current else { MPNowPlayingInfoCenter.default().nowPlayingInfo = nil; return }
        var info: [String: Any] = [
            MPMediaItemPropertyTitle: t.title,
            MPMediaItemPropertyArtist: t.artist,
            MPMediaItemPropertyAlbumTitle: t.album,
            MPMediaItemPropertyPlaybackDuration: t.duration,
            MPNowPlayingInfoPropertyElapsedPlaybackTime: currentTime,
            MPNowPlayingInfoPropertyPlaybackRate: isPlaying ? 1.0 : 0.0,
        ]
        if let img = artwork {
            info[MPMediaItemPropertyArtwork] = MPMediaItemArtwork(boundsSize: img.size) { _ in img }
        }
        MPNowPlayingInfoCenter.default().nowPlayingInfo = info
    }
}
