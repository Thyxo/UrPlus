import SwiftUI
import UIKit

struct TimersView: View {
    @Environment(AppModel.self) private var app
    @State private var edit = EditMode.inactive
    @State private var label = ""
    @State private var sound = Ringtones.standard
    @State private var soundOpen = false
    @State private var adding = false
    @State private var open: UUID?

    var body: some View {
        NavigationStack {
            List {
                if app.timers.isEmpty {
                    TimerSetup(label: $label, sound: $sound, soundOpen: $soundOpen) {}
                        .listRowInsets(EdgeInsets())
                        .listRowBackground(Color.black)
                        .listRowSeparator(.hidden)
                } else {
                    ForEach(app.timers) { t in
                        ActiveTimerRow(timer: t)
                            .frame(height: 110)
                            .contentShape(Rectangle())
                            .onTapGesture { open = t.id }
                            .blackRow()
                            .trashSwipe { app.removeTimer(t.id) }
                    }
                    .onDelete { i in i.map { app.timers[$0].id }.forEach(app.removeTimer) }
                }
                if !app.recents.isEmpty {
                    Section {
                        ForEach(app.recents) { r in
                            RecentRow(recent: r, editing: edit.isEditing)
                                .frame(height: 110)
                                .blackRow()
                                .trashSwipe { withAnimation { app.recents.removeAll { $0.id == r.id } } }
                        }
                        .onDelete { app.recents.remove(atOffsets: $0) }
                    } header: { AlarmHeader(height: 36) { Text("Seneste") } }
                }
            }
            .listStyle(.plain)
            .environment(\.defaultMinListRowHeight, 10)
            .environment(\.editMode, $edit)
            .scrollDismissesKeyboard(.interactively)
            .background(.black)
            .navigationTitle("Tidtagninger")
            .toolbar {
                EditToggle(edit: $edit, disabled: app.recents.isEmpty && app.timers.isEmpty)
                if !app.timers.isEmpty { PlusButton { adding = true } }
            }
            .navigationDestination(item: $open) { TimerDetail(id: $0) }
        }
        .sheet(isPresented: $soundOpen) { TimerSound(sound: $sound) }
        .sheet(isPresented: $adding) { NewTimer() }
        .onChange(of: app.sheetsClosed) { soundOpen = false; adding = false; open = nil }
        .onChange(of: app.tab) { edit = .inactive }
        .onChange(of: app.timers.count) { old, new in if new > old { label = "" } }
    }
}

/// Hjulene, knapperne og feltet med beskrivelse og lyd
private struct TimerSetup: View {
    @Environment(AppModel.self) private var app
    @Binding var label: String
    @Binding var sound: String
    @Binding var soundOpen: Bool
    let started: () -> Void

    private var length: Int { app.wheel[0] * 3600 + app.wheel[1] * 60 + app.wheel[2] }

    var body: some View {
        @Bindable var app = app
        VStack(spacing: 0) {
            TimerWheels(value: $app.wheel)
                .frame(width: 320, height: 216)
                .padding(.top, 67)
            HStack {
                RoundButton(title: "Annuller", color: Color(white: 0.29), fill: L.box) {}.disabled(true)
                Spacer()
                RoundButton(title: "Start", color: length > 0 ? L.green : L.green.opacity(0.4), fill: L.greenDark) {
                    UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
                    app.startTimer(length, label: label.trimmingCharacters(in: .whitespaces), sound: sound, fromWheel: true)
                    started()
                }
                .disabled(length == 0)
            }
            .padding(.horizontal, L.side)
            .padding(.top, -7)
            VStack(spacing: 0) {
                HStack {
                    Text("Beskrivelse").foregroundStyle(.white)
                    TextField("", text: $label, prompt: Text("Tidtagning").foregroundStyle(Color(white: 0.3)))
                        .multilineTextAlignment(.trailing)
                        .foregroundStyle(L.gray)
                        .submitLabel(.done)
                }
                .frame(height: 51.5)
                Rectangle().fill(Color(white: 0.2)).frame(height: 0.66)
                Button { soundOpen = true } label: {
                    HStack(spacing: 9) {
                        Text("Når tidtagning slutter").foregroundStyle(.white)
                        Spacer()
                        Text(sound).foregroundStyle(L.gray)
                        Image(systemName: "chevron.right").font(.system(size: 14, weight: .semibold)).foregroundStyle(Color(white: 0.35))
                    }
                    .frame(height: 51.5)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            .font(.system(size: 17))
            .padding(.horizontal, 16)
            .background(RoundedRectangle(cornerRadius: 26, style: .continuous).fill(L.box))
            .padding(.horizontal, L.side)
            .padding(.top, 34)
            .padding(.bottom, 32)
        }
    }
}

/// iPhonens eget hjul med tre kolonner og faste ord
private struct TimerWheels: UIViewRepresentable {
    @Binding var value: [Int]

    func makeCoordinator() -> C { C(self) }

    func makeUIView(context: Context) -> Box {
        let b = Box()
        b.picker.dataSource = context.coordinator
        b.picker.delegate = context.coordinator
        for i in 0..<3 { b.picker.selectRow(value[i], inComponent: i, animated: false) }
        b.setHours(value[0])
        return b
    }

    func updateUIView(_ b: Box, context: Context) {
        context.coordinator.parent = self
        // Kun ved ændringer udefra: ellers bremses et hjul, der stadig drejer
        guard value != context.coordinator.last else { return }
        context.coordinator.last = value
        for i in 0..<3 { b.picker.selectRow(value[i], inComponent: i, animated: false) }
        b.setHours(value[0])
    }

    final class Box: UIView {
        let picker = UIPickerView()
        private let words = ["timer", "min.", "sek."].map { t -> UILabel in
            let l = UILabel()
            l.text = t
            l.font = .systemFont(ofSize: 17, weight: .semibold)
            l.textColor = .white
            return l
        }

        init() {
            super.init(frame: .zero)
            addSubview(picker)
            words.forEach { $0.isUserInteractionEnabled = false; addSubview($0) }
        }
        required init?(coder: NSCoder) { fatalError() }

        func setHours(_ h: Int) { words[0].text = h == 1 ? "time" : "timer"; setNeedsLayout() }

        override func layoutSubviews() {
            super.layoutSubviews()
            picker.frame = bounds
            // Ordenes venstre kant på skærmen: 87, 199,5 og 306 pt (feltet begynder ved 36,5)
            for (l, x) in zip(words, [50.5, 163, 269.5]) {
                l.sizeToFit()
                l.frame.origin = CGPoint(x: x, y: bounds.midY - l.bounds.height / 2 + 0.5)
            }
        }
    }

    final class C: NSObject, UIPickerViewDataSource, UIPickerViewDelegate {
        var parent: TimerWheels
        var last: [Int]
        init(_ p: TimerWheels) { parent = p; last = p.value }

        static func count(_ c: Int) -> Int { c == 0 ? 24 : 60 }

        func numberOfComponents(in p: UIPickerView) -> Int { 3 }
        func pickerView(_ p: UIPickerView, numberOfRowsInComponent c: Int) -> Int { Self.count(c) }
        func pickerView(_ p: UIPickerView, widthForComponent c: Int) -> CGFloat { 101 }
        func pickerView(_ p: UIPickerView, rowHeightForComponent c: Int) -> CGFloat { 32 }

        func pickerView(_ p: UIPickerView, viewForRow r: Int, forComponent c: Int, reusing v: UIView?) -> UIView {
            let l = (v as? Number) ?? Number()
            l.text = "\(r)"
            l.edge = [44.5, 51, 52][c]
            return l
        }

        func pickerView(_ p: UIPickerView, didSelectRow r: Int, inComponent c: Int) {
            last[c] = r
            parent.value = last
            (p.superview as? Box)?.setHours(last[0])
        }
    }

    /// Tal med højre kant et fast sted i kolonnen
    final class Number: UIView {
        private let label = UILabel()
        var text: String { get { label.text ?? "" } set { label.text = newValue; setNeedsLayout() } }
        var edge = 48.0 { didSet { setNeedsLayout() } }

        init() {
            super.init(frame: CGRect(x: 0, y: 0, width: 101, height: 32))
            label.font = .monospacedDigitSystemFont(ofSize: 23, weight: .regular)
            label.textColor = .white
            label.textAlignment = .right
            addSubview(label)
        }
        required init?(coder: NSCoder) { fatalError() }
        override func layoutSubviews() {
            super.layoutSubviews()
            label.frame = CGRect(x: edge - 60, y: 0, width: 60, height: bounds.height)
        }
    }
}

private struct RecentRow: View {
    @Environment(AppModel.self) private var app
    let recent: RecentTimer
    let editing: Bool

    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 0) {
                Text(ClockText.length(recent.length)).font(L.digitFont).fixedSize().frame(height: 68)
                Text(recent.label.isEmpty ? ClockText.words(recent.length) : recent.label).font(.system(size: 17)).lineLimit(1)
            }
            .foregroundStyle(L.gray)
            Spacer()
            if !editing {
                Button { app.startTimer(recent.length, label: recent.label, sound: recent.sound, fromWheel: false) } label: {
                    Image(systemName: "play.fill").font(.system(size: 22)).foregroundStyle(L.green)
                        .frame(width: 66, height: 66)
                        .background(Circle().fill(L.greenDark))
                }
                .buttonStyle(.plain)
                .offset(x: 7)
            }
        }
    }
}

// MARK: - Kørende (ikke med i skærmoptagelsen: bygget efter, hvordan iOS 26 plejer at vise den)

private struct ActiveTimerRow: View {
    @Environment(AppModel.self) private var app
    let timer: TimerItem

    var body: some View {
        TimelineView(.animation(minimumInterval: 0.05, paused: timer.end == nil)) { t in
            let left = timer.remaining(t.date)
            HStack {
                VStack(alignment: .leading, spacing: 0) {
                    Text(ClockText.countdown(left)).font(.system(size: L.digits, weight: .thin).monospacedDigit()).fixedSize().frame(height: 68)
                    Text(timer.label.isEmpty ? ClockText.words(timer.length) : timer.label).font(.system(size: 17)).lineLimit(1)
                }
                .foregroundStyle(timer.end == nil ? L.gray : .white)
                Spacer()
                Button { app.toggleTimer(timer.id) } label: {
                    ZStack {
                        Circle().fill(Color(red: 0.16, green: 0.09, blue: 0.02))
                        Circle().stroke(Color.orange.opacity(0.25), lineWidth: 4).padding(2)
                        Circle().trim(from: 0, to: left / Double(max(1, timer.length))).stroke(.orange, style: StrokeStyle(lineWidth: 4, lineCap: .round))
                            .rotationEffect(.degrees(-90)).padding(2)
                        Image(systemName: timer.end == nil ? "play.fill" : "pause.fill").font(.system(size: 22)).foregroundStyle(.orange)
                    }
                    .frame(width: 66, height: 66)
                }
                .buttonStyle(.plain)
            }
        }
    }
}

private struct TimerDetail: View {
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss
    let id: UUID

    var body: some View {
        if let t = app.timers.first(where: { $0.id == id }) {
            TimelineView(.animation(paused: t.end == nil)) { c in
                let left = t.remaining(c.date)
                VStack(spacing: 40) {
                    ZStack {
                        Circle().stroke(Color(white: 0.13), lineWidth: 8)
                        Circle().trim(from: 0, to: left / Double(max(1, t.length))).stroke(.orange, style: StrokeStyle(lineWidth: 8, lineCap: .round)).rotationEffect(.degrees(-90))
                        VStack(spacing: 6) {
                            Text(ClockText.countdown(left)).font(.system(size: 76, weight: .thin).monospacedDigit()).minimumScaleFactor(0.6).lineLimit(1)
                            if let e = t.end {
                                Label(ClockText.clock(e, zone: .current), systemImage: "bell.fill").font(.system(size: 17)).foregroundStyle(L.gray)
                            }
                        }
                        .padding(28)
                    }
                    .frame(width: 330, height: 330)
                    HStack {
                        RoundButton(title: "Annuller", color: .white, fill: L.boxLit) { app.removeTimer(id); dismiss() }
                        Spacer()
                        if t.end == nil { RoundButton(title: "Fortsæt", color: L.green, fill: L.greenDark) { app.toggleTimer(id) } }
                        else { RoundButton(title: "Pause", color: .orange, fill: Color(red: 0.2, green: 0.11, blue: 0.02)) { app.toggleTimer(id) } }
                    }
                    .padding(.horizontal, L.side)
                    Spacer()
                }
                .padding(.top, 24)
            }
            .frame(maxWidth: .infinity)
            .background(Color.black.ignoresSafeArea())
            .navigationTitle(t.label.isEmpty ? ClockText.words(t.length) : t.label)
            .navigationBarTitleDisplayMode(.inline)
        } else {
            Color.black.ignoresSafeArea().onAppear { dismiss() }
        }
    }
}

private struct NewTimer: View {
    @Environment(\.dismiss) private var dismiss
    @State private var label = ""
    @State private var sound = Ringtones.standard
    @State private var soundOpen = false

    var body: some View {
        NavigationStack {
            ScrollView { TimerSetup(label: $label, sound: $sound, soundOpen: $soundOpen) { dismiss() } }
                .navigationTitle("Tidtagning")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement: .cancellationAction) { Button(role: .close) { dismiss() }.tint(.white) } }
                .sheet(isPresented: $soundOpen) { TimerSound(sound: $sound) }
        }
    }
}

/// "Når tidtagning slutter"
private struct TimerSound: View {
    @Environment(\.dismiss) private var dismiss
    @Binding var sound: String
    @State private var pick: String

    init(sound: Binding<String>) {
        _sound = sound
        _pick = State(initialValue: sound.wrappedValue)
    }

    var body: some View {
        NavigationStack {
            SoundPicker(sound: $pick, alarm: false)
                .navigationTitle("Når tidtagning slutter")
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button(role: .close) { dismiss() }.tint(.white) }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Indstil") { sound = pick; dismiss() }.buttonStyle(.glassProminent).tint(.orange)
                    }
                }
        }
    }
}
