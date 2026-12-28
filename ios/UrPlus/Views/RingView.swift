// Skærmen, når det ringer. Målt på de to screenshots (923 × 2000 px = 393 × 852 pt).
import CoreText
import SwiftUI

struct RingView: View {
    @Environment(AppModel.self) private var app
    let ring: AppModel.Ring

    var body: some View {
        GeometryReader { box in
            // Alt er målt på 393 pt; andre skærme skaleres i bredden
            let k = box.size.width / 393
            ZStack(alignment: .top) {
                Color.black
                if box.size.height / k > 800 { RingIsland() }
                RingLabel(text: ring.text)
                TimelineView(.everyMinute) { t in SoftClock(text: ClockText.clock(t.date, zone: .current)) }
                    .frame(width: 393, height: 130)
                    .offset(y: 215 + (RingLabel.lines(ring.text) - 1) * 18.5)
                VStack(spacing: 24.2) {
                    if !ring.again.isEmpty {
                        Button { app.againRing() } label: {
                            Text(ring.again).font(.system(size: 29, weight: .semibold)).foregroundStyle(.white)
                                .frame(width: 361, height: 104)
                                .background(Capsule().fill(Color(red: 0.945, green: 0.604, blue: 0.294)))
                                .overlay(Capsule().strokeBorder(LinearGradient(colors: [Color(red: 1, green: 0.78, blue: 0.3), .clear, Color(red: 1, green: 0.72, blue: 0.2)],
                                                                               startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 0.8))
                        }
                        .buttonStyle(.plain)
                    }
                    StopSlider { app.stopRing() }
                }
                .frame(height: 231.7, alignment: .bottom)
                .offset(y: box.size.height / k - 852 + 555.4)
            }
            .frame(width: 393, height: box.size.height / k, alignment: .top)
            .scaleEffect(k, anchor: .topLeading)
        }
        .ignoresSafeArea()
        .statusBarHidden()
        .persistentSystemOverlays(.hidden)
    }
}

/// Ikon og tekst. Lang tekst brydes på to linjer og afkortes, som på iPhonen.
private struct RingLabel: View {
    let text: String
    static let size = 30.5

    static func lines(_ t: String) -> Double {
        let w = (t as NSString).size(withAttributes: [.font: UIFont.systemFont(ofSize: size, weight: .medium)]).width
        return w > 309 ? 2 : 1
    }

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 15) {
            Image(systemName: "alarm.fill").font(.system(size: 28.5, weight: .medium))
            Text(text).font(.system(size: Self.size, weight: .medium)).lineLimit(2).lineSpacing(0.6).multilineTextAlignment(.leading)
        }
        .foregroundStyle(Color(red: 0.557, green: 0.557, blue: 0.576))
        .frame(maxWidth: 354)
        .frame(width: 393, height: 90)
        .offset(y: 125.5)
    }
}

/// Uret: SF Pro med let rundede hjørner. Tallene tegnes lidt tyndere og får en streg med runde hjørner udenpå.
private struct SoftClock: View {
    let text: String

    var body: some View {
        Canvas { g, size in
            let stroke = 5.6
            let font = CTFontCreateUIFontForLanguage(.system, 146, nil) ?? CTFontCreateWithName("SFPro-Regular" as CFString, 146, nil)
            let path = CGMutablePath()
            var x = 0.0
            for ch in text.utf16 {
                var c = ch, glyph = CGGlyph(0)
                CTFontGetGlyphsForCharacters(font, &c, &glyph, 1)
                var adv = CGSize.zero
                CTFontGetAdvancesForGlyphs(font, .horizontal, &glyph, &adv, 1)
                if let p = CTFontCreatePathForGlyph(font, glyph, nil) { path.addPath(p, transform: CGAffineTransform(translationX: x, y: 0)) }
                x += adv.width + 1.5
            }
            let b = path.boundingBoxOfPath
            // 110,3 pt højt i alt; meget brede tider klemmes ind på 330 pt
            let k = min(1, (330 - stroke) / b.width)
            var t = CGAffineTransform(translationX: size.width / 2, y: size.height / 2).scaledBy(x: k, y: -1).translatedBy(x: -b.midX, y: -b.midY)
            guard let p = path.copy(using: &t) else { return }
            g.fill(Path(p), with: .color(.white))
            g.stroke(Path(p), with: .color(.white), style: StrokeStyle(lineWidth: stroke, lineJoin: .round))
        }
    }
}

/// "skub for at stoppe"
private struct StopSlider: View {
    let done: () -> Void
    @State private var x = 0.0
    private let max = 361.0 - 96 - 8

    var body: some View {
        ZStack(alignment: .leading) {
            Capsule().fill(Color(white: 0.102))
            Shimmer().opacity(1 - x / 110).offset(x: 108)
            ZStack {
                Circle().fill(RadialGradient(colors: [Color(white: 0.24), Color(white: 0.125)], center: .center, startRadius: 4, endRadius: 48))
                Circle().fill(LinearGradient(colors: [.orange.opacity(0.28), .clear], startPoint: UnitPoint(x: 0.72, y: 0), endPoint: UnitPoint(x: 0.5, y: 0.42)))
                Circle().strokeBorder(AngularGradient(stops: [.init(color: Color(red: 1, green: 0.76, blue: 0.3), location: 0), .init(color: .orange.opacity(0.7), location: 0.1),
                                                              .init(color: .white.opacity(0.12), location: 0.25), .init(color: .white.opacity(0.04), location: 0.6),
                                                              .init(color: .orange.opacity(0.5), location: 0.93), .init(color: Color(red: 1, green: 0.76, blue: 0.3), location: 1)],
                                                      center: .center, angle: .degrees(-90)), lineWidth: 0.9)
                RoundedRectangle(cornerRadius: 5.5, style: .continuous).fill(.white).frame(width: 32.4, height: 32.4)
            }
            .frame(width: 96, height: 96)
            .offset(x: 4 + x)
            .gesture(DragGesture(minimumDistance: 0, coordinateSpace: .global).onChanged { v in x = min(max, Swift.max(0, v.translation.width)) }
                .onEnded { _ in
                    if x > max * 0.75 { withAnimation(.easeOut(duration: 0.12)) { x = max }; done() }
                    else { withAnimation(.spring(duration: 0.4)) { x = 0 } }
                })
        }
        .frame(width: 361, height: 103.5)
        .accessibilityElement()
        .accessibilityLabel("Stop")
        .accessibilityAction { done() }
    }

    private struct Shimmer: View {
        var body: some View {
            TimelineView(.animation) { t in
                let p = t.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 2.6) / 2.6 * 1.8 - 0.4
                Text("skub for at stoppe").font(.system(size: 25.5, weight: .medium)).fixedSize()
                    .foregroundStyle(LinearGradient(stops: [.init(color: Color(white: 0.4), location: Swift.min(1, Swift.max(0, p - 0.3))),
                                                            .init(color: .white, location: Swift.min(1, Swift.max(0, p))),
                                                            .init(color: Color(white: 0.4), location: Swift.min(1, Swift.max(0, p + 0.3)))],
                                                    startPoint: .leading, endPoint: .trailing))
            }
        }
    }
}

/// Øen med hængelåsen, som på en låst telefon
private struct RingIsland: View {
    var body: some View {
        ZStack(alignment: .leading) {
            Capsule().fill(.black).overlay(Capsule().strokeBorder(Color(white: 0.16), lineWidth: 1.2))
            Image(systemName: "lock.fill").font(.system(size: 16.5)).foregroundStyle(Color(white: 0.86)).offset(x: 13)
        }
        .frame(width: 170.5, height: 40)
        .offset(x: -3, y: 9.6)
        .frame(width: 393)
    }
}
