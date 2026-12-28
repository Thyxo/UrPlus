// Kun til CI: åbn appen på en bestemt skærm (UR_SCREEN), så den kan fotograferes og sammenlignes med den ægte.
import Foundation

@MainActor
enum Screens {
    static private(set) var name = ""

    static func prepare(_ app: AppModel) {
        #if targetEnvironment(simulator)
        guard let s = ProcessInfo.processInfo.environment["UR_SCREEN"] else { return }
        name = s
        app.beginDemo()
        app.recents = Decoy.recents
        app.alarms = Decoy.alarms
        app.wheel = [0, 45, 0]
        switch s {
        case "alarms", "alarms-edit", "alarm-add", "alarm-sound": app.tab = .alarms
        case "stop", "dial", "laps": app.tab = .stopwatch; app.dial = s == "dial"
        case "timers", "timers-run", "timer-sound": app.tab = .timers
        default: app.tab = .world
        }
        if s == "timers-run" { app.startTimer(2700, label: "", sound: "Radial", fromWheel: false) }
        if s == "laps" { app.startStop(); for i in 0..<4 { usleep([310_000, 180_000, 420_000, 260_000][i]); app.lapReset() }; app.startStop() }
        if s == "ring" { app.ringing = .init(id: UUID(), timer: TimerItem(length: 60), text: "Tidtagning", again: "Gentag") }
        if s == "ring-long" { app.ringing = .init(id: UUID(), timer: TimerItem(length: 60), text: "Husk at tage kagen ud af ovnen inden klokken er seks", again: "Gentag") }
        if s == "panel" { DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { app.openPanel() } }
        #endif
    }
}
