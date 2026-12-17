import SwiftUI

/// Black-and-gold DAP look.
enum Theme {
    static let bg = Color(red: 0.039, green: 0.035, blue: 0.031)
    static let panel = Color(red: 0.078, green: 0.070, blue: 0.060)
    static let panel2 = Color(red: 0.110, green: 0.098, blue: 0.084)
    static let line = Color.white.opacity(0.08)
    static let gold = Color(red: 0.831, green: 0.686, blue: 0.416)
    static let goldLight = Color(red: 0.96, green: 0.86, blue: 0.64)
    static let goldDeep = Color(red: 0.52, green: 0.40, blue: 0.22)
    static let ink = Color(red: 0.93, green: 0.90, blue: 0.84)
    static let mute = Color(red: 0.56, green: 0.52, blue: 0.46)
    static let red = Color(red: 0.88, green: 0.30, blue: 0.22)

    static var goldGradient: LinearGradient {
        LinearGradient(colors: [goldLight, gold, goldDeep], startPoint: .topLeading, endPoint: .bottomTrailing)
    }
}

extension Font {
    static func serif(_ size: CGFloat, _ weight: Font.Weight = .regular) -> Font {
        .system(size: size, weight: weight, design: .serif)
    }
}

struct SmallCaps: ViewModifier {
    var color: Color = Theme.mute
    func body(content: Content) -> some View {
        content
            .font(.system(size: 11, weight: .semibold))
            .tracking(2)
            .textCase(.uppercase)
            .foregroundStyle(color)
    }
}

extension View {
    func smallCaps(_ color: Color = Theme.mute) -> some View { modifier(SmallCaps(color: color)) }
}

func fmtTime(_ t: Double) -> String {
    guard t.isFinite, t >= 0 else { return "0:00" }
    let s = Int(t)
    if s >= 3600 { return String(format: "%d:%02d:%02d", s / 3600, (s / 60) % 60, s % 60) }
    return String(format: "%d:%02d", s / 60, s % 60)
}

/// Gold-outlined badge such as "24/96".
struct QualityBadge: View {
    let track: Track
    var body: some View {
        Text(track.quality)
            .font(.system(size: 10, weight: .semibold).monospacedDigit())
            .padding(.horizontal, 5)
            .padding(.vertical, 2)
            .foregroundStyle(track.isHiRes ? Theme.gold : Theme.mute)
            .overlay(RoundedRectangle(cornerRadius: 3).stroke(track.isHiRes ? Theme.gold.opacity(0.7) : Theme.line, lineWidth: 1))
    }
}
