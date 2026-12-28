// Den skjulte force-motor bag stopuret (port af Stopwatchplus/src/engine.js, samme regler og samme tests).
//
// Det viste tal = ægte tid + en lille forskydning. Forskydningen ændres kun i det øjeblik, der trykkes Stop eller
// Runde, og helst kun i hundrededele og tiendedele, som ingen kan nå at aflæse. Bagefter glider den tilbage mod 0
// (højst 2 % hastighedsændring). Kan målet ikke nås usynligt, rammes kun hundrededelene, eller tallet er ærligt.
import Foundation

/// 6 pladser for cifrene MMSSHH. nil = frit ciffer.
struct Pattern: Equatable, Codable {
    var d: [Int?]
    static let range = [6, 10, 6, 10, 10, 10]
    private static let place = [60000, 6000, 1000, 100, 10, 1]
    private static let cycle = [360_000, 60000, 6000, 1000, 100, 10]

    init(_ d: [Int?]) { self.d = d }

    /// "??37??" osv.
    init?(_ s: String) {
        guard s.count == 6 else { return nil }
        d = s.map { $0 == "?" ? nil : $0.wholeNumberValue }
    }

    var isFree: Bool { d.allSatisfy { $0 == nil } }
    var isValid: Bool { d.count == 6 && zip(d, Self.range).allSatisfy { v, r in v.map { $0 >= 0 && $0 < r } ?? true } }
    /// Kun hundrededelene
    var hundredths: Pattern { Pattern([nil, nil, nil, nil, d[4], d[5]]) }
    /// "––.14,37"
    var text: String {
        let c = d.map { $0.map(String.init) ?? "–" }
        return "\(c[0])\(c[1]).\(c[2])\(c[3]),\(c[4])\(c[5])"
    }

    func matches(_ cs: Int) -> Bool {
        zip(StopFormat.digits6(cs), d).allSatisfy { a, b in b == nil || a == b }
    }

    private var offsets: (period: Int, offs: [Int])? {
        guard let top = d.firstIndex(where: { $0 != nil }) else { return nil }
        var offs = [0]
        for i in top..<6 {
            let vals = d[i].map { [$0] } ?? Array(0..<Self.range[i])
            offs = offs.flatMap { o in vals.map { o + $0 * Self.place[i] } }
        }
        return (Self.cycle[top], offs)
    }

    /// Alle værdier i [lo, hi], der passer
    func candidates(_ lo: Int, _ hi: Int) -> [Int] {
        let lo = max(0, lo)
        guard hi >= lo else { return [] }
        guard let o = offsets else { return Array(Set([lo, (lo + hi) / 2, hi])).sorted() }
        var out: [Int] = []
        var k = lo / o.period
        while k * o.period <= hi {
            for off in o.offs { let v = k * o.period + off; if v >= lo && v <= hi { out.append(v) } }
            k += 1
        }
        return out.sorted()
    }

    /// De nærmeste værdier omkring x, uanset afstand
    func nearest(_ x: Int, min lo: Int = 0) -> [Int] {
        guard let o = offsets else { return [max(lo, x)] }
        let k0 = x / o.period
        var out: [Int] = []
        for k in (k0 - 1)...(k0 + 1) { for off in o.offs { let v = k * o.period + off; if v >= lo { out.append(v) } } }
        return Array(out.sorted { abs($0 - x) < abs($1 - x) }.prefix(4))
    }
}

/// Hvad stopuret skal lande på
struct StopPlan: Equatable {
    var stop: Pattern?
    var laps: [Pattern] = []
    var stopTakesNextLap = false
    var summary = ""
    var error: String?
}

struct ForceOptions: Equatable {
    var active = true
    /// Tilskueren ser ikke skærmen: målet vises altid
    var blind = false
    /// Tilladt synligt spring (cs)
    var jumpTol = 0
    /// Ram hundrededelene, når hele målet ikke kan nås usynligt
    var partial = true
    /// Talrækken fortsætter efter Nulstil
    var continueLaps = false
    /// Sekunder, før force virker
    var armAfter = 0
    /// Efter et ramt stop er resten af forsøget ægte
    var honestAfterHit = false
}

final class ForceEngine {
    enum Result: String { case hit, partial, natural }

    struct Entry {
        var lap: Bool
        var result: Result
        var natural: Int
        var shown: Int
        var at = Date()
    }

    static let visible = 10.0
    private static let search = 3000   // ±30 sek.

    var plan: () -> StopPlan?
    var options: () -> ForceOptions
    var lapIndex = 0
    var hits = 0
    private(set) var log: [Entry] = []
    var onLog: ((Entry) -> Void)?

    init(plan: @escaping () -> StopPlan?, options: @escaping () -> ForceOptions) {
        self.plan = plan
        self.options = options
    }

    @discardableResult
    func resetRun() -> Bool {
        let had = hits > 0
        if !options().continueLaps { lapIndex = 0 }
        hits = 0
        return had
    }

    func clearLog() { log = [] }

    private func record(_ lap: Bool, _ r: Result, natural: Int, shown: Int) {
        let e = Entry(lap: lap, result: r, natural: natural, shown: shown)
        log.insert(e, at: 0)
        if log.count > 30 { log.removeLast() }
        if r != .natural { hits += 1 }
        onLog?(e)
    }

    // MARK: Synlighed

    /// Hvor synligt er det, at et tal skifter fra `from` til `to`? Hele sekunder kan aflæses, hundrededele kan ikke.
    static func cost(_ from: Int, _ to: Int, _ o: ForceOptions, running: Bool, analog: Bool = false) -> Double {
        let d = to - from, ad = Double(abs(d))
        if o.blind { return ad * 0.0005 }
        let sf = from / 100, st = to / 100
        var c: Double
        if sf == st { c = 0 }
        else if d > 0 && running && d < 100 { c = 1 + Double(d) / 100 }
        else if d > 0 && st == sf + 1 && 100 - from % 100 <= 25 { c = 1 }      // sekundet skulle lige til at skifte
        else if d < 0 && st == sf - 1 && from % 100 < 12 { c = 1.5 }           // sekundet skiftede netop
        else if abs(d) <= o.jumpTol { c = 3 + ad / 100 }
        else { c = visible + ad / 100 }
        if analog { c += ad / 100 * 0.6 + (d < 0 ? 0.25 : 0) }
        return c + ad * 0.0005
    }

    // MARK: Runde

    /// lap = den frosne omgang, jump = hvor meget totalen springer frem
    func decideLap(dcs: Int, sumLaps: Int, analog: Bool = false) -> (lap: Int, jump: Int, result: Result) {
        let ccs = dcs - sumLaps
        let o = options()
        func natural() -> (Int, Int, Result) { record(true, .natural, natural: ccs, shown: ccs); return (ccs, 0, .natural) }
        guard o.active else { lapIndex += 1; return natural() }
        // Før "force først efter": helt ægte, og bruger ikke af talrækken
        if o.armAfter > 0 && dcs < o.armAfter * 100 { return natural() }
        let i = lapIndex
        lapIndex += 1
        guard let p = plan(), i < p.laps.count, !p.laps[i].isFree else { return natural() }
        let pat = p.laps[i]
        var best = searchLap(pat, dcs, ccs, analog, o)
        var r = Result.hit
        if best == nil || (best!.cost >= Self.visible && !o.blind) {
            best = o.partial && !pat.hundredths.isFree ? searchLap(pat.hundredths, dcs, ccs, analog, o) : nil
            r = .partial
        }
        guard let b = best else { return natural() }
        record(true, r, natural: ccs, shown: b.lap)
        return (b.lap, b.jump, r)
    }

    private func searchLap(_ pat: Pattern, _ dcs: Int, _ ccs: Int, _ analog: Bool, _ o: ForceOptions) -> (lap: Int, jump: Int, cost: Double)? {
        var cands = pat.candidates(ccs - Self.search, ccs + Self.search)
        if cands.isEmpty { cands = pat.nearest(ccs) }
        var best: (lap: Int, jump: Int, cost: Double)?
        for l in cands {
            var cost = 0.7 * Self.cost(ccs, l, o, running: false)
            var jump = 0
            if l <= ccs {
                // Totalen kører uændret videre; resten tælles med i næste omgang
                let carry = Double(ccs - l)
                cost += carry >= 100 ? 4 + carry / 100 : carry * 0.002
                if analog { cost += carry / 100 * 0.1 }
            } else {
                jump = l - ccs
                cost += Self.cost(dcs, dcs + jump, o, running: true, analog: analog)
            }
            if l < 5 { cost += 2 }
            if best == nil || cost < best!.cost { best = (l, jump, cost) }
        }
        return best
    }

    // MARK: Stop

    /// Tallet, uret fryser på. `minCs` = laveste tilladte tal.
    func decideStop(dcs: Int, sumLaps: Int, analog: Bool = false, minCs: Int = 0) -> (total: Int, result: Result) {
        let o = options()
        func natural() -> (Int, Result) { record(false, .natural, natural: dcs, shown: dcs); return (dcs, .natural) }
        guard o.active, !(o.armAfter > 0 && dcs < o.armAfter * 100), let p = plan(), !(o.honestAfterHit && hits > 0) else { return natural() }
        var target: Pattern?
        var isLap = false
        if let s = p.stop { target = s }
        else if p.stopTakesNextLap && lapIndex < p.laps.count { target = p.laps[lapIndex]; isLap = true }
        guard let pat = target, !pat.isFree else { return natural() }
        let lo = max(0, minCs)
        func find(_ q: Pattern) -> (total: Int, cost: Double)? {
            isLap ? searchStopLap(q, dcs, sumLaps, analog, o, lo) : searchStopTotal(q, dcs, sumLaps, analog, o, lo)
        }
        var best = find(pat)
        var r = Result.hit
        if best == nil || (best!.cost >= Self.visible && !o.blind) {
            best = o.partial && !pat.hundredths.isFree ? find(pat.hundredths) : nil
            if let b = best, b.cost >= Self.visible { best = nil }
            r = .partial
        }
        guard let b = best else { return natural() }
        record(false, r, natural: dcs, shown: b.total)
        return (b.total, r)
    }

    private func searchStopTotal(_ pat: Pattern, _ dcs: Int, _ sumLaps: Int, _ analog: Bool, _ o: ForceOptions, _ minCs: Int) -> (total: Int, cost: Double)? {
        let ccs = dcs - sumLaps, lo = max(sumLaps, minCs)
        var cands = pat.candidates(max(lo, dcs - Self.search), dcs + Self.search)
        if o.blind || cands.isEmpty { cands += pat.nearest(dcs, min: lo) }
        var best: (total: Int, cost: Double)?
        for f in cands where f >= lo {
            var c = Self.cost(dcs, f, o, running: false, analog: analog)
            if sumLaps > 0 { c += 0.5 * Self.cost(ccs, f - sumLaps, o, running: false) }
            if f == 0 { c += 5 }
            if best == nil || c < best!.cost { best = (f, c) }
        }
        return best
    }

    private func searchStopLap(_ pat: Pattern, _ dcs: Int, _ sumLaps: Int, _ analog: Bool, _ o: ForceOptions, _ minCs: Int) -> (total: Int, cost: Double)? {
        let ccs = dcs - sumLaps
        var cands = pat.candidates(ccs - Self.search, ccs + Self.search)
        if o.blind || cands.isEmpty { cands += pat.nearest(ccs) }
        var best: (total: Int, cost: Double)?
        for l in cands {
            let f = dcs + l - ccs
            guard f >= 0, l >= 0, f >= minCs else { continue }
            var c = Self.cost(dcs, f, o, running: false, analog: analog)
            if sumLaps > 0 { c += 0.7 * Self.cost(ccs, l, o, running: false) }
            if l < 5 { c += 2 }
            if best == nil || c < best!.cost { best = (f, c) }
        }
        return best
    }
}
