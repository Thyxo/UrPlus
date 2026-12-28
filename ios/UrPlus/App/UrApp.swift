// UrPlus – ligner iPhonens Ur (iOS 26, dansk). Se CLAUDE.md for de hemmelige dele.
import SwiftUI

@main
struct UrApp: App {
    @State private var app = AppModel.shared
    @Environment(\.scenePhase) private var phase

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(app)
                .environment(\.locale, Locale(identifier: "da_DK"))
                .preferredColorScheme(.dark)
                .tint(.orange)
                .onChange(of: phase, initial: true) { _, p in
                    if p == .active { app.becameActive() } else if p == .background { app.wentBackground() }
                }
        }
    }
}

struct RootView: View {
    @Environment(AppModel.self) private var app

    var body: some View {
        @Bindable var app = app
        let home = app.home
        ZStack {
            MainTabs()
                // appen vokser ud af Ur-ikonet på den falske hjemmeskærm
                .modifier(LaunchEffect(p: home.launchP, active: home.launching, icon: home.iconRect, image: home.icon))
                .zIndex(home.launching ? 30 : 0)

            if home.performing, let geo = home.geo {
                FakeHomeScreen(geo: geo, pages: home.pages, bottoms: home.bottoms, kind: app.secrets.kind,
                               onLaunch: { r, v in app.homeLaunch(r, v) }, onSecret: { app.openPanel() })
                    .ignoresSafeArea()
                    .scaleEffect(home.launching ? 1 + 0.12 * home.launchP : 1)
                    .opacity(home.launching ? 1 - 0.6 * Double(home.launchP) : 1)
                    .allowsHitTesting(!home.launching)
                    .zIndex(20)
            }
            if app.black {
                Color.black.ignoresSafeArea()
                    .contentShape(Rectangle())
                    .onTapGesture(count: 2) { app.black = false }
                    .statusBarHidden()
                    .persistentSystemOverlays(.hidden)
                    .zIndex(40)
            }
            if let r = app.ringing {
                RingView(ring: r)
                    .transition(.opacity)
                    .zIndex(50)
            }
            TouchSpy { app.touched($0, $1) }.frame(width: 0, height: 0)
        }
        .sheet(isPresented: $app.panelOpen, onDismiss: { app.panelClosed() }) { SecretPanel() }
    }
}
