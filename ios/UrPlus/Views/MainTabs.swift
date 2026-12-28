// De fire faner. Bjælken, titlerne og hjulene er iPhonens egne; kun indholdet er vores.
import SwiftUI

/// Mål i pt på 393 × 852, målt på skærmoptagelsen af den ægte app (iOS 26, dansk). Ret dem kun efter nye målinger.
enum L {
    static let worldTop = 166.0, worldRow = 95.5
    static let alarmRow = 103.7
    /// De store, tynde tal (alarmer, verdensur, seneste)
    static let digits = 60.0
    /// Listernes tal er lidt kraftigere end stopurets (målt: 2,95 pt streg mod 2,25 i "thin")
    static let digitFont = Font(UIFont.systemFont(ofSize: digits, weight: UIFont.Weight(rawValue: -0.46)))
    static let side = 16.0
    static let stopDigits = 88.0
    static let button = 84.0

    static let gray = Color(white: 0.56)
    static let box = Color(red: 0.102, green: 0.098, blue: 0.106)        // 1A191B
    static let boxLit = Color(red: 0.2, green: 0.2, blue: 0.2)
    static let greenDark = Color(red: 0.043, green: 0.141, blue: 0.071)  // 0B2412
    static let green = Color(red: 0.169, green: 0.792, blue: 0.314)      // 2BCA50
    static let redDark = Color(red: 0.2, green: 0.055, blue: 0.05)
    static let red = Color(red: 1, green: 0.26, blue: 0.23)
    static let line = Color(white: 0.17)
}

struct MainTabs: View {
    @Environment(AppModel.self) private var app

    var body: some View {
        @Bindable var app = app
        TabView(selection: $app.tab) {
            Tab(value: MainTab.world) { WorldView() } label: {
                // Kloden skal være streger, ikke fyldt
                Label { Text("Verdensur") } icon: { Image(systemName: "globe").environment(\.symbolVariants, .none) }
            }
            Tab("Alarmer", systemImage: "alarm.fill", value: MainTab.alarms) { AlarmsView() }
            Tab("Stopur", systemImage: "stopwatch.fill", value: MainTab.stopwatch) { StopwatchView() }
            Tab("Tidtagninger", systemImage: "timer", value: MainTab.timers) { TimersView() }
        }
    }
}

/// "Rediger" / flueben øverst til venstre
struct EditToggle: ToolbarContent {
    @Binding var edit: EditMode
    var disabled = false

    var body: some ToolbarContent {
        ToolbarItem(placement: .topBarLeading) {
            Button { withAnimation { edit = edit.isEditing ? .inactive : .active } } label: {
                if edit.isEditing { Image(systemName: "checkmark") } else { Text("Rediger") }
            }
            .tint(.white)
            .disabled(disabled)
        }
    }
}

struct PlusButton: ToolbarContent {
    let action: () -> Void
    var body: some ToolbarContent {
        ToolbarItem(placement: .topBarTrailing) {
            Button(action: action) { Image(systemName: "plus") }.tint(.white)
        }
    }
}

extension View {
    /// En række i de sorte lister: kanter 16 pt, og stregen går hele vejen
    func blackRow() -> some View {
        self
            .listRowInsets(EdgeInsets(top: 0, leading: L.side, bottom: 0, trailing: L.side))
            .listRowBackground(Color.black)
            .listRowSeparatorTint(L.line)
            .alignmentGuide(.listRowSeparatorLeading) { _ in 0 }
            .alignmentGuide(.listRowSeparatorTrailing) { $0.width }
    }

    func trashSwipe(_ action: @escaping () -> Void) -> some View {
        swipeActions(edge: .trailing, allowsFullSwipe: true) {
            Button(role: .destructive, action: action) { Image(systemName: "trash") }.tint(.red)
        }
    }
}
