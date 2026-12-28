// Hurtig selvtest af Model/ (kører også på Linux): swiftc ios/UrPlus/Model/*.swift ios/Tests/main.swift -o /tmp/t && /tmp/t
import Foundation

var fails = 0, count = 0
func check(_ ok: Bool, _ what: String, line: Int = #line) {
    count += 1
    if !ok { fails += 1; print("FEJL linje \(line): \(what)") }
}
func eq<T: Equatable>(_ a: T, _ b: T, _ what: String = "", line: Int = #line) { check(a == b, "\(what) \(a) ≠ \(b)", line: line) }

struct RNG {
    var a: UInt32
    mutating func next() -> Double {
        a &+= 0x6d2b79f5
        var t = a
        t = (t ^ (t >> 15)) &* (t | 1)
        t ^= t &+ (t ^ (t >> 7)) &* (t | 61)
        return Double(t ^ (t >> 14)) / 4294967296
    }
}

// MARK: Format
eq(StopFormat.text(0), "00.00,00")
eq(StopFormat.text(359_999), "59.59,99")
eq(StopFormat.text(360_000), "1.00.00,00")
eq(StopFormat.text(4_338_405), "12.03.04,05")

// MARK: Planer
func routine(_ id: String, _ f: (inout StopRoutine) -> Void = { _ in }) -> StopRoutine {
    var r = StopRoutine.builtin.first { $0.id == id }!
    f(&r)
    return r
}
var cal = Calendar(identifier: .gregorian)
cal.timeZone = TimeZone(identifier: "Europe/Copenhagen")!
let newYear = cal.date(from: DateComponents(year: 2026, month: 12, day: 31, hour: 22, minute: 45))!
func plan(_ r: StopRoutine, _ c: Choice? = nil, cryptext: Bool = false) -> StopPlan { r.plan(choice: c, cryptext: cryptext, now: newYear, calendar: cal) }

eq(plan(routine("hh")).stop!.text, "––.––,37")
eq(plan(routine("aim")).stop!.text, "––.10,37")
eq(plan(routine("zip")).stop!.text, "––.21,00")
eq(plan(routine("blind") { $0.text = "240387" }).stop!.text, "24.03,87")
check(plan(routine("blind") { $0.text = "7500" }).error != nil, "75 sekunder afvises")
eq(plan(routine("lotto")).laps.count, 7)
eq(plan(routine("pin")).laps.map(\.text), ["––.––,–2", "––.––,–5", "––.––,–8", "––.––,–0"])
eq(plan(routine("tomorrow")).laps.map { $0.text.suffix(2) }, ["01", "01", "27"], "nytårsaften → 010127")
eq(plan(routine("clock")).laps.map { $0.text.suffix(2) }, ["22", "45"])
eq(plan(routine("year")).laps.map { $0.text.suffix(2) }, ["19", "87"])
eq(plan(routine("acaan") { $0.card = "KD" }).stop!.text, "––.––,26", "K♦ i Mnemonica")
eq(plan(routine("book") { $0.line = 3 }).laps.map { $0.text.suffix(2) }, ["01", "12", "08", "03"])
check(plan(routine("blank")).error != nil, "tom rutine har intet mål")
for r in StopRoutine.builtin where r.id != "blank" && r.id != "choice" { check(plan(r).error == nil, r.id) }
for s in Stacks.all { eq(Set(s.cards).count, 52, s.id); check(s.cards.allSatisfy { Card.parse($0)?.code == $0 }, s.id) }
eq(Cryptext.digits("mads"), "59841")
eq(plan(routine("choice"), Choice(text: "mads"), cryptext: true).laps.map { $0.text.suffix(2) }, ["05", "98", "41"])
check(plan(routine("choice"), Choice(text: "mads")).error != nil, "ord uden Cryptext")
eq(plan(routine("choice"), Choice(text: "Hjerter konge", card: "KH")).stop!.text, "––.––,35")
eq(plan(routine("choice"), Choice(text: "37", digits: "37")).stop!.text, "––.––,37")

// MARK: Motoren
func rig(_ r: StopRoutine, _ o: ((inout ForceOptions) -> Void)? = nil) -> Stopwatch {
    let p = plan(r)
    var opt = r.options
    o?(&opt)
    return Stopwatch(engine: ForceEngine(plan: { p }, options: { opt }))
}
do {
    let s = rig(routine("hh"))
    s.start(1000)
    s.stop(1000 + 8614)
    eq(StopFormat.text(s.totalCs(99999)), "00.08,37", "samme sekund")
    // nyt stop i samme forsøg går aldrig baglæns
    s.start(20000); s.stop(22300)
    check(s.totalCs(0) > 837 && s.totalCs(0) % 100 == 37, "rammer igen og stiger")
    check(s.reset(), "der var et ramt mål")
    eq(s.state, .idle)
}
do {
    let s = rig(routine("lotto"))
    s.start(0)
    var t = 0.0
    for _ in 0..<6 { t += 1430; s.lap(t) }
    s.stop(t + 1200)
    eq(s.laps.map { $0 % 100 }, [5, 12, 17, 23, 28, 31])
    eq(s.currentLapCs(0) % 100, 36)
    eq(s.sumLaps + s.currentLapCs(0), s.totalCs(0))
}
do {
    let s = rig(routine("hh"), { $0.active = false })
    s.start(0); s.stop(5123)
    eq(s.totalCs(0), 512, "force fra = ægte tid")
    let a = rig(routine("acaan"))
    a.start(0); a.stop(520)
    eq(a.totalCs(0), 52, "under 1 sek. er ægte")
}
do {
    // gem, luk appen i 5 sek., gendan
    let s = rig(routine("hh"))
    s.start(0)
    let sv = s.saved(3000, wall: 100_000)
    let b = rig(routine("hh"))
    b.restore(sv, 50, wall: 105_000)
    eq(b.totalCs(50), 800)
    check((try? JSONDecoder().decode(Stopwatch.Saved.self, from: JSONEncoder().encode(sv))) != nil, "gemmes")
}
eq(Stopwatch.extremes([45, 18, 13, 15])!.fast, 2)
eq(Stopwatch.extremes([45, 18, 13, 15])!.slow, 0)
check(Stopwatch.extremes([45]) == nil, "én omgang har ingen farve")

// Tilfældige tilskuere: rammer, intet synligt spring, aldrig baglæns
do {
    var g = RNG(a: 2026)
    var hits = 0, visible = 0, back = 0, sums = 0
    let n = 4000
    for _ in 0..<n {
        let two = Int(g.next() * 100)
        let s = rig(routine("hh") { $0.text = StopFormat.p2(two) })
        let t0 = g.next() * 5000
        s.start(t0)
        var t = t0 + 50 + pow(g.next(), 2) * 900_000
        if g.next() < 0.3 { s.lap(t0 + (t - t0) * g.next()) }
        let x = s.totalCs(t)
        s.stop(t)
        let f = s.totalCs(t)
        if f % 100 == two { hits += 1 }
        let sx = x / 100, sf = f / 100
        if sx != sf && !(f > x && sf == sx + 1 && 100 - x % 100 <= 25) && !(f < x && sf == sx - 1 && x % 100 < 12) { visible += 1 }
        s.start(t + 100)
        var prev = s.displayMs(t + 100)
        for _ in 0..<20 { t += 37; let d = s.displayMs(t + 100); if d < prev - 1e-6 { back += 1 }; prev = d }
        s.stop(t + 100)
        if s.sumLaps + s.currentLapCs(t + 100) != s.totalCs(t + 100) { sums += 1 }
    }
    check(Double(hits) / Double(n) > 0.98, "ramt \(hits)/\(n)")
    eq(visible, 0, "synlige spring"); eq(back, 0, "baglæns"); eq(sums, 0, "sum")
    var ok = 0, all = 0
    for _ in 0..<1500 {
        let d = (0..<4).map { _ in Int(g.next() * 100) }
        let s = rig(routine("lotto") { $0.text = d.map(StopFormat.p2).joined(separator: " ") })
        s.start(0)
        var t = 0.0
        for _ in 0..<3 { t += 120 + g.next() * 4000; s.lap(t) }
        s.stop(t + 120 + g.next() * 4000)
        all += 4
        ok += zip(s.laps + [s.currentLapCs(0)], d).filter { $0 % 100 == $1 }.count
    }
    check(Double(ok) / Double(all) > 0.995, "runder ramt \(ok)/\(all)")
    var blind = 0
    for _ in 0..<500 {
        let s = rig(routine("blind")); s.start(0); s.stop(300 + g.next() * 60000)
        if s.totalCs(0) % 6000 == 1437 { blind += 1 }
    }
    eq(blind, 500, "blind")
}

// MARK: Valget
eq(Choice.digits("2403", kind: .date, source: "", at: 1)!.text, "24. marts")
eq(Choice.digits("240387", kind: .date, source: "", at: 1)!.text, "24. marts 1987")
eq(Choice.digits("14102008", kind: .date, source: "", at: 1)!.text, "14. oktober 2008")
check(Choice.digits("3102", kind: .date, source: "", at: 1) == nil, "31. februar")
eq(Choice.digits("1410", kind: .date, source: "", at: 1)!.hour, 14)
check(Choice.digits("2410", kind: .date, source: "", at: 1)!.hour == nil, "24.10 er ikke et klokkeslæt")
eq(Choice.digits("745", kind: .clock, source: "", at: 1)!.text, "07.45")
eq(Choice.digits("122", kind: .card, source: "", at: 1)!.text, "Hjerter dame")
eq(Choice.input("QH", kind: .card, source: "", at: 1)!.text, "Hjerter dame")
eq(Choice.word("queen of hearts", source: "", at: 1)!.card, "QH")
eq(Choice.word("Paris", source: "", at: 1)!.text, "Paris")
eq(Choice.wheels(h: 2, m: 12, s: 0, kind: .card, at: 1)!.card, "QH")
eq(Choice.wheels(h: 0, m: 24, s: 3, kind: .date, at: 1)!.text, "24. marts")
eq(Choice.wheels(h: 0, m: 37, s: 0, kind: .number, at: 1)!.digits, "37")
eq(Choice.wheels(h: 0, m: 5, s: 9, kind: .number, at: 1)!.digits, "509")

// MARK: Relæet
let room: [String: Any] = ["google": ["q": "Paris", "at": 200.0, "via": "keys"], "kort": ["card": "7H", "at": 100.0],
                           "force": ["digits": "59841", "name": "Mads", "by": "noter", "at": 150.0]]
eq(UrRelay.choice(room, after: 0, lockKind: .date)!.text, "Paris")
check(UrRelay.choice(room, after: 200, lockKind: .date) == nil, "gammelt bruges ikke igen")
eq(UrRelay.choice(["google": ["q": "07.45", "at": 9.0, "via": "ur"], "kort": ["card": "7H", "at": 5.0]], after: 0, lockKind: .date)!.text, "Hjerter syv", "egne peeks springes over")
eq(UrRelay.choice(["force": ["digits": "59841", "name": "Mads", "at": 150.0]], after: 0, lockKind: .date)!.text, "Mads")
check(UrRelay.choice(["force": ["digits": "37", "by": "stopwatch", "at": 150.0]], after: 0, lockKind: .date) == nil, "stopurets eget")
eq(UrRelay.choice(["lock": ["digits": "2403", "done": true, "at": 5.0] as [String: Any]], after: 0, lockKind: .date)!.text, "24. marts")
check(UrRelay.choice(["lock": ["digits": "2403", "done": true, "own": true, "at": 5.0] as [String: Any]], after: 0, lockKind: .date) == nil, "din egen kode")
eq(UrRelay.choice(["google": ["q": "ryan gosl", "at": 9.0], "person": ["q": "ryan gosl", "name": "Ryan Gosling"]], after: 0, lockKind: .date)!.text, "Ryan Gosling")

// MARK: Afsløringer
var s = Secrets()
let date = Choice.digits("1410", kind: .date, source: "", at: 1)!
check(Reveal.alarm(s, nil) == nil, "intet valg = almindelig liste")
eq(Reveal.alarm(s, date)!.time, "14.10"); eq(Reveal.alarm(s, date)!.label, "14. oktober")
eq(Reveal.alarm(s, Choice.digits("0745", kind: .clock, source: "", at: 1)!)!.subtitle, "Alarm")
s.alarmLabel = "Ring til {valg}"; s.alarmHour = 9; s.alarmMinute = 5
eq(Reveal.alarm(s, Choice(text: "Sofie"))!.label, "Ring til Sofie"); eq(Reveal.alarm(s, Choice(text: "Sofie"))!.time, "09.05")
s.alarmLabel = "{kort}"
check(Reveal.alarm(s, Choice(text: "Sofie")) == nil, "intet kort = ingen alarm")
eq(Reveal.ring(label: "", fallback: "Tidtagning", s, nil), "Tidtagning")
eq(Reveal.ring(label: "", fallback: "Tidtagning", s, Choice(text: "Paris")), "Paris")
eq(Reveal.ring(label: "Pasta", fallback: "Tidtagning", s, Choice(text: "Paris")), "Pasta")
s.ringOverride = true
eq(Reveal.ring(label: "Pasta", fallback: "Tidtagning", s, Choice(text: "Paris")), "Paris")
eq(Reveal.merged([AlarmItem(hour: 7), AlarmItem(hour: 23)], AlarmItem(hour: 14)).map(\.hour), [7, 14, 23])
eq(Secrets.load(Data("{\"room\":\"abc\"}".utf8)).room, "abc"); eq(Secrets.load(Data("{\"room\":\"abc\"}".utf8)).alarmHour, 14)
eq(Secrets.load(try! JSONEncoder().encode(s)), s)
eq(HiddenPad.key(x: 0.5, y: 0.9), 0); eq(HiddenPad.key(x: 0.99, y: 0.6), 9); eq(HiddenPad.key(x: 0.1, y: 0.05), 1); eq(HiddenPad.key(x: 0.1, y: 0.9), 10)

// MARK: Hjemmeskærmen
let geo = HomeGeo(W: 1179, H: 2556, bg: "#000000", pagesTop: 180, pagesH: 1800, dotsTop: 2060, dotsH: 496, dockTop: nil, dockH: nil, icon: 180,
                  cols: [80, 360, 640, 920], rows: [200, 500, 800, 1100, 1400, 1700], occupied: Array(repeating: Array(repeating: "1111", count: 6), count: 3), notes: nil)
func cell(_ r: Int, _ c: Int) -> HomeGeo.Cell { .init(row: r, col: c) }
eq(geo.digitAt(cell(3, 1)), 1); eq(geo.digitAt(cell(5, 3)), 9); eq(geo.digitAt(cell(2, 2)), 0); check(geo.digitAt(cell(5, 0)) == nil, "kolonne 1")
do {
    var h = HomeInput(kind: .date)
    // 24/03: frem, frem, tilbage, frem
    h.swiped(from: 0, to: 1, cell: cell(3, 2), geo: geo); h.swiped(from: 1, to: 2, cell: cell(4, 1), geo: geo)
    check(h.result == nil, "halv dato")
    h.swiped(from: 2, to: 1, cell: cell(2, 2), geo: geo); h.swiped(from: 1, to: 2, cell: cell(3, 3), geo: geo)
    eq(h.result, "2403")
    var k = HomeInput(kind: .card)
    k.swiped(from: 0, to: 1, cell: cell(5, 2), geo: geo); k.swiped(from: 1, to: 2, cell: cell(3, 0), geo: geo)
    eq(k.result, "JH", "række 4 kolonne 2-4 = 10 J Q, 3. nederste række = hjerter")
}

// MARK: Ur-tekster
eq(ClockText.length(90), "1.30"); eq(ClockText.length(2700), "45.00"); eq(ClockText.length(3600), "1.00.00")
eq(ClockText.words(2700), "45 min."); eq(ClockText.words(61), "1 min. og 1 sek."); eq(ClockText.words(3903), "1 t., 5 min. og 3 sek.")
eq(ClockText.countdown(2699.2), "45.00"); eq(ClockText.countdown(0), "00.00"); eq(ClockText.countdown(3600), "1.00.00")
eq(ClockText.repeatText([1]), "Hver mandag"); eq(ClockText.repeatText([1, 3]), "Man. og ons."); eq(ClockText.repeatText([]), "Aldrig")
eq(AlarmItem(days: [1]).subtitle, "Alarm, hver mandag")
let cph = TimeZone(identifier: "Europe/Copenhagen")!
eq(ClockText.offset(zone: TimeZone(identifier: "America/New_York")!, home: cph, now: newYear), "I dag, -6 T.")
eq(ClockText.offset(zone: cph, home: cph, now: newYear), "I dag, +0 T.")
eq(ClockText.offset(zone: TimeZone(identifier: "Asia/Kolkata")!, home: cph, now: newYear), "I morgen, +4.30 T.")
do {
    var a = AlarmItem(hour: 7, minute: 30, on: true)
    eq(cal.component(.day, from: a.next(after: newYear, calendar: cal)!), 1)
    a.days = [1]   // 31-12-2026 er en torsdag
    eq(cal.component(.day, from: a.next(after: newYear, calendar: cal)!), 4)
    a.on = false
    check(a.next(after: newYear, calendar: cal) == nil, "slået fra")
    var t = TimerItem(length: 60)
    t.start(newYear)
    eq(t.remaining(newYear.addingTimeInterval(10)), 50)
    t.pause(newYear.addingTimeInterval(10)); eq(t.remaining(newYear.addingTimeInterval(99)), 50)
    t.start(newYear); t.rush(newYear, seconds: 5)
    eq(t.remaining(newYear.addingTimeInterval(2.5)), 25); eq(t.remaining(newYear.addingTimeInterval(5)), 0)
    t.pause(newYear.addingTimeInterval(2.5)); eq(t.left, 25)
}

// MARK: Byer
let path = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("../UrPlus/Resources/cities.txt")
let cities = City.parse((try? String(contentsOf: path, encoding: .utf8)) ?? "")
check(cities.count > 500, "byer \(cities.count)")
check(cities.allSatisfy { City.letters.contains($0.letter) }, "bogstav \(cities.filter { !City.letters.contains($0.letter) }.map(\.name))")
eq(Set(cities.map(\.id)).count, cities.count, "ens byer")
eq(City.match(cities, "paris")!.name, "Paris"); eq(City.match(cities, "Copenhagen")!.name, "København"); eq(City.match(cities, "japan")!.name, "Tokyo")
check(City.match(cities, "banan") == nil, "ikke en by")
eq(City.search(cities, "køb").first?.name, "København"); eq(City.search(cities, "new y").first?.name, "New York")
check(cities.allSatisfy { TimeZone(identifier: $0.zone) != nil }, "tidszoner \(cities.filter { TimeZone(identifier: $0.zone) == nil }.map(\.zone))")
let letters = cities.map(\.letter)
check(zip(letters, letters.dropFirst()).allSatisfy { City.letters.firstIndex(of: $0)! <= City.letters.firstIndex(of: $1)! }, "rækkefølge")

// MARK: Toner
eq(Tone.wav(seconds: 1).count, 44 + Tone.rate * 2)
eq(Ringtones.file("Radial", in: ["Reflection.m4r", "Radial-EncoreInfinitum.m4r"]), "Radial-EncoreInfinitum.m4r")
eq(Ringtones.file("Lille fugl", in: ["LittleBird-EncoreInfinitum.m4r"]), "LittleBird-EncoreInfinitum.m4r")

print(fails == 0 ? "OK: \(count) tjek" : "\(fails) af \(count) fejlede")
exit(fails == 0 ? 0 : 1)
