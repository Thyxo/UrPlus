import SwiftUI

struct AlarmsView: View {
    @Environment(AppModel.self) private var app
    @Environment(\.openURL) private var openURL
    @State private var edit = EditMode.inactive
    @State private var sheet: AlarmDraft?

    var body: some View {
        NavigationStack {
            List {
                Section {
                    HStack {
                        Text("Ingen alarm").font(.system(size: 17)).foregroundStyle(L.gray)
                        Spacer()
                        Button { if let u = URL(string: "x-apple-health://sleep") { openURL(u) } } label: {
                            Text("INDSTIL").font(.system(size: 15.5, weight: .semibold)).foregroundStyle(.orange)
                                .frame(width: 78, height: 33)
                                .background(Capsule().fill(Color(white: 0.138)))
                        }
                        .buttonStyle(.plain)
                    }
                    .frame(height: 65.5)
                    .blackRow()
                } header: {
                    AlarmHeader(height: 67) { Image(systemName: "bed.double.fill").font(.system(size: 17)); Text("Søvn | Vågn op") }
                }
                Section {
                    ForEach(app.shownAlarms) { a in
                        AlarmRow(alarm: a, editing: edit.isEditing)
                            .frame(height: L.alarmRow)
                            .contentShape(Rectangle())
                            .onTapGesture { sheet = AlarmDraft(alarm: a, isNew: false) }
                            .blackRow()
                            .trashSwipe { withAnimation { app.removeAlarm(a.id) } }
                    }
                    .onDelete { i in i.map { app.shownAlarms[$0].id }.forEach(app.removeAlarm) }
                } header: {
                    AlarmHeader(height: 74) { Text("Andre") }
                }
            }
            .listStyle(.plain)
            .environment(\.defaultMinListRowHeight, 10)
            .environment(\.editMode, $edit)
            .background(.black)
            .navigationTitle("Alarmer")
            .toolbar {
                EditToggle(edit: $edit, disabled: app.shownAlarms.isEmpty)
                PlusButton { sheet = .new() }
            }
        }
        .sheet(item: $sheet, onDismiss: { edit = .inactive }) { AlarmEdit(draft: $0) }
        .onChange(of: app.sheetsClosed) { sheet = nil }
        .onChange(of: app.tab) { edit = .inactive }
    }
}

struct AlarmDraft: Identifiable {
    var alarm: AlarmItem
    var isNew: Bool
    var id: UUID { alarm.id }

    static func new() -> AlarmDraft {
        let c = Calendar.current.dateComponents([.hour, .minute], from: Date())
        return AlarmDraft(alarm: AlarmItem(hour: c.hour ?? 7, minute: c.minute ?? 0, on: true), isNew: true)
    }
}

/// Overskrifterne "Søvn | Vågn op", "Andre" og "Seneste"
struct AlarmHeader<C: View>: View {
    /// Fra listens top (eller mellemrummet over) til stregen under
    let height: CGFloat
    @ViewBuilder let content: C
    var body: some View {
        HStack(spacing: 4) { content }
            .font(.system(size: 20, weight: .semibold))
            .foregroundStyle(.white)
            .textCase(nil)
            .padding(.bottom, 11.5)
            .frame(maxWidth: .infinity, alignment: .leading)
            .frame(height: height, alignment: .bottom)
            .overlay(alignment: .bottom) { Rectangle().fill(L.line).frame(height: 0.66) }
            .listRowInsets(EdgeInsets(top: 0, leading: L.side, bottom: 0, trailing: L.side))
    }
}

private struct AlarmRow: View {
    @Environment(AppModel.self) private var app
    let alarm: AlarmItem
    let editing: Bool

    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 0) {
                Text(alarm.time).font(L.digitFont).fixedSize().frame(height: 66)
                Text(alarm.subtitle).font(.system(size: 15)).lineLimit(1)
            }
            .foregroundStyle(alarm.on ? Color.white : L.gray)
            Spacer()
            if editing {
                Image(systemName: "chevron.right").font(.system(size: 14, weight: .semibold)).foregroundStyle(Color(white: 0.35))
            } else {
                Toggle("", isOn: Binding { alarm.on } set: { app.setAlarm(alarm.id, on: $0) })
                    .labelsHidden()
                    .tint(.green)
            }
        }
    }
}

// MARK: - Tilføj og rediger

struct AlarmEdit: View {
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss
    @State private var a: AlarmItem
    @State private var time: Date
    @State private var snoozeWheel = false
    @State private var path: [String] = []
    @FocusState private var typing: Bool
    private let isNew: Bool

    init(draft: AlarmDraft) {
        _a = State(initialValue: draft.alarm)
        _time = State(initialValue: Calendar.current.date(bySettingHour: draft.alarm.hour, minute: draft.alarm.minute, second: 0, of: Date()) ?? Date())
        isNew = draft.isNew
    }

    var body: some View {
        NavigationStack(path: $path) {
            Form {
                Section {
                    DatePicker("", selection: $time, displayedComponents: .hourAndMinute)
                        .datePickerStyle(.wheel)
                        .labelsHidden()
                        .frame(maxWidth: .infinity)
                        .frame(height: 178)
                        .listRowInsets(EdgeInsets())
                        .listRowBackground(Color.clear)
                }
                Section {
                    NavigationLink(value: "repeat") { LabeledContent("Gentag", value: ClockText.repeatText(a.days)) }
                    LabeledContent("Beskrivelse") {
                        TextField("Alarm", text: $a.label)
                            .multilineTextAlignment(.trailing)
                            .foregroundStyle(L.gray)
                            .submitLabel(.done)
                            .focused($typing)
                    }
                    NavigationLink(value: "sound") { LabeledContent("Lyd", value: a.sound) }
                    Toggle("Snooze", isOn: $a.snooze.animation()).tint(.green)
                    if a.snooze {
                        Button { withAnimation { snoozeWheel.toggle() } } label: {
                            HStack {
                                Text("Varighed af snooze").foregroundStyle(.white)
                                Spacer()
                                Text("\(a.snoozeMinutes) min.").foregroundStyle(.orange)
                            }
                        }
                        if snoozeWheel {
                            Picker("", selection: $a.snoozeMinutes) { ForEach(1...15, id: \.self) { Text("\($0) min.") } }
                                .pickerStyle(.wheel)
                                .labelsHidden()
                                .frame(height: 178)
                        }
                    }
                }
                if !isNew {
                    Section {
                        Button { app.removeAlarm(a.id); dismiss() } label: { Text("Slet alarm").foregroundStyle(.red).frame(maxWidth: .infinity) }
                    }
                }
            }
            .environment(\.defaultMinListRowHeight, 53.5)
            .contentMargins(.top, 0, for: .scrollContent)
            .navigationTitle(isNew ? "Tilføj alarm" : "Rediger alarm")
            .navigationBarTitleDisplayMode(.inline)
            .navigationDestination(for: String.self) { p in
                if p == "repeat" { RepeatPicker(days: $a.days) } else { SoundPicker(sound: $a.sound, alarm: true).navigationTitle("Lyd") }
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(role: .close) { dismiss() }.tint(.white) }
                ToolbarItem(placement: .confirmationAction) { Button(role: .confirm) { save() }.tint(.orange) }
            }
        }
    }

    private func save() {
        let c = Calendar.current.dateComponents([.hour, .minute], from: time)
        a.hour = c.hour ?? 0
        a.minute = c.minute ?? 0
        a.label = a.label.trimmingCharacters(in: .whitespaces)
        a.on = true
        app.saveAlarm(a, isNew: isNew)
        dismiss()
    }
}

private struct RepeatPicker: View {
    @Binding var days: Set<Int>

    var body: some View {
        Form {
            ForEach(1...7, id: \.self) { d in
                Button { if days.contains(d) { days.remove(d) } else { days.insert(d) } } label: {
                    HStack {
                        Text("Hver \(ClockText.days[d - 1])").foregroundStyle(.white)
                        Spacer()
                        if days.contains(d) { Image(systemName: "checkmark").fontWeight(.semibold).foregroundStyle(.orange) }
                    }
                }
            }
        }
        .environment(\.defaultMinListRowHeight, 54)
        .navigationTitle("Gentag")
        .navigationBarTitleDisplayMode(.inline)
    }
}

// MARK: - Lyd

struct SoundPicker: View {
    @Environment(AppModel.self) private var app
    @Binding var sound: String
    /// Alarmer har haptik, sange og "Ingen"; tidtagninger har "Stop afspilning"
    let alarm: Bool
    @State private var preview: Task<Void, Never>?

    var body: some View {
        Form {
            if alarm {
                Section { NavigationLink { HapticPicker() } label: { LabeledContent("Haptisk feedback", value: "Standard") } }
            }
            Section {
                Button("Tonebutik") { store() }
                Button("Hent alle købte toner") {}
            } header: { Text("Butik") } footer: {
                Text(app.secrets.toneAccount.isEmpty ? "Dette overfører alle ringetoner og advarsler, du har købt."
                     : "Dette overfører alle ringetoner og advarsler købt vha. kontoen “\(app.secrets.toneAccount)”.")
            }
            .foregroundStyle(.orange)
            if alarm {
                Section("Sange") { Button { store() } label: { row("Vælg en sang", chevron: true) } }
            }
            Section {
                ForEach(Ringtones.names, id: \.self) { n in
                    Button { pick(n) } label: { row(n == Ringtones.standard ? "\(n) (standard)" : n, checked: sound == n) }
                }
                Button {} label: { row("Originale", chevron: true) }
            } header: { if alarm { Text("Ringetoner") } }
            Section { Button { pick(alarm ? Ringtones.none : "Stop afspilning") } label: { row(alarm ? "Ingen" : "Stop afspilning", checked: sound == (alarm ? Ringtones.none : "Stop afspilning")) } }
        }
        .environment(\.defaultMinListRowHeight, 54)
        .navigationBarTitleDisplayMode(.inline)
        .onDisappear { stop() }
    }

    private func row(_ t: String, checked: Bool = false, chevron: Bool = false) -> some View {
        HStack(spacing: 0) {
            Image(systemName: "checkmark").fontWeight(.semibold).foregroundStyle(.orange).opacity(checked ? 1 : 0).frame(width: 41, alignment: .leading)
            Text(t).foregroundStyle(.white)
            Spacer()
            if chevron { Image(systemName: "chevron.right").font(.system(size: 14, weight: .semibold)).foregroundStyle(Color(white: 0.35)) }
        }
        .alignmentGuide(.listRowSeparatorLeading) { _ in 41 }
    }

    private func store() { if let u = URL(string: "itms://") { UIApplication.shared.open(u) } }

    private func pick(_ n: String) {
        sound = n
        stop()
        guard n != Ringtones.none, n != "Stop afspilning" else { return }
        app.sound.start(n, vibrate: false)
        preview = Task { @MainActor in
            try? await Task.sleep(for: .seconds(12))
            if !Task.isCancelled { app.sound.stop() }
        }
    }

    private func stop() {
        guard preview != nil else { return }
        preview?.cancel()
        preview = nil
        if app.ringing == nil { app.sound.stop() }
    }
}

private struct HapticPicker: View {
    @State private var pick = "Standard"
    var body: some View {
        Form {
            Section("Standard") {
                ForEach(["Standard", "Synkroniseret", "Advarsel", "Hjerteslag", "Hurtig", "Staccato", "S.O.S."], id: \.self) { n in
                    Button { pick = n } label: {
                        HStack {
                            Text(n).foregroundStyle(.white)
                            Spacer()
                            if pick == n { Image(systemName: "checkmark").fontWeight(.semibold).foregroundStyle(.orange) }
                        }
                    }
                }
            }
        }
        .navigationTitle("Haptisk feedback")
        .navigationBarTitleDisplayMode(.inline)
    }
}
