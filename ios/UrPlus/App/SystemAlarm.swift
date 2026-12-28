// iPhonens egen alarm (AlarmKit, iOS 26): ringer også på en låst telefon, med vores tekst på den ægte skærm.
// Mens appen er fremme, ringer den selv (RingView), og systemets alarm slås fra lige inden.
import ActivityKit
import AlarmKit
import AppIntents
import SwiftUI

struct RingMeta: AlarmMetadata {}

struct SystemSpec: Equatable {
    var id: UUID
    var date: Date
    /// Ugentlig gentagelse: time, minut og dage (1 = mandag)
    var hour = 0
    var minute = 0
    var days: Set<Int> = []
    var title: String
    /// "Gentag" eller "Snooze". Tom = kun stop
    var again: String
}

@MainActor
final class SystemAlarm {
    private var wanted: [UUID: SystemSpec] = [:]
    private var job: Task<Void, Never>?

    var allowed: Bool { AlarmManager.shared.authorizationState == .authorized }
    var denied: Bool { AlarmManager.shared.authorizationState == .denied }

    func ask() async -> Bool {
        (try? await AlarmManager.shared.requestAuthorization()) == .authorized
    }

    /// Gør telefonens alarmer til præcis disse
    func sync(_ specs: [SystemSpec]) {
        let new = Dictionary(uniqueKeysWithValues: specs.map { ($0.id, $0) })
        guard new != wanted else { return }
        let old = wanted
        wanted = new
        let before = job
        job = Task {
            await before?.value
            for id in old.keys where new[id] != old[id] { try? AlarmManager.shared.cancel(id: id) }
            guard allowed else { return }
            for s in specs where old[s.id] != s { await add(s) }
        }
    }

    /// Ved start: ryd det, en tidligere kørsel satte op, så intet ringer to gange
    func clean() {
        for a in (try? AlarmManager.shared.alarms) ?? [] where a.state != .alerting { try? AlarmManager.shared.cancel(id: a.id) }
        wanted = [:]
    }

    func cancel(_ id: UUID) {
        wanted[id] = nil
        let before = job
        job = Task {
            await before?.value
            try? AlarmManager.shared.cancel(id: id)
        }
    }

    private func add(_ s: SystemSpec) async {
        let stop = AlarmButton(text: "Stop", textColor: .white, systemImageName: "stop.fill")
        let again = AlarmButton(text: LocalizedStringResource(stringLiteral: s.again), textColor: .white, systemImageName: "repeat")
        let alert = AlarmPresentation.Alert(title: LocalizedStringResource(stringLiteral: s.title), stopButton: stop,
                                            secondaryButton: s.again.isEmpty ? nil : again, secondaryButtonBehavior: s.again.isEmpty ? nil : .custom)
        let attributes = AlarmAttributes<RingMeta>(presentation: AlarmPresentation(alert: alert), metadata: RingMeta(), tintColor: .orange)
        let schedule: Alarm.Schedule
        if s.days.isEmpty { schedule = .fixed(s.date) } else {
            let names: [Locale.Weekday] = [.monday, .tuesday, .wednesday, .thursday, .friday, .saturday, .sunday]
            schedule = .relative(.init(time: .init(hour: s.hour, minute: s.minute), repeats: .weekly(s.days.sorted().map { names[$0 - 1] })))
        }
        let config = AlarmManager.AlarmConfiguration<RingMeta>(countdownDuration: nil, schedule: schedule, attributes: attributes,
                                                               stopIntent: StopRingIntent(id: s.id), secondaryIntent: s.again.isEmpty ? nil : AgainIntent(id: s.id),
                                                               sound: .default)
        _ = try? await AlarmManager.shared.schedule(id: s.id, configuration: config)
    }
}

struct StopRingIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "Stop"
    static let isDiscoverable = false
    @Parameter(title: "Alarm") var alarm: String

    init() {}
    init(id: UUID) { alarm = id.uuidString }

    func perform() async throws -> some IntentResult {
        await MainActor.run { if let id = UUID(uuidString: alarm) { AppModel.shared.systemStopped(id) } }
        return .result()
    }
}

struct AgainIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "Gentag"
    static let isDiscoverable = false
    @Parameter(title: "Alarm") var alarm: String

    init() {}
    init(id: UUID) { alarm = id.uuidString }

    func perform() async throws -> some IntentResult {
        await MainActor.run { if let id = UUID(uuidString: alarm) { AppModel.shared.systemAgain(id) } }
        // iPhonen skal nå at sætte den nye alarm, før appen fryses igen
        try? await Task.sleep(for: .seconds(1))
        return .result()
    }
}
