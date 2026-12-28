// Tilskuerens valg. Alle input-metoder (relæet, hjemmeskærmen, det usynlige tastatur, timerens hjul, menuen)
// ender som ét `Choice`, og alle effekter læser det samme.
import Foundation

/// Hvad cifre betyder
enum InputKind: String, Codable, CaseIterable {
    case number, date, clock, card

    var name: String {
        switch self {
        case .number: return "Tal"
        case .date: return "Dato"
        case .clock: return "Klokkeslæt"
        case .card: return "Spillekort"
        }
    }

    /// Antal cifre på den falske hjemmeskærm (ét pr. sideskift)
    var homeDigits: Int { self == .date || self == .clock ? 4 : 2 }
}

struct Choice: Codable, Equatable {
    /// Teksten, som den skal stå på en alarm: "Paris", "Hjerter dame", "24. marts", "37"
    var text = ""
    /// Cifrene, hvis valget er et tal, en dato eller et klokkeslæt
    var digits = ""
    /// Kortkode "QH"
    var card = ""
    /// Klokkeslæt, som valget peger på (dato 14/10 → 14.10)
    var hour: Int?
    var minute: Int?
    /// Hvor det kom fra, og hvornår (ms)
    var source = ""
    var at = 0.0

    var isEmpty: Bool { text.isEmpty }

    static let months = ["januar", "februar", "marts", "april", "maj", "juni", "juli", "august", "september", "oktober", "november", "december"]

    /// "Hjerter dame"
    static func cardName(_ c: Card) -> String { c.danishName.prefix(1).uppercased() + c.danishName.dropFirst() }

    /// Fri tekst (ord, by, kort …). Er det et kort, et tal eller en dato, genkendes det.
    static func word(_ s: String, source: String, at: Double) -> Choice? {
        let t = s.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty else { return nil }
        if t.allSatisfy({ $0.isASCII && $0.isNumber }), t.count <= 8 { return digits(t, kind: .number, source: source, at: at) }
        var c = Choice(text: t, source: source, at: at)
        if let k = Card.parse(t), t.count <= 24 {
            c.text = cardName(k)
            c.card = k.code
        }
        return c
    }

    /// Cifre, tolket efter `kind`. nil, hvis de ikke giver mening (fx 45. januar).
    static func digits(_ s: String, kind: InputKind, source: String, at: Double) -> Choice? {
        let d = s.filter { $0.isASCII && $0.isNumber }
        let n = d.compactMap(\.wholeNumberValue)
        var c = Choice(source: source, at: at)
        c.digits = d
        switch kind {
        case .number:
            guard !d.isEmpty else { return nil }
            c.text = d
            setClock(&c, from: n)
        case .clock:
            guard n.count == 3 || n.count == 4 else { return nil }
            let v = Int(d)!, h = v / 100, m = v % 100
            guard h < 24, m < 60 else { return nil }
            c.hour = h; c.minute = m
            c.text = "\(StopFormat.p2(h)).\(StopFormat.p2(m))"
        case .date:
            guard n.count == 4 || n.count == 6 || n.count == 8 else { return nil }
            let day = n[0] * 10 + n[1], mon = n[2] * 10 + n[3]
            let len = [31, 29, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31]
            guard (1...12).contains(mon), (1...len[mon - 1]).contains(day) else { return nil }
            c.text = "\(day). \(months[mon - 1])"
            if n.count == 8 { c.text += " " + d.suffix(4) }
            if n.count == 6 { c.text += " \(n[4] * 10 + n[5] > 30 ? "19" : "20")\(d.suffix(2))" }
            if day < 24 { c.hour = day; c.minute = mon }
        case .card:
            // Som på låseskærmen i SecretKeys: værdi 1-13, så kulør 1-4 (CHaSeD)
            guard n.count == 2 || n.count == 3, let last = n.last, (1...4).contains(last) else { return nil }
            let v = Int(d.dropLast())!
            guard (1...13).contains(v) else { return nil }
            return card(["C", "H", "S", "D"][last - 1], v, source: source, at: at)
        }
        return c
    }

    static func card(_ suit: String, _ value: Int, source: String, at: Double) -> Choice? {
        guard (1...13).contains(value), let s = Suit.allCases.first(where: { $0.letter == suit }) else { return nil }
        let k = Card(value, s)
        return Choice(text: cardName(k), card: k.code, source: source, at: at)
    }

    /// Kortkode fra hjemmeskærmen ("QH") eller cifre
    static func input(_ s: String, kind: InputKind, source: String, at: Double) -> Choice? {
        if kind == .card, let k = Card.parse(s) { return Choice(text: cardName(k), card: k.code, source: source, at: at) }
        return digits(s, kind: kind, source: source, at: at)
    }

    private static func setClock(_ c: inout Choice, from n: [Int]) {
        guard n.count == 3 || n.count == 4 else { return }
        let v = n.reduce(0) { $0 * 10 + $1 }
        if v / 100 < 24, v % 100 < 60 { c.hour = v / 100; c.minute = v % 100 }
    }

    /// Timerens hjul som input. Tal: cifrene, der står på hjulene. Dato: min. = dag, sek. = måned.
    /// Klokkeslæt: timer og min. Kort: timer = kulør (1 ♣, 2 ♥, 3 ♠, 4 ♦), min. = værdi.
    static func wheels(h: Int, m: Int, s: Int, kind: InputKind, at: Double) -> Choice? {
        let src = "Hjulene"
        switch kind {
        case .number:
            let v = h > 0 ? "\(h)\(StopFormat.p2(m))\(StopFormat.p2(s))" : s > 0 ? "\(m > 0 ? "\(m)" : "")\(m > 0 ? StopFormat.p2(s) : "\(s)")" : "\(m)"
            return digits(v, kind: .number, source: src, at: at)
        case .date: return digits(StopFormat.p2(m) + StopFormat.p2(s), kind: .date, source: src, at: at)
        case .clock: return digits(StopFormat.p2(h) + StopFormat.p2(m), kind: .clock, source: src, at: at)
        case .card:
            guard (1...4).contains(h) else { return nil }
            return card(["C", "H", "S", "D"][h - 1], m, source: src, at: at)
        }
    }
}

// MARK: - Relæet

/// Felterne i relæ-rummet (fælles kontrakt med SecretKeys, Fake Google, Noter+, Calc+; ændr aldrig, tilføj kun).
/// Læser: google {q,at,via}, inject {q,at}, force {digits,name,by,at}, kort {card|q,at}, lock {digits,at,done,own}, person {q,name,ok,at}, urCmd {id,at,cmd}.
/// Skriver: result {value,digits,forced,by:"stopwatch",at} (som Stopwatch+) og ur {kind,time,text,at}.
enum UrRelay {
    static let via = "ur"

    static func num(_ v: Any?) -> Double {
        if let n = v as? NSNumber { return n.doubleValue }
        if let s = v as? String { return Double(s) ?? 0 }
        return 0
    }

    /// Det nyeste valg i rummet, der er nyere end `after` (ms)
    static func choice(_ st: [String: Any], after: Double, lockKind: InputKind) -> Choice? {
        var all: [Choice] = []
        func field(_ k: String) -> [String: Any]? {
            guard let f = st[k] as? [String: Any], num(f["at"]) > after else { return nil }
            return f
        }
        if let g = field("google"), g["via"] as? String != via, let q = g["q"] as? String,
           var c = Choice.word(q, source: g["via"] as? String == "keys" ? "SecretKeys" : "Fake Google", at: num(g["at"])) {
            // Fuldt navn, slået op af Peek-appen
            if let p = st["person"] as? [String: Any], p["q"] as? String == q, p["weak"] as? Bool != true,
               let name = p["name"] as? String, !name.isEmpty { c.text = name }
            all.append(c)
        }
        if let f = field("kort"), let q = (f["card"] ?? f["q"]) as? String, let k = Card.parse(q) {
            all.append(Choice(text: Choice.cardName(k), card: k.code, source: "Kort", at: num(f["at"])))
        }
        if let f = field("force"), f["by"] as? String != "stopwatch" {
            let name = f["name"] as? String ?? "", d = "\(f["digits"] ?? "")"
            if var c = Choice.digits(d, kind: .number, source: "Noter+", at: num(f["at"])) {
                if !name.isEmpty { c.text = name }
                all.append(c)
            }
        }
        if let l = field("lock"), l["done"] as? Bool == true, l["own"] as? Bool != true,
           let c = Choice.digits("\(l["digits"] ?? "")", kind: lockKind, source: "Låseskærm", at: num(l["at"])) {
            all.append(c)
        }
        return all.max { $0.at < $1.at }
    }

    struct Command: Equatable { var id: String, cmd: String, at: Double }

    static func command(_ st: [String: Any]) -> Command? {
        guard let c = st["urCmd"] as? [String: Any], let cmd = c["cmd"] as? String else { return nil }
        return Command(id: "\(c["id"] ?? num(c["at"]))", cmd: cmd, at: num(c["at"]))
    }

    static func result(cs: Int, forced: Bool, now: Double) -> [String: Any] {
        let t = StopFormat.text(cs)
        return ["result": ["value": t, "digits": t.filter(\.isNumber), "forced": forced, "by": "stopwatch", "at": now] as [String: Any]]
    }

    /// Det, tilskueren selv stillede (peek). `share`: vis det også i Peek-appen og på uret, som en søgning.
    static func peek(kind: String, time: String, text: String, share: Bool, now: Double) -> [String: Any] {
        var p: [String: Any] = ["ur": ["kind": kind, "time": time, "text": text, "at": now] as [String: Any]]
        if share {
            let q = text.isEmpty ? time : "\(time) \(text)"
            p["google"] = ["q": q, "at": now, "via": via] as [String: Any]
            p["googleLive"] = ["q": q, "at": now, "done": true] as [String: Any]
        }
        return p
    }
}
