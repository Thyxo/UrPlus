// Alarmer, tidtagninger og de danske tekster, som iPhonens Ur skriver dem.
import Foundation

struct AlarmItem: Codable, Identifiable, Equatable {
    var id = UUID()
    var hour = 7
    var minute = 0
    /// Ugedage: 1 = mandag … 7 = søndag
    var days: Set<Int> = []
    var label = ""
    var sound = "Radial"
    var snooze = true
    var snoozeMinutes = 9
    var on = false
    /// Næste ring efter snooze
    var snoozedUntil: Date?

    var time: String { "\(StopFormat.p2(hour)).\(StopFormat.p2(minute))" }
    var sortKey: Int { hour * 60 + minute }

    /// "Alarm", "Alarm, hver mandag", "Tandlæge"
    var subtitle: String {
        let l = label.isEmpty ? "Alarm" : label
        let r = ClockText.repeatText(days)
        return r == "Aldrig" ? l : "\(l), \(r.prefix(1).lowercased() + r.dropFirst())"
    }

    /// Næste gang den ringer (nil = slået fra)
    func next(after now: Date, calendar: Calendar = .current) -> Date? {
        guard on else { return nil }
        if let s = snoozedUntil, s > now { return s }
        for i in 0...7 {
            guard let day = calendar.date(byAdding: .day, value: i, to: calendar.startOfDay(for: now)),
                  let d = calendar.date(bySettingHour: hour, minute: minute, second: 0, of: day), d > now else { continue }
            let wd = (calendar.component(.weekday, from: d) + 5) % 7 + 1
            if days.isEmpty || days.contains(wd) { return d }
        }
        return nil
    }
}

struct TimerItem: Codable, Identifiable, Equatable {
    var id = UUID()
    /// Hele længden (sek.)
    var length: Int
    var label = ""
    var sound = "Radial"
    /// Kører til dette tidspunkt. nil = på pause
    var end: Date?
    /// Det, der er tilbage, når den er på pause
    var left: Double = 0
    /// "Ring på signal": fra `from` med `leftFrom` sek. tilbage løber den hurtigere til `end`
    var rushFrom: Date?
    var rushLeft: Double = 0

    func remaining(_ now: Date) -> Double {
        guard let end else { return left }
        if let f = rushFrom, end > f {
            let k = min(1, max(0, now.timeIntervalSince(f) / end.timeIntervalSince(f)))
            return rushLeft * (1 - k)
        }
        return max(0, end.timeIntervalSince(now))
    }

    mutating func start(_ now: Date) { end = now.addingTimeInterval(left > 0 ? left : Double(length)); rushFrom = nil }

    mutating func pause(_ now: Date) {
        left = remaining(now)
        end = nil
        rushFrom = nil
    }

    /// Ring om `seconds`, uanset hvad der står. Er der mindre tilbage, sker intet.
    mutating func rush(_ now: Date, seconds: Double) {
        guard end != nil else { return }
        let r = remaining(now)
        guard r > seconds else { return }
        rushFrom = now
        rushLeft = r
        end = now.addingTimeInterval(seconds)
    }
}

/// En linje under "Seneste"
struct RecentTimer: Codable, Identifiable, Equatable {
    var id = UUID()
    var length: Int
    var label = ""
    var sound = "Radial"
}

enum ClockText {
    static let days = ["mandag", "tirsdag", "onsdag", "torsdag", "fredag", "lørdag", "søndag"]

    /// "Aldrig", "Hver dag", "Hverdage", "Weekender", "Hver mandag", "Man., tirs. og ons."
    static func repeatText(_ d: Set<Int>) -> String {
        if d.isEmpty { return "Aldrig" }
        if d.count == 7 { return "Hver dag" }
        if d == [1, 2, 3, 4, 5] { return "Hverdage" }
        if d == [6, 7] { return "Weekender" }
        if d.count == 1 { return "Hver " + days[d.first! - 1] }
        let short = ["man.", "tirs.", "ons.", "tors.", "fre.", "lør.", "søn."]
        let p = d.sorted().map { short[$0 - 1] }
        let t = p.dropLast().joined(separator: ", ") + " og " + p.last!
        return t.prefix(1).uppercased() + t.dropFirst()
    }

    /// "45.00", "1.30", "1.00.00" (som under Seneste)
    static func length(_ sec: Int) -> String {
        let h = sec / 3600, m = sec / 60 % 60, s = sec % 60
        return h > 0 ? "\(h).\(StopFormat.p2(m)).\(StopFormat.p2(s))" : "\(m).\(StopFormat.p2(s))"
    }

    /// Nedtællingen: "44.59" (hele sekunder rundes op, så den når 0, når den ringer)
    static func countdown(_ sec: Double) -> String {
        let v = max(0, Int((sec - 0.001).rounded(.up)))
        let h = v / 3600, m = v / 60 % 60, s = v % 60
        return h > 0 ? "\(h).\(StopFormat.p2(m)).\(StopFormat.p2(s))" : "\(StopFormat.p2(m)).\(StopFormat.p2(s))"
    }

    /// "45 min.", "1 min. og 30 sek.", "1 t., 5 min. og 3 sek."
    static func words(_ sec: Int) -> String {
        var p: [String] = []
        if sec >= 3600 { p.append("\(sec / 3600) t.") }
        if sec / 60 % 60 > 0 { p.append("\(sec / 60 % 60) min.") }
        if sec % 60 > 0 || p.isEmpty { p.append("\(sec % 60) sek.") }
        return p.count < 2 ? p[0] : p.dropLast().joined(separator: ", ") + " og " + p.last!
    }

    /// Verdensur: "I dag, +0 T.", "I morgen, +8 T.", "I går, -9 T.", halve timer "+5.30 T."
    static func offset(zone: TimeZone, home: TimeZone, now: Date) -> String {
        let d = zone.secondsFromGMT(for: now) - home.secondsFromGMT(for: now)
        var a = Calendar(identifier: .gregorian), b = a
        a.timeZone = home
        b.timeZone = zone
        let da = a.dateComponents([.year, .month, .day], from: now), db = b.dateComponents([.year, .month, .day], from: now)
        let day = (da.year!, da.month!, da.day!) == (db.year!, db.month!, db.day!) ? "I dag" : d > 0 ? "I morgen" : "I går"
        let m = abs(d) / 60
        return "\(day), \(d < 0 ? "-" : "+")\(m / 60)\(m % 60 > 0 ? ".\(StopFormat.p2(m % 60))" : "") T."
    }

    static func clock(_ now: Date, zone: TimeZone) -> String {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = zone
        let p = c.dateComponents([.hour, .minute], from: now)
        return "\(StopFormat.p2(p.hour!)).\(StopFormat.p2(p.minute!))"
    }
}

// MARK: - Byer

struct City: Codable, Equatable, Identifiable, Hashable {
    var name: String
    var country: String
    var zone: String
    var id: String { name + "|" + country }
    var title: String { country.isEmpty ? name : "\(name), \(country)" }
    var timeZone: TimeZone { TimeZone(identifier: zone) ?? .current }

    static func parse(_ text: String) -> [City] {
        text.split(separator: "\n").compactMap {
            let p = $0.split(separator: "|", omittingEmptySubsequences: false).map(String.init)
            return p.count == 3 ? City(name: p[0], country: p[1], zone: p[2]) : nil
        }
    }

    static let letters = "ABCDEFGHIJKLMNOPQRSTUVWXYZÆØÅ".map(String.init)

    /// Bogstavet i listen (É → E, Aarhus → Å, Ürümqi → U)
    var letter: String {
        if name.hasPrefix("Aa") && country == "Danmark" { return "Å" }
        let f = String(name.prefix(1)).uppercased()
        return Self.letters.contains(f) ? f : Self.fold(f).uppercased()
    }

    static func fold(_ s: String) -> String {
        s.replacingOccurrences(of: "ø", with: "oe").replacingOccurrences(of: "Ø", with: "oe")
            .folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "en"))
    }

    static func search(_ all: [City], _ q: String) -> [City] {
        let f = fold(q.trimmingCharacters(in: .whitespaces))
        guard !f.isEmpty else { return all }
        return all.filter { c in
            fold(c.title).split(whereSeparator: { !$0.isLetter && $0 != "." && $0 != "'" }).contains { $0.hasPrefix(f) } || fold(c.title).hasPrefix(f)
        }
    }

    /// Byen, tilskueren nævnte: bynavnet først, ellers landets hovedby
    static func match(_ all: [City], _ word: String) -> City? {
        let f = fold(word.trimmingCharacters(in: .whitespacesAndNewlines))
        guard f.count >= 3 else { return nil }
        if let c = all.first(where: { fold($0.name) == f }) { return c }
        let alias = ["copenhagen": "København", "rome": "Rom", "milan": "Milano", "florence": "Firenze", "venice": "Venedig", "cologne": "Köln",
                     "munich": "München", "hamburg": "Hamborg", "athens": "Athen", "lisbon": "Lissabon", "moscow": "Moskva", "cairo": "Kairo",
                     "nyc": "New York", "la": "Los Angeles", "vienna": "Wien", "warsaw": "Warszawa", "brussels": "Bruxelles", "beograd": "Beograd",
                     "arhus": "Aarhus", "alborg": "Aalborg", "peking": "Beijing", "washington": "Washington D.C.", "geneva": "Geneve",
                     "usa": "New York", "england": "London", "storbritannien": "London", "tyskland": "Berlin", "spanien": "Madrid", "italien": "Rom",
                     "frankrig": "Paris", "japan": "Tokyo", "kina": "Beijing", "australien": "Sydney", "canada": "Toronto", "brasilien": "Rio de Janeiro",
                     "rusland": "Moskva", "indien": "New Delhi", "mexico": "Mexico City", "tyrkiet": "Istanbul", "portugal": "Lissabon"]
        if let a = alias[f], let c = all.first(where: { $0.name == a }) { return c }
        return all.first { !$0.country.isEmpty && fold($0.country) == f }
    }
}
