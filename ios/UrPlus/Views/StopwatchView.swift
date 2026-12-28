import SwiftUI

struct StopwatchView: View {
    @Environment(AppModel.self) private var app
    @State private var peeking = false

    var body: some View {
        @Bindable var app = app
        let _ = app.stopRev
        let sw = app.stopwatch
        let running = sw.state == .running
        GeometryReader { box in
            VStack(spacing: 0) {
                TabView(selection: $app.dial) {
                    Live(running) { _, cs in digits(cs) }.tag(false)
                    Live(running) { total, cs in
                        Dial(total: total, lap: sw.laps.isEmpty ? nil : total - Double(sw.sumLaps) * 10, text: StopFormat.text(cs))
                    }.tag(true)
                }
                .tabViewStyle(.page(indexDisplayMode: .never))
                .frame(height: 392)
                .padding(.top, 52)
                buttons(sw.state)
                    .frame(height: L.button)
                    .padding(.top, 393 - 52 - 392 + 0.5)
                Rectangle().fill(Color(white: 0.09)).frame(height: 0.66).padding(.horizontal, 15).padding(.top, 16)
                LapList(laps: sw.laps, running: running, active: sw.state != .idle)
            }
            .frame(width: box.size.width, alignment: .top)
        }
        .ignoresSafeArea(edges: .top)
        .background(Color.black.ignoresSafeArea())
    }

    private func digits(_ cs: Int) -> some View {
        let last = app.lastRun
        let text = peeking && last != nil ? StopFormat.text(last!.total) : StopFormat.text(cs)
        return VStack(spacing: 0) {
            StopDigits(text: text)
            if peeking, let l = last?.laps, !l.isEmpty {
                Text(l.map { StopFormat.p2($0 % 100) }.joined(separator: "  ")).font(.system(size: 17)).foregroundStyle(L.gray)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        // Tallets midte ligger 248 pt nede; feltet begynder ved 52 og er 392 højt
        .offset(y: 0.5)
        .contentShape(Rectangle())
        .onLongPressGesture(minimumDuration: 0.5) {} onPressingChanged: { down in
            guard app.secrets.holdPeek, app.stopwatch.state == .idle, app.lastRun != nil else { peeking = false; return }
            if down {
                Task { @MainActor in
                    try? await Task.sleep(for: .milliseconds(500))
                    if held { peeking = true }
                }
            }
            held = down
            if !down { peeking = false }
        }
    }

    @State private var held = false

    private func buttons(_ s: Stopwatch.State) -> some View {
        HStack {
            RoundButton(title: s == .stopped ? "Nulstil" : "Runde", color: s == .idle ? L.gray : .white, fill: s == .idle ? L.box : L.boxLit) { app.lapReset() }
                .disabled(s == .idle)
            Spacer()
            HStack(spacing: 9) {
                Circle().fill(app.dial ? Color(white: 0.37) : .white).frame(width: 8, height: 8)
                Circle().fill(app.dial ? .white : Color(white: 0.37)).frame(width: 8, height: 8)
            }
            Spacer()
            if s == .running { RoundButton(title: "Stop", color: L.red, fill: L.redDark) { app.startStop() } }
            else { RoundButton(title: "Start", color: L.green, fill: L.greenDark) { app.startStop() } }
        }
        .padding(.horizontal, L.side)
    }
}

/// Tegner kun sit indhold om, mens uret går. Resten af skærmen står stille, så swipes og tryk er glatte.
private struct Live<C: View>: View {
    @Environment(AppModel.self) private var app
    let running: Bool
    let content: (_ ms: Double, _ cs: Int) -> C

    init(_ running: Bool, @ViewBuilder content: @escaping (Double, Int) -> C) {
        self.running = running
        self.content = content
    }

    var body: some View {
        let _ = app.stopRev
        TimelineView(.animation(paused: !running)) { _ in
            let total = app.stopwatch.displayMs(AppModel.clock)
            content(total, StopFormat.cs(ms: total))
        }
    }
}

/// De store tal. Hvert tegn har fast bredde, så tallet ikke flytter sig, mens det tæller.
private struct StopDigits: View {
    let text: String
    var body: some View {
        Text(text)
            .font(.system(size: L.stopDigits, weight: .thin).monospacedDigit())
            .lineLimit(1)
            .minimumScaleFactor(0.5)
            .foregroundStyle(.white)
            .padding(.horizontal, 20)
    }
}

/// Runde knapper: tæller ved berøring, som i Ur
struct RoundButton: View {
    let title: String
    let color: Color
    let fill: Color
    let action: () -> Void
    @Environment(\.isEnabled) private var enabled
    @State private var down = false

    var body: some View {
        Text(title)
            .font(.system(size: 17))
            .foregroundStyle(color)
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .frame(width: L.button, height: L.button)
            .background(Circle().fill(fill))
            .brightness(down ? -0.06 : 0)
            .contentShape(Circle())
            .gesture(DragGesture(minimumDistance: 0).onChanged { _ in
                guard enabled, !down else { return }
                down = true
                action()
            }.onEnded { _ in withAnimation(.easeOut(duration: 0.25)) { down = false } })
            .accessibilityAddTraits(.isButton)
            .accessibilityLabel(title)
            .accessibilityAction { action() }
    }
}

private struct LapList: View {
    let laps: [Int]
    let running: Bool
    let active: Bool

    var body: some View {
        let ex = Stopwatch.extremes(laps)
        ScrollView {
            LazyVStack(spacing: 0) {
                if active { Live(running) { _, cs in row(laps.count + 1, max(0, cs - laps.reduce(0, +)), .white) } }
                ForEach(Array(laps.enumerated().reversed()), id: \.offset) { i, v in
                    row(i + 1, v, i == ex?.fast ? L.green : i == ex?.slow ? L.red : .white)
                }
            }
            .padding(.bottom, 90)
        }
        .scrollBounceBehavior(.always)
    }

    private func row(_ n: Int, _ cs: Int, _ c: Color) -> some View {
        VStack(spacing: 0) {
            HStack {
                Text("Runde \(n)")
                Spacer()
                Text(StopFormat.text(cs)).monospacedDigit()
            }
            .font(.system(size: 17))
            .foregroundStyle(c)
            .frame(height: 43.3)
            Rectangle().fill(Color(white: 0.17)).frame(height: 0.66)
        }
        .padding(.horizontal, 15)
    }
}

/// Den analoge skive. Mål fra Stopwatch+ (radius 173, 240 streger, lille skive 62,2 pt over midten).
private struct Dial: View {
    let total: Double
    let lap: Double?
    let text: String

    var body: some View {
        ZStack {
            DialFace().equatable()
            Canvas { g, size in
                let c = CGPoint(x: size.width / 2, y: size.height / 2)
                func hand(_ at: CGPoint, _ deg: Double, _ back: Double, _ len: Double, _ w: Double, _ col: Color) {
                    let a = deg * .pi / 180
                    var p = Path()
                    p.move(to: CGPoint(x: at.x - back * sin(a), y: at.y + back * cos(a)))
                    p.addLine(to: CGPoint(x: at.x + len * sin(a), y: at.y - len * cos(a)))
                    g.stroke(p, with: .color(col), lineWidth: w)
                }
                let sub = CGPoint(x: c.x, y: c.y - 62.2)
                hand(sub, total / 60000 * 12, 0, 46.5, 1.8, .orange)
                g.fill(Path(ellipseIn: CGRect(x: sub.x - 3.6, y: sub.y - 3.6, width: 7.2, height: 7.2)), with: .color(.orange))
                if let lap { hand(c, max(0, lap) / 1000 * 6, 34.3, 173, 2, Color(red: 0.04, green: 0.52, blue: 1)) }
                hand(c, total / 1000 * 6, 34.3, 173, 2, .orange)
                let hub = Path(ellipseIn: CGRect(x: c.x - 3.7, y: c.y - 3.7, width: 7.4, height: 7.4))
                g.fill(hub, with: .color(.black))
                g.stroke(hub, with: .color(.orange), lineWidth: 2)
            }
            Text(text).font(.system(size: 24)).monospacedDigit().foregroundStyle(.white).offset(y: 69)
        }
        .frame(width: 350, height: 350)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .offset(y: 0.5)
    }
}

private struct DialFace: View, Equatable {
    var body: some View {
        Canvas { g, size in
            let c = CGPoint(x: size.width / 2, y: size.height / 2), grey = Color(white: 0.29)
            func tick(_ at: CGPoint, _ deg: Double, _ r0: Double, _ r1: Double, _ col: Color, _ w: Double) {
                let a = deg * .pi / 180
                var p = Path()
                p.move(to: CGPoint(x: at.x + r0 * sin(a), y: at.y - r0 * cos(a)))
                p.addLine(to: CGPoint(x: at.x + r1 * sin(a), y: at.y - r1 * cos(a)))
                g.stroke(p, with: .color(col), lineWidth: w)
            }
            func label(_ at: CGPoint, _ deg: Double, _ r: Double, _ t: String, _ s: Double) {
                let a = deg * .pi / 180
                g.draw(Text(t).font(.system(size: s)).foregroundStyle(.white), at: CGPoint(x: at.x + r * sin(a), y: at.y - r * cos(a)))
            }
            for i in 0..<240 { tick(c, Double(i) * 1.5, i % 4 == 0 ? 159 : 165.8, 173, i % 20 == 0 ? .white : grey, 1.9) }
            for n in 1...12 { label(c, Double(n) * 30, 136, "\(n * 5)", 28) }
            let sub = CGPoint(x: c.x, y: c.y - 62.2)
            for i in 0..<60 { tick(sub, Double(i) * 6, i % 10 == 0 ? 39.4 : i % 2 == 0 ? 39.7 : 43, 48.4, i % 10 == 0 ? .white : grey, 1.5) }
            for n in 1...6 { label(sub, Double(n) * 60, 27, "\(n * 5)", 15) }
        }
    }
}
