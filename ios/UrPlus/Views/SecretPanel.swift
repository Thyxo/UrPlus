// Den hemmelige menu: 5 hurtige tryk øverst til højre.
import SwiftUI

struct SecretPanel: View {
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss
    @State private var open: Set<String> = []
    @State private var typed = ""

    var body: some View {
        @Bindable var app = app
        NavigationStack {
            Form {
                now
                Section {
                    HStack(spacing: 10) {
                        PillButton(title: "Perform", icon: "iphone", color: .blue) { app.perform() }.disabled(!app.home.ready)
                        PillButton(title: "Sort skærm", icon: "lock.fill", color: .gray) { app.panelOpen = false; app.black = true }
                    }
                    NavigationLink { HomeSetupView() } label: {
                        RowLabel("Falsk hjemmeskærm", icon: "square.grid.3x3.fill", color: .blue, detail: app.home.ready ? "Sat op" : "Ikke sat op endnu")
                    }
                } footer: { Text("Perform nulstiller og viser din hjemmeskærm. Sort skærm ligner en låst telefon, og dobbelttryk åbner den igen.") }

                input
                stopwatch
                alarm
                ring
                FoldSection("Byen i Verdensur", icon: "globe", color: .teal, id: "city", detail: app.secrets.cityOn ? "Til" : "Fra", open: $open) {
                    Toggle("Nævnt by ligger på listen", isOn: $app.secrets.cityOn)
                } footer: { Text("Nævner de en by eller et land, står byen allerede i Verdensur.") }
                phone
                Section { NavigationLink { HowTo() } label: { RowLabel("Sådan virker det", icon: "book.fill", color: .brown) } }
            }
            .navigationTitle("Menu")
            .navigationBarTitleDisplayMode(.inline)
            .scrollDismissesKeyboard(.interactively)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    // Et ekstra tryk i hjørnet må ikke lukke menuen igen
                    Button("Færdig") { if Date().timeIntervalSince(app.panelOpened) > 1 { dismiss() } }
                }
            }
        }
    }

    // MARK: Lige nu

    private var now: some View {
        Section {
            HStack(spacing: 12) {
                RowIcon(symbol: app.choice == nil ? "hourglass" : "checkmark", color: app.choice == nil ? .gray : .green)
                VStack(alignment: .leading, spacing: 2) {
                    Text(app.choice?.text ?? "Venter på tilskuerens valg").font(.headline)
                    if let c = app.choice { Text(c.source).font(.caption).foregroundStyle(.secondary) }
                }
                Spacer()
                Circle().fill(dot).frame(width: 9, height: 9)
            }
            HStack {
                TextField(app.secrets.kind == .number || typed.isEmpty ? "Skriv valget selv" : "", text: $typed)
                    .autocorrectionDisabled()
                    .onSubmit(use)
                Button("Brug", action: use).disabled(typed.trimmingCharacters(in: .whitespaces).isEmpty)
            }
            Button("Ny tilskuer (nulstil)", role: .destructive) { app.resetTrick() }
            if !app.lastPeek.isEmpty { LabeledContent("De stillede selv", value: app.lastPeek) }
        }
    }

    private var dot: Color {
        switch app.status {
        case .online: return .green
        case .connecting: return .yellow
        case .offline: return .red
        case .off: return .gray
        }
    }

    private func use() {
        let d = typed.filter(\.isNumber), only = !d.isEmpty && typed.allSatisfy { $0.isNumber || " ./-:".contains($0) }
        let c = only ? Choice.digits(d, kind: app.secrets.kind, source: "Menuen", at: AppModel.nowMs) ?? Choice.digits(d, kind: .number, source: "Menuen", at: AppModel.nowMs)
            : Choice.word(typed, source: "Menuen", at: AppModel.nowMs)
        if let c { app.choose(c); typed = "" }
    }

    // MARK: Input

    private var input: some View {
        @Bindable var app = app
        return FoldSection("Input", icon: "hand.tap.fill", color: .indigo, id: "input", detail: app.secrets.kind.name, open: $open) {
            Picker("Cifre betyder", selection: $app.secrets.kind) { ForEach(InputKind.allCases, id: \.self) { Text($0.name) } }
            Toggle("Fra SecretKeys, Fake Google m.fl.", isOn: $app.secrets.relay)
            if app.secrets.relay { FieldRow(title: "Rum", text: $app.secrets.room, prompt: "keys") }
            Toggle("Usynligt tastatur i Verdensur", isOn: $app.secrets.pad)
            Toggle("Hjulene i Tidtagninger", isOn: $app.secrets.wheels)
        } footer: {
            Text("Usynligt tastatur: hold på det tomme felt under byerne, til det tikker. Tryk så cifrene som på Telefon (1-9, nederst i midten 0). De tæller, når du skifter fane. Hjulene: \(wheelHelp)")
        }
    }

    private var wheelHelp: String {
        switch app.secrets.kind {
        case .number: return "tallet, som det står på hjulene."
        case .date: return "min. = dag, sek. = måned."
        case .clock: return "timer og minutter."
        case .card: return "timer = kulør (1 ♣, 2 ♥, 3 ♠, 4 ♦), min. = værdi."
        }
    }

    // MARK: Stopur

    private var stopwatch: some View {
        @Bindable var app = app
        let plan = app.stopPlan
        return FoldSection("Stopur", icon: "stopwatch.fill", color: .orange, id: "stop", detail: app.secrets.force ? app.secrets.active.name : "Fra", open: $open) {
            Toggle("Ram målet", isOn: $app.secrets.force)
            NavigationLink { RoutineList() } label: { LabeledContent("Rutine", value: app.secrets.active.name) }
            NavigationLink { RoutineEdit(r: $app.secrets.active) } label: { LabeledContent("Mål", value: plan.error ?? plan.summary) }
            if app.honestLeft > 0 { Text("\(app.honestLeft) ærligt forsøg først").foregroundStyle(.secondary) }
            Toggle("Ord som Cryptext-tal", isOn: $app.secrets.cryptext)
            Toggle("Hold på tallet = se sidste stop", isOn: $app.secrets.holdPeek)
            if let l = app.stopLog.first {
                LabeledContent("Sidste tryk", value: "\(StopFormat.text(l.shown)) (ægte \(StopFormat.text(l.natural)))")
            }
        } footer: { Text("Kun hundrededelene ændres, og kun i det øjeblik der trykkes. Panik: hold øverst til venstre i et halvt sekund.") }
    }

    // MARK: Alarm

    private var alarm: some View {
        @Bindable var app = app
        return FoldSection("Alarmen i listen", icon: "alarm.fill", color: .red, id: "alarm", detail: app.secrets.alarmOn ? "Til" : "Fra", open: $open) {
            Toggle("Alarmen har ligget der hele tiden", isOn: $app.secrets.alarmOn)
            FieldRow(title: "Beskrivelse", text: $app.secrets.alarmLabel, prompt: "{valg}")
            Tokens(text: $app.secrets.alarmLabel)
            Toggle("Klokkeslæt fra valget", isOn: $app.secrets.alarmFromChoice)
            DatePicker(app.secrets.alarmFromChoice ? "Ellers kl." : "Klokken", selection: clock, displayedComponents: .hourAndMinute)
            Toggle("Slået til", isOn: $app.secrets.alarmEnabled)
            if let a = Reveal.alarm(app.secrets, app.choice ?? sample) {
                LabeledContent(app.choice == nil ? "Eksempel" : "Sådan ser den ud", value: "\(a.time) \(a.subtitle)")
            }
        } footer: { Text("Uden et valg er listen helt almindelig. En dato bliver til klokkeslættet, når dagen er under 24: 14. oktober ligger kl. 14.10.") }
    }

    private var sample: Choice { Choice.digits("1410", kind: .date, source: "", at: 1)! }

    private var clock: Binding<Date> {
        Binding { Calendar.current.date(bySettingHour: app.secrets.alarmHour, minute: app.secrets.alarmMinute, second: 0, of: Date()) ?? Date() }
        set: {
            let c = Calendar.current.dateComponents([.hour, .minute], from: $0)
            app.secrets.alarmHour = c.hour ?? 0
            app.secrets.alarmMinute = c.minute ?? 0
        }
    }

    // MARK: Når det ringer

    private var ring: some View {
        @Bindable var app = app
        return FoldSection("Når det ringer", icon: "bell.fill", color: .pink, id: "ring", detail: app.secrets.ringOn ? "Til" : "Fra", open: $open) {
            Toggle("Skærmen viser valget", isOn: $app.secrets.ringOn)
            FieldRow(title: "Tekst", text: $app.secrets.ringLabel, prompt: "{valg}")
            Tokens(text: $app.secrets.ringLabel)
            Toggle("Også når der er en beskrivelse", isOn: $app.secrets.ringOverride)
            Stepper("Signal: ring efter \(Int(app.secrets.signalSeconds)) sek.", value: $app.secrets.signalSeconds, in: 1...60)
            Toggle("Lydstyrkeknap = signal", isOn: $app.secrets.volumeSignal)
            Button("Prøv: ring efter \(Int(app.secrets.signalSeconds)) sek.") { app.panelOpen = false; app.signal() }
        } footer: { Text("Gælder tidtagninger og alarmer. Uden et valg står der \"Tidtagning\" eller \"Alarm\". Signalet får en kørende tidtagning til at løbe hurtigt ned og ringe, når du vil.") }
    }

    // MARK: Telefonen

    private var phone: some View {
        @Bindable var app = app
        return FoldSection("Peek og telefon", icon: "iphone.gen3", color: .green, id: "phone", open: $open) {
            Toggle("Send det, de selv stiller", isOn: $app.secrets.sendPeek)
            if app.secrets.sendPeek { Toggle("Vis det i Peek og på uret", isOn: $app.secrets.sharePeek) }
            Toggle("Ring også på låst telefon", isOn: $app.secrets.systemAlarm)
            if app.secrets.systemAlarm, !app.systemAllowed {
                Button(app.systemDenied ? "Alarmer er slået fra. Åbn Indstillinger" : "Giv lov til alarmer") {
                    if app.systemDenied, let u = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(u) } else { app.askSystem() }
                }
            }
            Toggle("Hent valget, mens telefonen er låst", isOn: $app.secrets.background)
            FieldRow(title: "Konto under Lyd", text: $app.secrets.toneAccount, prompt: "navn@icloud.com")
        } footer: { Text("Peek: stiller tilskueren en alarm, ser du klokkeslættet, også selvom de sletter den igen. Kontoen er kun teksten under Tonebutik, og den bliver på telefonen.") }
    }
}

/// Knapper, der sætter fletteord ind
private struct Tokens: View {
    @Binding var text: String
    var body: some View {
        HStack {
            ForEach(Secrets.tokens, id: \.id) { t in
                Button(t.name) { text += (text.isEmpty || text.hasSuffix(" ") ? "" : " ") + t.id }
                    .font(.footnote.weight(.semibold))
                    .buttonStyle(.bordered)
                    .buttonBorderShape(.capsule)
            }
            Spacer()
            if !text.isEmpty { Button("Ryd") { text = "" }.font(.footnote).buttonStyle(.borderless) }
        }
    }
}

// MARK: - Rutiner

private struct RoutineList: View {
    @Environment(AppModel.self) private var app

    var body: some View {
        @Bindable var app = app
        List {
            Section {
                ForEach(app.secrets.routines) { r in
                    Button { app.secrets.routine = r.id; app.secrets.force = true } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(r.name).foregroundStyle(.white)
                                if !r.help.isEmpty { Text(r.help).font(.caption).foregroundStyle(.secondary) }
                            }
                            Spacer()
                            if r.id == app.secrets.active.id { Image(systemName: "checkmark").foregroundStyle(.orange) }
                        }
                    }
                }
                .onDelete { app.secrets.routines.remove(atOffsets: $0) }
                .onMove { app.secrets.routines.move(fromOffsets: $0, toOffset: $1) }
            }
            Section {
                Button("Ny ud fra den valgte") {
                    var r = app.secrets.active
                    r.id = UUID().uuidString
                    r.name += " 2"
                    app.secrets.routines.append(r)
                    app.secrets.routine = r.id
                }
                Button("Læg slettede tilbage") {
                    for b in StopRoutine.builtin where !app.secrets.routines.contains(where: { $0.id == b.id }) { app.secrets.routines.append(b) }
                }
            }
        }
        .navigationTitle("Rutiner")
        .toolbar { EditButton() }
    }
}

private struct RoutineEdit: View {
    @Environment(AppModel.self) private var app
    @Binding var r: StopRoutine

    var body: some View {
        let plan = app.stopPlan
        Form {
            Section {
                Text(plan.error ?? plan.summary).font(.headline).foregroundStyle(plan.error == nil ? .green : .orange)
                FieldRow(title: "Navn", text: $r.name)
                Picker("Mål", selection: $r.mode) { ForEach(StopRoutine.Mode.allCases, id: \.self) { Text($0.name) } }
            }
            Section {
                switch r.mode {
                case .number: FieldRow(title: "Tal", text: $r.text, prompt: "37")
                case .sequence:
                    FieldRow(title: "Tal", text: $r.text, prompt: "5 12 17 23")
                    Picker("Cifre pr. runde", selection: $r.per) { Text("1").tag(1); Text("2").tag(2) }
                case .date:
                    Picker("Dato", selection: $r.date) { Text("I morgen").tag("tomorrow"); Text("I dag").tag("today"); Text("Bestemt dato").tag("custom"); Text("Klokken nu").tag("clock") }
                    if r.date == "custom" { FieldRow(title: "DDMMÅÅ", text: $r.text, prompt: "240387") }
                    if r.date == "clock" { Stepper("\(r.plusMinutes) min. frem", value: $r.plusMinutes, in: 0...600) }
                case .list: DraftField("Én linje pr. tilskuer", text: $r.text, axis: .vertical)
                case .card, .choice:
                    if r.mode == .card { FieldRow(title: "Kort", text: $r.card, prompt: "hjerter dame") }
                    Picker("Stak", selection: $r.stack) { ForEach(Stacks.all, id: \.id) { Text($0.name).tag($0.id) }; Text("Egen").tag("custom") }
                    if r.stack == "custom" { DraftField("52 kort, øverste først: 4C 2H 7D …", text: $r.customStack, axis: .vertical) }
                    Stepper("\(r.offset) ekstra kort ovenpå", value: $r.offset, in: 0...40)
                    Toggle("Tæl fra bunden", isOn: $r.fromBottom)
                }
                if r.mode != .sequence && r.mode != .choice {
                    Picker("Placering", selection: $r.place) { ForEach(StopRoutine.Place.allCases, id: \.self) { Text($0.name) } }
                }
                if r.mode != .card { Toggle("Stop tager det sidste tal", isOn: $r.stopTakes) }
            } footer: { Text("Hundrededelene kan altid rammes usynligt. Sekunder kræver, at de sigter efter tallet, eller at de ikke ser skærmen.") }
            Section("Hvornår") {
                Toggle("De ser ikke skærmen (blind)", isOn: $r.blind)
                Stepper(r.armAfter == 0 ? "Virker med det samme" : "Virker efter \(r.armAfter) sek.", value: $r.armAfter, in: 0...30)
                Stepper(r.honestRuns == 0 ? "Ingen ærlige forsøg først" : "\(r.honestRuns) ærlige forsøg først", value: $r.honestRuns, in: 0...5)
                Toggle("Kun én gang", isOn: $r.once)
                Toggle("Ærlig efter første stop", isOn: $r.honestAfterHit)
                Toggle("Rækken fortsætter efter Nulstil", isOn: $r.continueLaps)
                Toggle("Nøjes med hundrededelene, hvis nødvendigt", isOn: $r.partial)
                Picker("Tilladt synligt spring", selection: $r.jumpTol) { Text("Intet").tag(0); Text("0,5 sek.").tag(50); Text("1 sek.").tag(100); Text("2 sek.").tag(200) }
            }
        }
        .navigationTitle(r.name)
        .navigationBarTitleDisplayMode(.inline)
    }
}

private struct HowTo: View {
    private let parts: [(String, String, String)] = [
        ("alarm.fill", "Alarmen", "Få valget ind (de skriver det i SecretKeys, eller du finder Ur på den falske hjemmeskærm). Lad dem selv åbne Alarmer og rulle. Alarmen ligger der allerede."),
        ("timer", "Tidtagningen", "Start 1 minut foran dem, og lås telefonen. Når den ringer, står deres ord på skærmen."),
        ("bell.fill", "Ring på signal", "Lad en lang tidtagning køre. Tryk på lydstyrkeknappen, når du er klar, så ringer den få sekunder efter. Ingen må se tallet imens."),
        ("stopwatch.fill", "Stopuret", "Vælg en rutine. De starter og stopper selv, og uret lander på dit tal."),
        ("globe", "Byen", "De nævner en by. Den står allerede i Verdensur."),
        ("eye.fill", "Peek", "Bed dem stille en alarm til et tidspunkt, de tænker på, og slette den. Klokkeslættet står i menuen og på relæet."),
        ("hand.raised.fill", "Panik", "Hold øverst til venstre (ved klokken) i et halvt sekund. Så er alt almindeligt."),
    ]

    var body: some View {
        List(parts, id: \.1) { p in
            VStack(alignment: .leading, spacing: 6) {
                RowLabel(p.1, icon: p.0, color: .orange).font(.headline)
                Text(p.2).font(.subheadline).foregroundStyle(.secondary)
            }
            .padding(.vertical, 4)
        }
        .navigationTitle("Sådan virker det")
        .navigationBarTitleDisplayMode(.inline)
    }
}
