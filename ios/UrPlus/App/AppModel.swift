// Binder det hele: urets egne data (byer, alarmer, tidtagninger, stopur), tilskuerens valg og de hemmelige greb.
import Observation
import SwiftUI
import UIKit

enum MainTab: Hashable { case world, alarms, stopwatch, timers }

@MainActor @Observable
final class AppModel {
    static let shared = AppModel()

    // MARK: Urets data

    var tab = MainTab.world { didSet { if tab != oldValue { left(oldValue) } } }
    var cities: [City] { didSet { save("cities", cities) } }
    var alarms: [AlarmItem] { didSet { save("alarms", alarms); syncSystem() } }
    var timers: [TimerItem] { didSet { save("timers", timers); syncSystem() } }
    var recents: [RecentTimer] { didSet { save("recents", recents) } }
    /// Hjulene i Tidtagninger
    var wheel = [0, 15, 0] { didSet { wheelTouched = true; UserDefaults.standard.set(wheel, forKey: "ur.wheel") } }
    @ObservationIgnored private(set) lazy var allCities: [City] = {
        let u = Bundle.main.url(forResource: "cities", withExtension: "txt")
        return City.parse(u.flatMap { try? String(contentsOf: $0, encoding: .utf8) } ?? "")
    }()

    // MARK: Det hemmelige

    var secrets: Secrets {
        didSet {
            guard secrets != oldValue else { return }
            save("secrets", secrets)
            if secrets.relay != oldValue.relay || Secrets.cleanRoom(secrets.room) != Secrets.cleanRoom(oldValue.room) { connect() }
            publish()
        }
    }
    /// Tilskuerens valg, og det, der vises lige nu (skifter aldrig, mens det ses)
    private(set) var choice: Choice? { didSet { save("choice", choice) } }
    private(set) var shownAlarm: AlarmItem?
    private(set) var shownCity: City?
    private(set) var status = Relay.Status.off
    var panelOpen = false
    /// Sort skærm, som en låst telefon
    var black = false { didSet { idle() } }
    var ringing: Ring?
    let home = FakeHome()
    /// Hemmelig alarm: slået til/fra eller slettet af tilskueren
    private var hiddenAlarmOn: Bool?
    private var hiddenAlarmGone = false
    private var hiddenCityGone = false

    struct Ring: Equatable, Identifiable {
        var id: UUID
        var timer: TimerItem?
        var alarm: AlarmItem?
        var text: String
        var again: String
    }

    // MARK: Stopuret

    @ObservationIgnored private(set) var stopwatch = Stopwatch()
    /// Ændres ved hvert tryk, så visningen følger med
    private(set) var stopRev = 0
    var dial = false
    private(set) var lastRun: (total: Int, laps: [Int])?
    private(set) var honestLeft = 0
    private(set) var stopLog: [ForceEngine.Entry] = []

    @ObservationIgnored private let relay = Relay()
    @ObservationIgnored let sound = Sound()
    @ObservationIgnored private let system = SystemAlarm()
    @ObservationIgnored private let volume = VolumeKey()
    @ObservationIgnored private var tick: Timer?
    @ObservationIgnored private var active = false
    @ObservationIgnored private var wheelTouched = false
    @ObservationIgnored private var muted: Set<UUID> = []
    @ObservationIgnored private var due: [UUID: Date] = [:]
    /// Kun valg, der er nyere end sidste nulstilling, bruges (ms)
    @ObservationIgnored private var armedAt: Double { didSet { UserDefaults.standard.set(armedAt, forKey: "ur.armedAt") } }
    @ObservationIgnored private var lastCommand = UserDefaults.standard.string(forKey: "ur.command") ?? ""
    @ObservationIgnored private var taps: [Date] = []
    @ObservationIgnored private var padDigits: String?
    @ObservationIgnored private var demo = false

    static var nowMs: Double { (Date().timeIntervalSince1970 * 1000).rounded() }
    /// Går også videre, mens telefonen sover
    static var clock: Double { Double(clock_gettime_nsec_np(CLOCK_MONOTONIC_RAW)) / 1e6 }

    init() {
        let d = UserDefaults.standard
        func read<T: Decodable>(_ k: String, _: T.Type) -> T? { d.data(forKey: "ur." + k).flatMap { try? JSONDecoder().decode(T.self, from: $0) } }
        cities = read("cities", [City].self) ?? [City(name: "København", country: "Danmark", zone: "Europe/Copenhagen"),
                                                 City(name: "New York", country: "USA", zone: "America/New_York")]
        alarms = read("alarms", [AlarmItem].self) ?? Decoy.alarms
        timers = read("timers", [TimerItem].self) ?? []
        recents = read("recents", [RecentTimer].self) ?? Decoy.recents
        secrets = Secrets.load(d.data(forKey: "ur.secrets"))
        choice = read("choice", Choice.self)
        armedAt = d.double(forKey: "ur.armedAt")
        if let w = d.array(forKey: "ur.wheel") as? [Int], w.count == 3 { wheel = w }
        if armedAt == 0 { armedAt = Self.nowMs; d.set(armedAt, forKey: "ur.armedAt") }
        wheelTouched = false
        makeStopwatch()
        if let s = read("stopwatch", Stopwatch.Saved.self) { stopwatch.restore(s, Self.clock, wall: Self.nowMs) }
        honestLeft = secrets.active.honestRuns
        relay.onState = { [weak self] st in MainActor.assumeIsolated { self?.received(st) } }
        relay.onStatus = { [weak self] s in MainActor.assumeIsolated { self?.status = s } }
        Screens.prepare(self)
        publish(force: true)
        if !demo { system.clean() }
        syncSystem()
        connect()
        tick = Timer.scheduledTimer(withTimeInterval: 0.1, repeats: true) { [weak self] _ in MainActor.assumeIsolated { self?.beat() } }
    }

    private func save<T: Encodable>(_ k: String, _ v: T) {
        guard !demo, let d = try? JSONEncoder().encode(v) else { return }
        UserDefaults.standard.set(d, forKey: "ur." + k)
    }

    /// Kun til skærmbilleder i CI: intet gemmes
    func beginDemo() { demo = true }

    // MARK: Forrest og bagest

    func becameActive() {
        active = true
        let now = Date()
        // Det, iPhonen selv har ringet med imens, er overstået
        if ringing == nil {
            timers.removeAll { $0.end.map { $0 < now.addingTimeInterval(-2) } ?? false }
            for i in alarms.indices where alarms[i].days.isEmpty && alarms[i].on {
                if let d = due[alarms[i].id], d < now.addingTimeInterval(-2) { alarms[i].on = false; alarms[i].snoozedUntil = nil }
            }
        }
        publish()
        connect()
        if secrets.volumeSignal { volume.start { [weak self] in self?.signal() } }
        idle()
    }

    func wentBackground() {
        active = false
        muted = []
        volume.stop()
        saveStopwatch()
        // Skærmen ses ikke: det nye må gerne lægges ind nu
        publish(force: true)
        syncSystem()
        keepAlive()
    }

    private func keepAlive() {
        let waiting = !timers.isEmpty || shownAlarms.contains { $0.on }
        sound.keepAlive(!active && secrets.background && secrets.relay && secrets.ringOn && waiting)
    }

    private func idle() { UIApplication.shared.isIdleTimerDisabled = black || home.performing }

    // MARK: Relæet

    func connect() {
        if secrets.relay && !demo { relay.listen(secrets.room) } else { relay.stop() }
    }

    private func received(_ st: [String: Any]) {
        if let c = UrRelay.command(st), c.id != lastCommand {
            lastCommand = c.id
            UserDefaults.standard.set(c.id, forKey: "ur.command")
            if Self.nowMs - c.at < 60_000 {
                switch c.cmd {
                case "ring": signal()
                case "reset": resetTrick()
                case "black": black = true
                default: break
                }
            }
        }
        if let c = UrRelay.choice(st, after: max(armedAt, choice?.at ?? 0), lockKind: secrets.kind) { choose(c) }
        else if var now = choice, let same = UrRelay.choice(st, after: armedAt, lockKind: secrets.kind), same.at == now.at, same.text != now.text {
            // Det fulde navn er slået op bagefter
            now.text = same.text
            choose(now)
        }
    }

    // MARK: Valget

    func choose(_ c: Choice) {
        choice = c
        hiddenAlarmOn = nil
        hiddenAlarmGone = false
        hiddenCityGone = false
        publish()
        syncSystem()
    }

    /// Ny tilskuer: alt er almindeligt igen, og gamle ord i rummet tæller ikke
    func resetTrick() {
        armedAt = Self.nowMs
        choice = nil
        hiddenAlarmOn = nil
        hiddenAlarmGone = false
        hiddenCityGone = false
        padDigits = nil
        honestLeft = secrets.active.honestRuns
        publish(force: true)
        syncSystem()
    }

    /// Panik: ingen force, intet valg
    func panic() {
        secrets.force = false
        resetTrick()
    }

    /// Ses fanen lige nu?
    private func visible(_ t: MainTab) -> Bool { active && tab == t && !home.performing && !black && ringing == nil && !panelOpen }

    private func publish(force: Bool = false) {
        if force || !visible(.alarms) {
            var a = hiddenAlarmGone ? nil : Reveal.alarm(secrets, choice)
            if let on = hiddenAlarmOn { a?.on = on }
            if a != shownAlarm { shownAlarm = a }
        }
        if force || !visible(.world) {
            let c = secrets.cityOn && !hiddenCityGone ? choice.flatMap { City.match(allCities, $0.text) } : nil
            let new = c.flatMap { x in cities.contains { $0.id == x.id } ? nil : x }
            if new != shownCity { shownCity = new }
        }
    }

    var shownAlarms: [AlarmItem] { Reveal.merged(alarms, shownAlarm) }
    /// Byen ligger næstsidst, så den ikke ligner noget nyt
    var shownCities: [City] {
        guard let c = shownCity else { return cities }
        var a = cities
        a.insert(c, at: min(1, a.count))
        return a
    }

    // MARK: Byer

    func add(_ c: City) { if !cities.contains(where: { $0.id == c.id }) { cities.append(c) } }

    func removeCity(_ c: City) {
        if c.id == shownCity?.id { shownCity = nil; hiddenCityGone = true } else { cities.removeAll { $0.id == c.id } }
    }

    func moveCities(_ from: IndexSet, _ to: Int) {
        var a = shownCities
        a.move(fromOffsets: from, toOffset: to)
        // Er rækkefølgen rettet af tilskueren, er byen en almindelig by fra nu af
        if shownCity != nil { hiddenCityGone = true; shownCity = nil }
        cities = a
    }

    // MARK: Alarmer

    func saveAlarm(_ a: AlarmItem, isNew: Bool) {
        var a = a
        a.snoozedUntil = nil
        if a.id == Reveal.alarmID {
            // Tilskueren har rettet den: nu er den en almindelig alarm
            a.id = UUID()
            hiddenAlarmGone = true
            shownAlarm = nil
        }
        if let i = alarms.firstIndex(where: { $0.id == a.id }) { alarms[i] = a } else { alarms.append(a) }
        if isNew { peek("alarm", a.time, a.label) }
        askSystem()
    }

    func removeAlarm(_ id: UUID) {
        if id == Reveal.alarmID { hiddenAlarmGone = true; shownAlarm = nil; syncSystem() } else { alarms.removeAll { $0.id == id } }
    }

    func setAlarm(_ id: UUID, on: Bool) {
        if id == Reveal.alarmID {
            hiddenAlarmOn = on
            shownAlarm?.on = on
            syncSystem()
        } else if let i = alarms.firstIndex(where: { $0.id == id }) {
            alarms[i].on = on
            alarms[i].snoozedUntil = nil
        }
        if on { askSystem() }
    }

    // MARK: Tidtagninger

    func startTimer(_ length: Int, label: String, sound: String, fromWheel: Bool) {
        guard length > 0 else { return }
        var t = TimerItem(length: length, label: label, sound: sound)
        t.start(Date())
        withAnimation(.snappy) {
            timers.append(t)
            recents.removeAll { $0.length == length && $0.label == label }
            recents.insert(RecentTimer(length: length, label: label, sound: sound), at: 0)
            if recents.count > 20 { recents.removeLast() }
        }
        // Et startet hjul er en rigtig tidtagning, ikke et hemmeligt input
        wheelTouched = false
        if fromWheel { peek("timer", ClockText.length(length), label) }
        askSystem()
    }

    func toggleTimer(_ id: UUID) {
        guard let i = timers.firstIndex(where: { $0.id == id }) else { return }
        if timers[i].end == nil { timers[i].start(Date()) } else { timers[i].pause(Date()) }
    }

    func removeTimer(_ id: UUID) { withAnimation(.snappy) { timers.removeAll { $0.id == id } } }

    /// Signalet: den kørende tidtagning ringer om lidt. Kører ingen, ringer en ny.
    func signal() {
        guard ringing == nil else { return }
        let s = max(1, secrets.signalSeconds)
        if let i = timers.indices.filter({ timers[$0].end != nil }).min(by: { timers[$0].remaining(Date()) < timers[$1].remaining(Date()) }) {
            timers[i].rush(Date(), seconds: s)
        } else {
            var t = TimerItem(length: Int(s.rounded(.up)), sound: Ringtones.standard)
            t.end = Date().addingTimeInterval(s)
            timers.append(t)
        }
    }

    // MARK: Når det ringer

    private func beat() {
        let now = Date()
        // Slå telefonens egen alarm fra, lige før vi selv ringer
        if active {
            for (id, d) in due where d.timeIntervalSince(now) < 1.6 && !muted.contains(id) {
                muted.insert(id)
                system.cancel(id)
            }
        }
        guard ringing == nil, active || !(secrets.systemAlarm && system.allowed) else { return }
        if let t = timers.first(where: { $0.end.map { $0 <= now } ?? false }) {
            if let e = t.end, now.timeIntervalSince(e) < 60 { ring(timer: t) } else { timers.removeAll { $0.id == t.id } }
        } else if let a = shownAlarms.first(where: { a in due[a.id].map { $0 <= now && now.timeIntervalSince($0) < 60 } ?? false && a.on }) {
            ring(alarm: a)
        }
    }

    private func ring(timer t: TimerItem) {
        let r = Ring(id: t.id, timer: t, text: Reveal.ring(label: t.label, fallback: "Tidtagning", secrets, choice), again: "Gentag")
        timers.removeAll { $0.id == t.id }
        show(r, t.sound)
    }

    private func ring(alarm a: AlarmItem) {
        let r = Ring(id: a.id, alarm: a, text: Reveal.ring(label: a.label, fallback: "Alarm", secrets, choice), again: a.snooze ? "Snooze" : "")
        due[a.id] = nil
        show(r, a.sound)
    }

    private func show(_ r: Ring, _ tone: String) {
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
        panelOpen = false
        sheetsClosed += 1
        ringing = r
        if !demo { sound.start(tone) }
    }

    /// Ark lukkes, når det ringer
    private(set) var sheetsClosed = 0

    func stopRing() {
        guard let r = ringing else { return }
        sound.stop()
        withAnimation(.easeOut(duration: 0.25)) { ringing = nil }
        finished(r.id)
    }

    func againRing() {
        guard let r = ringing else { return }
        sound.stop()
        withAnimation(.easeOut(duration: 0.25)) { ringing = nil }
        again(timer: r.timer, alarm: r.alarm)
    }

    private func again(timer: TimerItem?, alarm: AlarmItem?) {
        if var t = timer {
            muted.remove(t.id)
            t.left = 0
            t.start(Date())
            timers.append(t)
        } else if let a = alarm, let i = alarms.firstIndex(where: { $0.id == a.id }) {
            muted.remove(a.id)
            alarms[i].snoozedUntil = Date().addingTimeInterval(Double(a.snoozeMinutes) * 60)
        } else if alarm != nil {
            hiddenAlarmOn = false
            shownAlarm?.on = false
        }
    }

    /// En alarm uden gentagelse slår sig selv fra
    private func finished(_ id: UUID) {
        muted.remove(id)
        due[id] = nil
        if let i = alarms.firstIndex(where: { $0.id == id }) {
            alarms[i].snoozedUntil = nil
            if alarms[i].days.isEmpty { alarms[i].on = false }
        } else if id == Reveal.alarmID { setAlarm(id, on: false) }
        syncSystem()
        publish()
    }

    // MARK: Telefonens egen alarm

    var systemAllowed: Bool { system.allowed }
    var systemDenied: Bool { system.denied }

    /// Spørg om lov (iOS viser sit eget spørgsmål én gang)
    func askSystem() {
        guard secrets.systemAlarm, !demo, !system.allowed, !system.denied else { return }
        Task { if await system.ask() { syncSystem() } }
    }

    /// Stop på den låste skærm
    func systemStopped(_ id: UUID) {
        timers.removeAll { $0.id == id }
        finished(id)
    }

    /// Gentag eller Snooze på den låste skærm
    func systemAgain(_ id: UUID) {
        system.cancel(id)
        let t = timers.first { $0.id == id }, a = shownAlarms.first { $0.id == id }
        timers.removeAll { $0.id == id }
        again(timer: t, alarm: a)
        syncSystem()
    }

    private func syncSystem() {
        guard !demo else { return }
        let now = Date()
        due = [:]
        var specs: [SystemSpec] = []
        for t in timers {
            guard let e = t.end, e > now else { continue }
            due[t.id] = e
            specs.append(SystemSpec(id: t.id, date: e, title: Reveal.ring(label: t.label, fallback: "Tidtagning", secrets, choice), again: "Gentag"))
        }
        for a in shownAlarms {
            guard let d = a.next(after: now) else { continue }
            due[a.id] = d
            var s = SystemSpec(id: a.id, date: d, title: Reveal.ring(label: a.label, fallback: "Alarm", secrets, choice), again: a.snooze ? "Snooze" : "")
            if a.snoozedUntil == nil, !a.days.isEmpty { s.hour = a.hour; s.minute = a.minute; s.days = a.days }
            specs.append(s)
        }
        system.sync(secrets.systemAlarm ? specs.filter { !muted.contains($0.id) } : [])
        keepAlive()
    }

    // MARK: Stopuret

    private func makeStopwatch() {
        let e = ForceEngine(plan: { [weak self] in MainActor.assumeIsolated { self?.stopPlan } },
                            options: { [weak self] in MainActor.assumeIsolated { self?.stopOptions ?? ForceOptions(active: false) } })
        e.onLog = { [weak self] x in MainActor.assumeIsolated { self?.logged(x) } }
        stopwatch = Stopwatch(engine: e)
    }

    var stopPlan: StopPlan { secrets.active.plan(choice: choice, cryptext: secrets.cryptext) }
    var stopOptions: ForceOptions {
        var o = secrets.active.options
        o.active = secrets.force && honestLeft == 0
        return o
    }

    private func logged(_ e: ForceEngine.Entry) {
        stopLog.insert(e, at: 0)
        if stopLog.count > 30 { stopLog.removeLast() }
        guard secrets.sendPeek, !e.lap || e.result != .natural else { return }
        relay.send(UrRelay.result(cs: e.shown, forced: e.result != .natural, now: Self.nowMs))
    }

    func startStop() {
        let t = Self.clock
        if stopwatch.state == .running { stopwatch.stop(t, analog: dial) } else { stopwatch.start(t) }
        changed()
    }

    func lapReset() {
        switch stopwatch.state {
        case .running: stopwatch.lap(Self.clock, analog: dial)
        case .stopped:
            let honest = honestLeft > 0
            lastRun = (stopwatch.totalCs(0), stopwatch.laps + (stopwatch.laps.isEmpty ? [] : [stopwatch.currentLapCs(0)]))
            let hit = stopwatch.reset()
            if honest { honestLeft -= 1 }
            if hit {
                if secrets.active.once { secrets.force = false }
                if secrets.active.mode == .list { secrets.active.line += 1 }
            }
        case .idle: return
        }
        changed()
    }

    private func changed() {
        stopRev += 1
        saveStopwatch()
    }

    private func saveStopwatch() { save("stopwatch", stopwatch.saved(Self.clock, wall: Self.nowMs)) }

    // MARK: Peek

    private func peek(_ kind: String, _ time: String, _ text: String) {
        guard secrets.sendPeek, !demo else { return }
        lastPeek = "\(time) \(text)".trimmingCharacters(in: .whitespaces)
        relay.send(UrRelay.peek(kind: kind, time: time, text: text, share: secrets.sharePeek, now: Self.nowMs))
    }

    private(set) var lastPeek = ""

    // MARK: Greb

    func openPanel() {
        guard ringing == nil else { return }
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
        sheetsClosed += 1
        panelOpened = Date()
        panelOpen = true
    }

    private(set) var panelOpened = Date.distantPast

    func panelClosed() {
        honestLeft = secrets.active.honestRuns
        volume.stop()
        if secrets.volumeSignal { volume.start { [weak self] in self?.signal() } }
        publish(force: true)
        syncSystem()
    }

    func perform() {
        guard home.ready else { return }
        panelOpen = false
        resetTrick()
        home.perform()
        idle()
    }

    func homeLaunch(_ rect: CGRect, _ input: String?) {
        if let input, let c = Choice.input(input, kind: secrets.kind, source: "Hjemmeskærmen", at: Self.nowMs) { choose(c) }
        publish(force: true)
        home.launch(from: rect)
        idle()
    }

    /// Det tomme felt i Verdensur (under byerne, over fanerne), hvor det usynlige tastatur ligger
    private func padArea(_ s: CGSize) -> CGRect? {
        let top = L.worldTop + CGFloat(shownCities.count) * L.worldRow + 8, bottom = s.height - 100
        return bottom - top > 200 ? CGRect(x: 0, y: top, width: s.width, height: bottom - top) : nil
    }

    func touched(_ e: TouchSpy.Event, _ size: CGSize) {
        guard !panelOpen else { return }
        switch e {
        case .tap(let p, let time):
            // 5 hurtige tryk øverst til højre = menu
            let low = tab == .stopwatch ? 110.0 : 58.0
            if p.x > size.width - 110, p.y < low {
                let now = Date()
                taps = taps.filter { now.timeIntervalSince($0) < 2.5 } + [now]
                if taps.count >= 5 { taps = []; openPanel() }
                return
            }
            taps = []
            guard padDigits != nil, time < 0.6, let a = padArea(size), a.contains(p), visible(.world),
                  let k = HiddenPad.key(x: (p.x - a.minX) / a.width, y: (p.y - a.minY) / a.height) else { return }
            if k == 10 { padDigits = String(padDigits!.dropLast()) } else if padDigits!.count < 8 { padDigits! += "\(k)" }
        case .hold(let p):
            // Hold øverst til venstre = panik
            if p.x < 100, p.y < 58 {
                panic()
                UIImpactFeedbackGenerator(style: .light).impactOccurred()
            } else if secrets.pad, visible(.world), let a = padArea(size), a.contains(p) {
                padDigits = ""
                UIImpactFeedbackGenerator(style: .soft).impactOccurred(intensity: 0.5)
            }
        }
    }

    /// Fanen forlades: hemmeligt input tæller nu, og det nye kan lægges ind
    private func left(_ old: MainTab) {
        if old == .world, let d = padDigits {
            padDigits = nil
            if let c = Choice.digits(d, kind: secrets.kind, source: "Usynligt tastatur", at: Self.nowMs) { choose(c); return publishFor(tab) }
        }
        if old == .timers, secrets.wheels, wheelTouched, timers.isEmpty,
           let c = Choice.wheels(h: wheel[0], m: wheel[1], s: wheel[2], kind: secrets.kind, at: Self.nowMs) { choose(c) }
        if old == .timers { wheelTouched = false }
        publishFor(tab)
    }

    /// Fanen, der netop åbnes, får det nye med det samme
    private func publishFor(_ t: MainTab) { publish(force: true) }
}

/// Lokkeindhold: opdigtede, almindelige alarmer og tidtagninger
enum Decoy {
    static let alarms: [AlarmItem] = [
        AlarmItem(hour: 5, minute: 45), AlarmItem(hour: 6, minute: 30), AlarmItem(hour: 6, minute: 50, days: [1, 2, 3, 4, 5]),
        AlarmItem(hour: 7, minute: 0), AlarmItem(hour: 7, minute: 15), AlarmItem(hour: 7, minute: 40, label: "Skolemad"),
        AlarmItem(hour: 8, minute: 10), AlarmItem(hour: 9, minute: 30, label: "Hent pakke i Netto"), AlarmItem(hour: 12, minute: 0),
        AlarmItem(hour: 13, minute: 20), AlarmItem(hour: 15, minute: 45, label: "Tandlæge"), AlarmItem(hour: 16, minute: 30),
        AlarmItem(hour: 17, minute: 5, label: "Tænd ovnen"), AlarmItem(hour: 20, minute: 0), AlarmItem(hour: 22, minute: 15, label: "Skrald ud"),
    ]
    static let recents: [RecentTimer] = [45, 10, 8, 25, 3, 12].map { RecentTimer(length: $0 * 60) } + [RecentTimer(length: 90), RecentTimer(length: 390, label: "Æg")]
}
