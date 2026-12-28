// Tidsformat som iPhonens stopur på dansk: "00.00,00" (min.sek,hundrededele), fra 1 time "1.00.00,00".
// Al tid i stopur-motoren regnes i hele hundrededele (cs).
import Foundation

enum StopFormat {
    static func split(_ cs: Int) -> (h: Int, m: Int, s: Int, hh: Int) {
        let c = max(0, cs)
        return (c / 360_000, c / 6000 % 60, c / 100 % 60, c % 100)
    }

    static func p2(_ n: Int) -> String { n < 10 ? "0\(n)" : "\(n)" }

    static func text(_ cs: Int) -> String {
        let t = split(cs)
        let tail = "\(p2(t.m)).\(p2(t.s)),\(p2(t.hh))"
        return t.h > 0 ? "\(t.h).\(tail)" : tail
    }

    /// De seks cifre MMSSHH (timer indgår ikke)
    static func digits6(_ cs: Int) -> [Int] {
        let t = split(cs)
        return [t.m / 10, t.m % 10, t.s / 10, t.s % 10, t.hh / 10, t.hh % 10]
    }

    static func cs(ms: Double) -> Int { Int((ms / 10 + 1e-7).rounded(.down)) }
}
