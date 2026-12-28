// De hemmelige indstillinger og reglerne for, hvordan tilskuerens valg havner i appen.
import Foundation

struct Secrets: Codable, Equatable {
    // Input
    var room = "keys"
    var relay = true
    /// Hvad cifre betyder (hjemmeskærm, usynligt tastatur, hjul, låseskærm)
    var kind = InputKind.date
    /// Usynligt tastatur i det tomme felt i Verdensur
    var pad = true
    /// Timerens hjul er input
    var wheels = false

    // Stopur
    var force = true
    var routine = "blank"
    var routines = StopRoutine.builtin
    var cryptext = false
    var holdPeek = true

    // Alarm i listen
    var alarmOn = true
    var alarmLabel = "{valg}"
    /// "choice": klokkeslættet kommer fra valget, når det kan. Ellers `alarmHour`/`alarmMinute`
    var alarmFromChoice = true
    var alarmHour = 14
    var alarmMinute = 10
    var alarmEnabled = false

    // Når det ringer
    var ringOn = true
    var ringLabel = "{valg}"
    /// Også når tidtagningen har sin egen beskrivelse
    var ringOverride = false
    /// "Ring på signal": sekunder fra signalet
    var signalSeconds = 5.0
    var volumeSignal = false

    // Verdensur
    var cityOn = true

    // Peek
    var sendPeek = true
    var sharePeek = false

    // Telefonen
    var background = true
    var systemAlarm = true
    var toneAccount = ""

    static let tokens: [(id: String, name: String)] = [("{valg}", "Valget"), ("{tal}", "Cifrene"), ("{kort}", "Kortet")]

    var active: StopRoutine {
        get { routines.first { $0.id == routine } ?? StopRoutine.builtin[0] }
        set { if let i = routines.firstIndex(where: { $0.id == routine }) { routines[i] = newValue } }
    }

    init() {}

    /// Nye felter må ikke slette gamle indstillinger
    static func load(_ data: Data?) -> Secrets {
        guard let data, let saved = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let base = try? JSONSerialization.jsonObject(with: JSONEncoder().encode(Secrets())) as? [String: Any] else { return Secrets() }
        if let d = try? JSONSerialization.data(withJSONObject: base.merging(saved) { $1 }), let s = try? JSONDecoder().decode(Secrets.self, from: d) { return s }
        return Secrets()
    }

    static func cleanRoom(_ s: String) -> String {
        String(s.lowercased().filter { ($0.isASCII && ($0.isLetter || $0.isNumber)) || $0 == "-" }.prefix(40))
    }
}

enum Reveal {
    /// Teksten med valget sat ind. nil, hvis et fletteord mangler (så må teksten ikke vises).
    static func fill(_ t: String, _ c: Choice?) -> String? {
        guard t.contains("{") else { return t }
        guard let c else { return nil }
        let card = Card.parse(c.card).map(Choice.cardName) ?? ""
        var out = t
        for (k, v) in [("{valg}", c.text), ("{tal}", c.digits), ("{kort}", card)] where out.contains(k) {
            if v.isEmpty { return nil }
            out = out.replacingOccurrences(of: k, with: v)
        }
        return out.trimmingCharacters(in: .whitespaces)
    }

    static let alarmID = UUID(uuidString: "5EC2E7A1-0000-4000-8000-000000000001")!

    /// Alarmen, der "hele tiden har ligget der". nil = listen er helt almindelig.
    static func alarm(_ s: Secrets, _ c: Choice?) -> AlarmItem? {
        guard s.alarmOn, let c, let label = fill(s.alarmLabel, c) else { return nil }
        var a = AlarmItem(id: alarmID, hour: s.alarmHour, minute: s.alarmMinute, label: label, on: s.alarmEnabled)
        if s.alarmFromChoice, let h = c.hour, let m = c.minute { a.hour = h; a.minute = m }
        // Er valget selv klokkeslættet, skal det ikke også stå som tekst
        if a.time == label { a.label = "" }
        return a
    }

    /// Teksten på skærmen, når det ringer
    static func ring(label: String, fallback: String, _ s: Secrets, _ c: Choice?) -> String {
        if s.ringOn, label.isEmpty || s.ringOverride, let t = fill(s.ringLabel, c), !t.isEmpty { return t }
        return label.isEmpty ? fallback : label
    }

    static func merged(_ alarms: [AlarmItem], _ secret: AlarmItem?) -> [AlarmItem] {
        (alarms + [secret].compactMap { $0 }).enumerated().sorted { ($0.element.sortKey, $0.offset) < ($1.element.sortKey, $1.offset) }.map(\.element)
    }
}

/// Det usynlige tastatur: 3 × 4 som på Telefon (1-9, slet, 0, slet)
enum HiddenPad {
    /// Tasten under et punkt (0…1 i feltet). 10 = slet
    static func key(x: Double, y: Double) -> Int? {
        guard x >= 0, x < 1, y >= 0, y < 1 else { return nil }
        let c = Int(x * 3), r = Int(y * 4)
        return r < 3 ? r * 3 + c + 1 : c == 1 ? 0 : 10
    }
}
