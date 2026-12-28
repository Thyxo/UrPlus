// Selve stopuret (port af Stopwatch i Stopwatchplus/src/engine.js). Tider ind er ms på et ur, der kun går frem.
import Foundation

final class Stopwatch {
    enum State: String, Codable { case idle, running, stopped }

    static let resync = 0.02

    let engine: ForceEngine?
    private(set) var state = State.idle
    /// Færdige omgange (cs), ældste først
    private(set) var laps: [Int] = []
    private var real = 0.0        // ægte tid før seneste start
    private var runAt = 0.0
    private var offBase = 0.0     // forskydning ved offT
    private var offT = 0.0
    private var frozen = 0.0      // vist tid, når uret står
    private var resumeCs = 0
    private var landing: (from: Double, to: Double, t0: Double, dur: Double)?

    init(engine: ForceEngine? = nil) { self.engine = engine }

    private func clear() {
        state = .idle
        laps = []
        real = 0; runAt = 0; offBase = 0; offT = 0; frozen = 0; resumeCs = 0
        landing = nil
    }

    func offset(_ t: Double) -> Double {
        guard state == .running else { return offBase }
        let dec = Self.resync * max(0, t - offT)
        return offBase > 0 ? max(0, offBase - dec) : min(0, offBase + dec)
    }

    func displayMs(_ t: Double) -> Double {
        if state == .running { return real + (t - runAt) + offset(t) }
        if let l = landing {
            let k = (t - l.t0) / l.dur
            if k < 1 { return l.from + (l.to - l.from) * (1 - pow(1 - max(0, k), 3)) }
        }
        return frozen
    }

    func totalCs(_ t: Double) -> Int { StopFormat.cs(ms: displayMs(t)) }
    var sumLaps: Int { laps.reduce(0, +) }
    func currentLapCs(_ t: Double) -> Int { max(0, totalCs(t) - sumLaps) }

    func start(_ t: Double) {
        guard state != .running else { return }
        resumeCs = state == .stopped ? StopFormat.cs(ms: frozen) : 0
        landing = nil
        if state == .idle { real = 0; laps = []; offBase = 0 }
        state = .running
        runAt = t
        offT = t
    }

    @discardableResult
    func stop(_ t: Double, analog: Bool = false) -> ForceEngine.Result {
        guard state == .running else { return .natural }
        let x = displayMs(t)
        real += t - runAt
        let dcs = StopFormat.cs(ms: x)
        // Ved hurtigt Start/Stop igen skal tallet være steget med mindst halvdelen af den ægte tid
        let minCs = resumeCs > 0 ? resumeCs + max(1, (dcs - resumeCs) / 2) : 1
        let dec = engine?.decideStop(dcs: dcs, sumLaps: sumLaps, analog: analog, minCs: minCs) ?? (dcs, .natural)
        let f = dec.total == dcs ? x : Double(dec.total) * 10 + 5
        state = .stopped
        frozen = f
        offBase = f - real
        offT = t
        let a = abs(f - x)
        landing = analog && a >= 1 ? (x, f, t, min(150, 45 + a * 0.12)) : nil
        return dec.result
    }

    @discardableResult
    func lap(_ t: Double, analog: Bool = false) -> ForceEngine.Result {
        guard state == .running else { return .natural }
        let dcs = totalCs(t), sum = sumLaps
        let dec = engine?.decideLap(dcs: dcs, sumLaps: sum, analog: analog) ?? (dcs - sum, 0, .natural)
        laps.append(dec.lap)
        offBase = offset(t) + Double(max(0, dec.jump)) * 10
        offT = t
        return dec.result
    }

    /// true: der var et ramt mål i forsøget
    @discardableResult
    func reset() -> Bool {
        guard state != .running else { return false }
        let had = engine?.resetRun() ?? false
        clear()
        return had
    }

    // MARK: Gem og gendan (uret kører videre, når appen lukkes)

    struct Saved: Codable {
        var state: State
        var real, off, frozen, wall: Double
        var laps: [Int]
        var lapIndex, hits: Int
    }

    func saved(_ t: Double, wall: Double) -> Saved {
        Saved(state: state, real: state == .running ? real + (t - runAt) : real, off: offset(t), frozen: frozen, wall: wall,
              laps: laps, lapIndex: engine?.lapIndex ?? 0, hits: engine?.hits ?? 0)
    }

    func restore(_ s: Saved, _ t: Double, wall: Double) {
        clear()
        state = s.state
        laps = s.laps.map { max(0, $0) }
        frozen = s.frozen
        offBase = s.off
        offT = t
        real = s.real
        if state == .running {
            real += max(0, wall - s.wall)
            runAt = t
        }
        engine?.lapIndex = s.lapIndex
        engine?.hits = s.hits
    }

    // MARK: Omgangslisten

    /// Hurtigste og langsomste færdige omgang (vises grøn og rød, når der er mindst to færdige)
    static func extremes(_ laps: [Int]) -> (fast: Int, slow: Int)? {
        guard laps.count >= 2, let lo = laps.min(), let hi = laps.max(), lo != hi,
              let f = laps.firstIndex(of: lo), let s = laps.firstIndex(of: hi) else { return nil }
        return (f, s)
    }
}
