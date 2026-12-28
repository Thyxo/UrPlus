// Hvad stopuret skal ramme (port af Stopwatchplus/src/targets.js, routines.js og live.js).
// Hver rutine har sine egne tal og sin egen aktivering.
import Foundation

struct StopRoutine: Codable, Identifiable, Equatable {
    enum Mode: String, Codable, CaseIterable {
        case number, sequence, date, card, list, choice
        var name: String {
            switch self {
            case .number: return "Tal"
            case .sequence: return "Række"
            case .date: return "Dato"
            case .card: return "Kort i stak"
            case .list: return "Liste"
            case .choice: return "Tilskuerens valg"
            }
        }
    }
    enum Place: String, Codable, CaseIterable {
        case auto, hundredths, seconds, all, minutes, laps
        var name: String {
            switch self {
            case .auto: return "Automatisk"
            case .hundredths: return "__.__,XX"
            case .seconds: return "__.XX,XX"
            case .all: return "XX.XX,XX"
            case .minutes: return "XX.XX,__"
            case .laps: return "På runder"
            }
        }
    }

    var id = UUID().uuidString
    var name = "Ny rutine"
    var help = ""
    var mode = Mode.number
    /// Tallet, rækken, datoen (DDMMÅÅ) eller listen (én linje pr. tilskuer)
    var text = ""
    var place = Place.auto
    /// Række: cifre pr. runde
    var per = 2
    /// Stop tager det sidste tal i rækken
    var stopTakes = true
    /// Dato: "today", "tomorrow", "custom", "clock"
    var date = "tomorrow"
    var plusMinutes = 0
    /// Kort
    var stack = "mnemonica"
    var customStack = ""
    var card = "AS"
    var offset = 0
    var fromBottom = false
    /// Liste: næste linje
    var line = 0

    // Aktivering
    var blind = false
    var jumpTol = 0
    var partial = true
    var continueLaps = false
    var armAfter = 0
    var honestRuns = 0
    var once = false
    var honestAfterHit = false

    var options: ForceOptions {
        ForceOptions(active: true, blind: blind, jumpTol: jumpTol, partial: partial, continueLaps: continueLaps, armAfter: max(0, armAfter), honestAfterHit: honestAfterHit)
    }

    static let builtin: [StopRoutine] = [
        make("blank", "Tom rutine", "Almindeligt stopur, indtil du skriver et tal.") { $0.place = .hundredths },
        make("choice", "Tilskuerens valg", "Tallet, datoen eller kortet fra relæet, hjemmeskærmen eller det usynlige tastatur.") { $0.mode = .choice },
        make("hh", "To sidste cifre", "De stopper, når de vil. Hundrededelene bliver dit tal.") { $0.text = "37"; $0.place = .hundredths },
        make("honest", "Ærlig prøve først", "Første forsøg er ægte, andet rammer dit tal.") { $0.text = "07"; $0.place = .hundredths; $0.honestRuns = 1 },
        make("aim", "Ram sekundet", "\"Prøv at stoppe på præcis 10 sekunder.\"") { $0.text = "1037"; $0.place = .seconds },
        make("blind", "Blind stop", "De kigger væk og stopper. Hele tiden bliver dit tal.") { $0.text = "1437"; $0.blind = true },
        make("acaan", "Kort i stakken", "De nævner et kort. Stoppet viser kortets plads.") { $0.mode = .card; $0.place = .hundredths; $0.armAfter = 1 },
        make("lotto", "Lotto-række", "Runde 6 gange og Stop: 7 tal.") { $0.mode = .sequence; $0.text = "5 12 17 23 28 31 36" },
        make("phone", "Telefonnummer", "Runde 3 gange og Stop: 8 cifre.") { $0.mode = .sequence; $0.text = "12345678" },
        make("pin", "PIN-kode", "Ét ciffer pr. runde. Runde 3 gange og Stop.") { $0.mode = .sequence; $0.text = "2580"; $0.per = 1 },
        make("tomorrow", "I morgens dato", "Runde, Runde, Stop: dag, måned, år.") { $0.mode = .date; $0.place = .laps },
        make("clock", "Klokken lige nu", "Runde, Stop: time og minut.") { $0.mode = .date; $0.date = "clock"; $0.place = .laps },
        make("birthday", "Fødselsdag", "Runde, Runde, Stop: dag, måned, år.") { $0.mode = .date; $0.date = "custom"; $0.text = "240387"; $0.place = .laps },
        make("year", "Fødselsår", "Runde, Stop: 19 og 87.") { $0.text = "1987"; $0.place = .laps },
        make("zip", "Postnummer", "\"Stop på 20 sekunder\": 00.21,00.") { $0.text = "2100"; $0.place = .seconds },
        make("book", "Bogtest", "Side, linje og ord på runderne. Ny linje for hver tilskuer.") { $0.mode = .list; $0.text = "47 12 05\n112 08 03"; $0.place = .laps },
    ]

    private static func make(_ id: String, _ name: String, _ help: String, _ f: (inout StopRoutine) -> Void) -> StopRoutine {
        var r = StopRoutine(id: id, name: name, help: help)
        f(&r)
        return r
    }

    // MARK: Planen

    static func only(_ s: String) -> String { s.filter { $0.isASCII && $0.isNumber } }

    /// "05 12 17,23" → 05 12 17 23; "12345678" → 12 34 56 78 (per = 2)
    static func items(_ text: String, per: Int) -> [String] {
        text.split(whereSeparator: { !($0.isASCII && $0.isNumber) }).flatMap { p -> [String] in
            let n = Int((Double(p.count) / Double(per)).rounded(.up)) * per
            let s = Array(String(repeating: "0", count: n - p.count) + p)
            return stride(from: 0, to: n, by: per).map { String(s[$0..<($0 + per)]) }
        }
    }

    private static func pattern(_ digits: String, _ place: Place) -> Pattern {
        let p = place == .auto || place == .laps ? (digits.count <= 2 ? .hundredths : digits.count <= 4 ? .seconds : .all) : place
        let n = p == .hundredths ? 2 : p == .all ? 6 : 4
        let d = (String(repeating: "0", count: n) + digits).suffix(n).map { $0.wholeNumberValue as Int? }
        switch p {
        case .hundredths: return Pattern([nil, nil, nil, nil] + d)
        case .minutes: return Pattern(d + [nil, nil])
        case .all: return Pattern(d)
        default: return Pattern([nil, nil] + d)
        }
    }

    /// Kan cifrene stå som en tid? (minutter og sekunder under 60)
    static func isTime(_ digits: String) -> Bool {
        guard (1...6).contains(digits.count) else { return false }
        return pattern(String(repeating: "0", count: 6 - digits.count) + digits, .all).isValid
    }

    var lines: [String] { text.split(separator: "\n").map(String.init).filter { !Self.only($0).isEmpty } }

    func plan(choice: Choice?, cryptext: Bool, now: Date = Date(), calendar: Calendar = .current) -> StopPlan {
        var p = StopPlan()
        func laps(_ it: [String], per: Int = 2) {
            p.laps = it.map { per == 1 ? Pattern([nil, nil, nil, nil, nil, $0.last?.wholeNumberValue]) : Self.pattern($0, .hundredths) }
            p.stopTakesNextLap = stopTakes
            let n = it.count - (stopTakes ? 1 : 0)
            p.summary = it.joined(separator: " · ") + (n > 0 ? " (\(n) × Runde\(stopTakes ? ", så Stop" : ""))" : " (Stop)")
        }
        func single(_ d: String, _ pl: Place) {
            if pl == .laps { laps(Self.items(d, per: 2)) } else {
                p.stop = Self.pattern(d, pl)
                p.summary = "Stop på \(p.stop!.text)"
            }
        }
        switch mode {
        case .number:
            let d = Self.only(text)
            if d.isEmpty { p.error = "Skriv et tal" } else { single(d, place) }
        case .sequence:
            let it = Self.items(text, per: per)
            if it.isEmpty { p.error = "Skriv mindst ét tal" } else { laps(it, per: per) }
        case .date:
            let d: String
            if date == "custom" { d = Self.only(text) } else {
                var t = now
                if date == "clock" { t = now.addingTimeInterval(Double(plusMinutes) * 60) }
                if date == "tomorrow" { t = calendar.date(byAdding: .day, value: 1, to: now) ?? now }
                let c = calendar.dateComponents([.year, .month, .day, .hour, .minute], from: t)
                d = date == "clock" ? StopFormat.p2(c.hour!) + StopFormat.p2(c.minute!)
                    : StopFormat.p2(c.day!) + StopFormat.p2(c.month!) + StopFormat.p2(c.year! % 100)
            }
            if date == "custom" && d.count != 6 { p.error = "Datoen skal være DDMMÅÅ" }
            else if place == .seconds { single(String(d.prefix(4)), .seconds) }
            else { single(d, place) }
        case .card:
            placeCard(card, &p)
        case .list:
            let l = lines
            if l.isEmpty { p.error = "Listen er tom"; break }
            let i = ((line % l.count) + l.count) % l.count
            if place == .laps { laps(Self.items(l[i], per: 2)) } else { single(String(Self.only(l[i]).suffix(6)), .auto) }
            p.summary = "Linje \(i + 1) af \(l.count): \(p.summary)"
        case .choice:
            guard let c = choice else { p.error = "Venter på tilskuerens valg"; break }
            if !c.card.isEmpty { placeCard(c.card, &p); break }
            let d = c.digits.isEmpty && cryptext ? Cryptext.digits(c.text) : c.digits
            if d.isEmpty { p.error = "Valget er et ord uden tal"; break }
            // 3 cifre og flere rammes kun usynligt på runder. Kigger de væk, kan hele tiden sættes.
            if d.count <= 2 || (blind && Self.isTime(d)) { single(d, .auto) } else {
                laps(Self.items(d, per: 2))
            }
        }
        if ([p.stop].compactMap { $0 } + p.laps).contains(where: { !$0.isValid }) { p.error = "Minutter og sekunder skal være 00-59" }
        if p.error != nil { p.stop = nil; p.laps = [] }
        return p
    }

    private func placeCard(_ code: String, _ p: inout StopPlan) {
        guard let cards = Stacks.cards(stack, custom: customStack) else { p.error = "Egen stak skal have 52 forskellige kort"; return }
        guard let k = Card.parse(code), let pos = Stacks.position(k.code, in: cards, offset: offset, fromBottom: fromBottom) else { p.error = "Vælg et kort"; return }
        guard (1...99).contains(pos) else { p.error = "Pladsen er over 99"; return }
        let two = StopFormat.p2(pos)
        p.stop = place == .seconds ? Pattern([nil, nil] + two.map { $0.wholeNumberValue as Int? } + [nil, nil]) : Self.pattern(two, .hundredths)
        p.summary = "\(k.label) er nr. \(pos): Stop på \(p.stop!.text)"
    }
}
