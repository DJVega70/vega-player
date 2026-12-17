import SwiftUI

// MARK: - Mini player

struct MiniPlayer: View {
    @EnvironmentObject var player: Player
    let open: () -> Void

    var body: some View {
        if let t = player.current {
            VStack(spacing: 0) {
                HStack(spacing: 12) {
                    ArtView(track: t, size: 46, corner: 2)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(t.title).font(.system(size: 14, weight: .medium)).foregroundStyle(Theme.ink).lineLimit(1)
                        HStack(spacing: 6) {
                            Text(t.artist).font(.system(size: 12)).foregroundStyle(Theme.mute).lineLimit(1)
                            QualityBadge(track: t)
                        }
                    }
                    Spacer(minLength: 4)
                    Button { player.toggle() } label: {
                        Image(systemName: player.isPlaying ? "pause.fill" : "play.fill").font(.system(size: 20))
                            .frame(width: 42, height: 42)
                    }
                    Button { player.next() } label: {
                        Image(systemName: "forward.fill").font(.system(size: 17)).frame(width: 36, height: 42)
                    }
                }
                .foregroundStyle(Theme.ink)
                .padding(.horizontal, 10).padding(.vertical, 8)
                TimelineView(.periodic(from: .now, by: 0.5)) { _ in
                    GeometryReader { g in
                        let f = t.duration > 0 ? min(1, player.currentTime / t.duration) : 0
                        Rectangle().fill(Theme.goldGradient).frame(width: g.size.width * f)
                    }
                    .frame(height: 2)
                }
            }
            .background(RoundedRectangle(cornerRadius: 8).fill(Theme.panel))
            .overlay(RoundedRectangle(cornerRadius: 8).stroke(Theme.gold.opacity(0.25), lineWidth: 1))
            .clipShape(RoundedRectangle(cornerRadius: 8))
            .shadow(color: .black.opacity(0.7), radius: 18, y: 8)
            .contentShape(Rectangle())
            .onTapGesture(perform: open)
        }
    }
}

// MARK: - Now playing

struct NowPlayingView: View {
    @EnvironmentObject var player: Player
    @Environment(\.dismiss) private var dismiss
    @State private var scrub: Double?
    @State private var showQueue = false

    var body: some View {
        GeometryReader { geo in
            let art = max(150, min(geo.size.width - 110, geo.size.height * 0.30))
            ZStack {
                Theme.bg.ignoresSafeArea()
                RadialGradient(colors: [Theme.gold.opacity(0.10), .clear], center: .top, startRadius: 0, endRadius: geo.size.height * 0.6)
                    .ignoresSafeArea()
                VStack(spacing: 0) {
                    topBar
                    VUPair(meter: player.meter, active: player.isPlaying)
                        .frame(height: min(150, geo.size.height * 0.17))
                        .padding(.horizontal, 18)
                        .padding(.top, 6)
                    Spacer(minLength: 10)
                    ArtView(track: player.current, size: art, corner: 4)
                        .shadow(color: .black.opacity(0.8), radius: 30, y: 18)
                    Spacer(minLength: 10)
                    titles
                    readout.padding(.top, 14)
                    seekBar.padding(.top, 14)
                    controls.padding(.top, 8)
                    Spacer(minLength: 8)
                }
                .padding(.bottom, 8)
            }
        }
        .sheet(isPresented: $showQueue) { QueueSheet().presentationDetents([.medium, .large]) }
    }

    private var topBar: some View {
        HStack {
            Button { dismiss() } label: { Image(systemName: "chevron.down").font(.system(size: 18, weight: .medium)).frame(width: 44, height: 44) }
            Spacer()
            VStack(spacing: 2) {
                Text("Now Playing").smallCaps()
                Text(player.current?.album ?? "").font(.serif(13)).foregroundStyle(Theme.ink).lineLimit(1)
            }
            Spacer()
            Button { showQueue = true } label: { Image(systemName: "list.bullet").font(.system(size: 17)).frame(width: 44, height: 44) }
        }
        .foregroundStyle(Theme.gold)
        .padding(.horizontal, 10)
    }

    private var titles: some View {
        VStack(spacing: 4) {
            Text(player.current?.title ?? "Nothing playing").font(.serif(24)).foregroundStyle(Theme.ink).lineLimit(1)
            Text(player.current?.artist ?? "").font(.system(size: 15)).foregroundStyle(Theme.gold).lineLimit(1)
        }
        .padding(.horizontal, 28)
    }

    /// DAP-style display: what the file is, and what the output is running at.
    private var readout: some View {
        VStack(spacing: 8) {
            HStack {
                Text("Source").smallCaps()
                Spacer()
                Text(player.current?.qualityLong ?? "—").font(.system(size: 13, weight: .medium).monospacedDigit()).foregroundStyle(Theme.ink)
            }
            HStack {
                Text("Output").smallCaps()
                Spacer()
                Image(systemName: player.outputIsDAC ? "cable.connector" : "speaker.wave.2").font(.system(size: 11)).foregroundStyle(Theme.mute)
                Text("\(player.outputName) · \(Track.khzString(player.outputRate)) kHz")
                    .font(.system(size: 13, weight: .medium).monospacedDigit()).foregroundStyle(Theme.ink).lineLimit(1)
                Circle().fill(player.rateMatched ? Theme.gold : Theme.mute.opacity(0.5)).frame(width: 7, height: 7)
                    .shadow(color: player.rateMatched ? Theme.gold : .clear, radius: 4)
                Text(player.rateMatched ? "Native" : "Resampled").font(.system(size: 10, weight: .semibold)).tracking(1)
                    .foregroundStyle(player.rateMatched ? Theme.gold : Theme.mute)
            }
        }
        .padding(.horizontal, 14).padding(.vertical, 11)
        .background(RoundedRectangle(cornerRadius: 6).fill(Theme.panel))
        .overlay(RoundedRectangle(cornerRadius: 6).stroke(Theme.line, lineWidth: 1))
        .padding(.horizontal, 22)
    }

    private var seekBar: some View {
        TimelineView(.periodic(from: .now, by: 0.25)) { _ in
            let dur = max(1, player.current?.duration ?? 1)
            let pos = scrub ?? player.currentTime
            VStack(spacing: 4) {
                Slider(value: Binding(get: { min(pos, dur) }, set: { scrub = $0 }), in: 0...dur, onEditingChanged: { editing in
                    if !editing, let s = scrub { player.seek(to: s); scrub = nil }
                })
                .tint(Theme.gold)
                HStack {
                    Text(fmtTime(pos)); Spacer(); Text("-" + fmtTime(max(0, dur - pos)))
                }
                .font(.system(size: 11).monospacedDigit()).foregroundStyle(Theme.mute)
            }
            .padding(.horizontal, 24)
        }
    }

    private var controls: some View {
        HStack {
            Button { player.toggleShuffle() } label: {
                Image(systemName: "shuffle").font(.system(size: 17)).foregroundStyle(player.shuffle ? Theme.gold : Theme.mute)
            }
            Spacer()
            Button { player.previous() } label: { Image(systemName: "backward.fill").font(.system(size: 26)) }
            Spacer()
            Button { player.toggle() } label: {
                ZStack {
                    Circle().fill(Theme.goldGradient).frame(width: 76, height: 76)
                        .shadow(color: Theme.gold.opacity(0.35), radius: 16)
                    Image(systemName: player.isPlaying ? "pause.fill" : "play.fill").font(.system(size: 30))
                        .foregroundStyle(.black).offset(x: player.isPlaying ? 0 : 2)
                }
            }
            Spacer()
            Button { player.next() } label: { Image(systemName: "forward.fill").font(.system(size: 26)) }
            Spacer()
            Button { player.cycleRepeat() } label: {
                Image(systemName: player.repeatMode == .one ? "repeat.1" : "repeat").font(.system(size: 17))
                    .foregroundStyle(player.repeatMode == .off ? Theme.mute : Theme.gold)
            }
        }
        .foregroundStyle(Theme.ink)
        .padding(.horizontal, 30)
    }
}

extension Track {
    static func khzString(_ rate: Double) -> String {
        let k = rate / 1000
        return k.truncatingRemainder(dividingBy: 1) == 0 ? String(Int(k)) : String(format: "%.1f", k)
    }
}

struct QueueSheet: View {
    @EnvironmentObject var player: Player
    var body: some View {
        ZStack {
            Theme.panel.ignoresSafeArea()
            VStack(alignment: .leading, spacing: 0) {
                Text("Up Next").font(.serif(22)).foregroundStyle(Theme.ink).padding(20)
                ScrollViewReader { proxy in
                    ScrollView {
                        LazyVStack(spacing: 0) {
                            ForEach(Array(player.queue.enumerated()), id: \.offset) { i, t in
                                Button { player.jump(to: i) } label: {
                                    HStack(spacing: 12) {
                                        ArtView(track: t, size: 40, corner: 2)
                                        VStack(alignment: .leading, spacing: 2) {
                                            Text(t.title).font(.system(size: 14, weight: .medium))
                                                .foregroundStyle(i == player.index ? Theme.gold : (i < player.index ? Theme.mute : Theme.ink)).lineLimit(1)
                                            Text(t.artist).font(.system(size: 12)).foregroundStyle(Theme.mute).lineLimit(1)
                                        }
                                        Spacer()
                                        QualityBadge(track: t)
                                    }
                                    .padding(.horizontal, 20).padding(.vertical, 7)
                                    .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                                .id(i)
                            }
                        }
                    }
                    .onAppear { proxy.scrollTo(player.index, anchor: .top) }
                }
            }
        }
        .preferredColorScheme(.dark)
    }
}

// MARK: - Analog VU meters

/// Needle position with VU-style ballistics (about 300 ms to settle), updated every frame.
final class Needle {
    var vu: Double = -22
    var peakHold: Date = .distantPast
    private var last: Date?

    func step(toward target: Double, at now: Date) -> Double {
        let dt = min(0.1, now.timeIntervalSince(last ?? now))
        last = now
        let tau = target > vu ? 0.075 : 0.13
        vu += (target - vu) * (1 - exp(-dt / tau))
        return vu
    }
}

struct VUPair: View {
    let meter: Meter
    let active: Bool
    @State private var left = Needle()
    @State private var right = Needle()
    @State private var running = true
    @State private var token = 0

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 60.0, paused: !running)) { ctx in
            let lv = meter.read()
            HStack(spacing: 12) {
                VUFace(label: "L", vu: left.step(toward: Self.vu(lv.l), at: ctx.date), clip: lv.peakL > -0.5, needle: left, now: ctx.date)
                VUFace(label: "R", vu: right.step(toward: Self.vu(lv.r), at: ctx.date), clip: lv.peakR > -0.5, needle: right, now: ctx.date)
            }
        }
        .onChange(of: active) { _, on in
            token += 1
            let mine = token
            if on { running = true }
            else { DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { if token == mine { running = false } } }
        }
        .onAppear { running = true }
    }

    /// 0 VU sits at -14 dBFS RMS, which keeps modern masters swinging around the red line.
    static func vu(_ dbfs: Float) -> Double { max(-22, min(4, Double(dbfs) + 14)) }
}

struct VUFace: View {
    let label: String
    let vu: Double
    let clip: Bool
    let needle: Needle
    let now: Date

    private static let marks: [Double] = [-20, -10, -7, -5, -3, -2, -1, 0, 1, 2, 3]

    /// Classic VU scale is linear in voltage, not decibels.
    static func frac(_ v: Double) -> Double {
        let lo = pow(10, -20.0 / 20), hi = pow(10, 3.0 / 20)
        return max(-0.03, min(1.03, (pow(10, v / 20) - lo) / (hi - lo)))
    }

    var body: some View {
        Canvas { ctx, size in
            let w = size.width, h = size.height
            let face = Path(roundedRect: CGRect(x: 0, y: 0, width: w, height: h), cornerRadius: 6)
            ctx.fill(face, with: .linearGradient(Gradient(colors: [Color(red: 0.20, green: 0.15, blue: 0.08), Color(red: 0.07, green: 0.055, blue: 0.035)]),
                                                 startPoint: CGPoint(x: w / 2, y: 0), endPoint: CGPoint(x: w / 2, y: h)))
            ctx.fill(face, with: .radialGradient(Gradient(colors: [Color(red: 1, green: 0.72, blue: 0.35).opacity(0.22), .clear]),
                                                 center: CGPoint(x: w / 2, y: h * 0.75), startRadius: 0, endRadius: w * 0.6))

            let pivot = CGPoint(x: w / 2, y: h * 1.18)
            let r = h * 1.0
            let span = 48.0 * .pi / 180
            func angle(_ v: Double) -> Double { -span + 2 * span * Self.frac(v) }
            func pt(_ a: Double, _ rad: Double) -> CGPoint { CGPoint(x: pivot.x + sin(a) * rad, y: pivot.y - cos(a) * rad) }

            // Scale arc: ink to 0 VU, red above.
            func arcPath(_ from: Double, _ to: Double, _ rad: Double) -> Path {
                var p = Path()
                let steps = 40
                for i in 0...steps {
                    let a = angle(from) + (angle(to) - angle(from)) * Double(i) / Double(steps)
                    if i == 0 { p.move(to: pt(a, rad)) } else { p.addLine(to: pt(a, rad)) }
                }
                return p
            }
            ctx.stroke(arcPath(-20, 0, r * 0.86), with: .color(Theme.goldLight.opacity(0.75)), lineWidth: 1.2)
            ctx.stroke(arcPath(0, 3, r * 0.86), with: .color(Theme.red), lineWidth: 3)

            for m in Self.marks {
                let a = angle(m)
                var tick = Path(); tick.move(to: pt(a, r * 0.86)); tick.addLine(to: pt(a, r * (m == 0 ? 0.97 : 0.93)))
                ctx.stroke(tick, with: .color(m > 0 ? Theme.red : Theme.goldLight.opacity(0.85)), lineWidth: m == 0 ? 1.6 : 1)
                let txt = m > 0 ? "+\(Int(m))" : "\(Int(abs(m)))"
                ctx.draw(Text(txt).font(.system(size: max(7, h * 0.075), weight: .medium)).foregroundColor(m > 0 ? Theme.red : Theme.goldLight.opacity(0.85)),
                         at: pt(a, r * 1.03))
            }
            ctx.draw(Text("VU").font(.system(size: h * 0.13, weight: .semibold, design: .serif)).foregroundColor(Theme.goldLight.opacity(0.85)),
                     at: CGPoint(x: w / 2, y: h * 0.62))
            ctx.draw(Text(label).font(.system(size: h * 0.09, weight: .bold)).foregroundColor(Theme.mute),
                     at: CGPoint(x: w * 0.1, y: h * 0.84))

            // Peak LED
            if clip { needle.peakHold = now.addingTimeInterval(0.6) }
            let lit = now < needle.peakHold
            let led = CGRect(x: w * 0.86, y: h * 0.78, width: h * 0.08, height: h * 0.08)
            ctx.fill(Path(ellipseIn: led), with: .color(lit ? Theme.red : Theme.red.opacity(0.18)))
            if lit { ctx.fill(Path(ellipseIn: led.insetBy(dx: -3, dy: -3)), with: .color(Theme.red.opacity(0.25))) }

            // Needle
            let a = angle(vu)
            var n = Path(); n.move(to: pt(a, h * 0.18)); n.addLine(to: pt(a, r * 0.99))
            ctx.stroke(n, with: .color(.black.opacity(0.45)), style: StrokeStyle(lineWidth: 2.4, lineCap: .round))
            ctx.stroke(n, with: .color(Theme.ink), style: StrokeStyle(lineWidth: 1.3, lineCap: .round))

            // Hood over the pivot
            let hood = CGRect(x: w * 0.3, y: h * 0.9, width: w * 0.4, height: h * 0.3)
            ctx.fill(Path(ellipseIn: hood), with: .color(Color(red: 0.05, green: 0.04, blue: 0.03)))
            ctx.stroke(face, with: .color(Theme.gold.opacity(0.55)), lineWidth: 1)
        }
        .clipShape(RoundedRectangle(cornerRadius: 6))
        .shadow(color: Theme.gold.opacity(0.08), radius: 10)
    }
}
