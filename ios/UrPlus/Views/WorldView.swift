import SwiftUI

struct WorldView: View {
    @Environment(AppModel.self) private var app
    @State private var edit = EditMode.inactive
    @State private var adding = Screens.name == "city"

    var body: some View {
        NavigationStack {
            TimelineView(.everyMinute) { t in
                List {
                    ForEach(app.shownCities) { c in
                        WorldRow(city: c, now: t.date, editing: edit.isEditing)
                            .frame(height: L.worldRow)
                            .blackRow()
                            .trashSwipe { withAnimation { app.removeCity(c) } }
                    }
                    .onDelete { i in i.map { app.shownCities[$0] }.forEach(app.removeCity) }
                    .onMove { app.moveCities($0, $1) }
                }
                .listStyle(.plain)
                .environment(\.defaultMinListRowHeight, 10)
            }
            .environment(\.editMode, $edit)
            .background(.black)
            .navigationTitle("Verdensur")
            .toolbar {
                EditToggle(edit: $edit, disabled: app.shownCities.isEmpty)
                PlusButton { adding = true }
            }
        }
        .sheet(isPresented: $adding) { CityPicker() }
        .onChange(of: app.sheetsClosed) { adding = false }
        .onChange(of: app.tab) { edit = .inactive }
        .onAppear { if Screens.name == "world-edit" { edit = .active } }
    }
}

private struct WorldRow: View {
    let city: City
    let now: Date
    let editing: Bool

    var body: some View {
        HStack(alignment: .lastTextBaseline, spacing: 8) {
            VStack(alignment: .leading, spacing: 1) {
                Text(ClockText.offset(zone: city.timeZone, home: .current, now: now)).font(.system(size: 15)).foregroundStyle(L.gray)
                Text(city.name).font(.system(size: 28)).lineLimit(1).minimumScaleFactor(0.6)
            }
            Spacer(minLength: 0)
            if !editing {
                Text(ClockText.clock(now, zone: city.timeZone))
                    .font(.system(size: L.digits, weight: .thin))
                    .fixedSize()
                    .transition(.opacity)
            }
        }
        .foregroundStyle(.white)
    }
}

// MARK: - Vælg en by

struct CityPicker: View {
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""

    private var groups: [(letter: String, cities: [City])] {
        let hits = City.search(app.allCities, query)
        return City.letters.compactMap { l in
            let c = hits.filter { $0.letter == l }
            return c.isEmpty ? nil : (l, c)
        }
    }

    var body: some View {
        NavigationStack {
            ScrollViewReader { proxy in
                List {
                    ForEach(groups, id: \.letter) { g in
                        Section {
                            ForEach(g.cities) { c in
                                Button { app.add(c); dismiss() } label: {
                                    Text(c.title).font(.system(size: 17)).lineLimit(1).frame(maxWidth: .infinity, alignment: .leading)
                                }
                                .foregroundStyle(.white)
                                .listRowBackground(Color.clear)
                                .listRowInsets(EdgeInsets(top: 0, leading: L.side, bottom: 0, trailing: 30))
                            }
                        } header: {
                            if query.isEmpty {
                                Text(g.letter).font(.system(size: 17, weight: .semibold)).foregroundStyle(L.gray).id(g.letter)
                            }
                        }
                    }
                }
                .listStyle(.plain)
                .environment(\.defaultMinListRowHeight, 54)
                .scrollIndicators(.hidden)
                .overlay(alignment: .trailing) { if query.isEmpty { LetterIndex { proxy.scrollTo($0, anchor: .top) }.padding(.trailing, 2) } }
                .overlay { if groups.isEmpty { ContentUnavailableView.search(text: query) } }
            }
            .navigationTitle("Vælg en by")
            .navigationBarTitleDisplayMode(.inline)
            .searchable(text: $query, placement: .toolbar, prompt: "Søg")
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button(role: .close) { dismiss() }.tint(.white) } }
        }
    }
}

/// A-Å og # i højre side
private struct LetterIndex: View {
    let jump: (String) -> Void
    @State private var last = ""
    private let all = City.letters + ["#"]

    var body: some View {
        VStack(spacing: 0) {
            ForEach(all, id: \.self) { Text($0).font(.system(size: 11, weight: .semibold)).frame(width: 16, height: 13.7) }
        }
        .foregroundStyle(.orange)
        .contentShape(Rectangle())
        .gesture(DragGesture(minimumDistance: 0).onChanged { v in
            let i = min(all.count - 1, max(0, Int(v.location.y / 13.7)))
            guard all[i] != last else { return }
            last = all[i]
            UISelectionFeedbackGenerator().selectionChanged()
            // Bogstaver uden byer går til det nærmeste før
            for l in all[0...i].reversed() where City.letters.contains(l) {
                if AppModel.shared.allCities.contains(where: { $0.letter == l }) { jump(l); break }
            }
        }.onEnded { _ in last = "" })
    }
}
