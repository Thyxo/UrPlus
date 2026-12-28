// Lytter på hele vinduet uden at stjæle ét eneste tryk: menuen, panik, det usynlige tastatur.
import SwiftUI
import UIKit

struct TouchSpy: UIViewRepresentable {
    /// Finger sat, løftet uden at flytte sig (varighed), eller holdt i 0,6 sek. Punkter i vinduet.
    enum Event { case tap(CGPoint, TimeInterval), hold(CGPoint) }
    let on: (Event, CGSize) -> Void

    func makeUIView(context: Context) -> Host { Host() }
    func updateUIView(_ v: Host, context: Context) { v.spy.on = on }
    static func dismantleUIView(_ v: Host, coordinator: ()) { v.spy.view?.removeGestureRecognizer(v.spy) }

    final class Host: UIView {
        let spy = Spy()
        init() {
            super.init(frame: .zero)
            isUserInteractionEnabled = false
        }
        required init?(coder: NSCoder) { fatalError() }
        override func didMoveToWindow() {
            super.didMoveToWindow()
            spy.view?.removeGestureRecognizer(spy)
            window?.addGestureRecognizer(spy)
        }
    }

    final class Spy: UIGestureRecognizer, UIGestureRecognizerDelegate {
        var on: (Event, CGSize) -> Void = { _, _ in }
        private var start: (p: CGPoint, t: TimeInterval)?
        private var holdTimer: Timer?

        init() {
            super.init(target: nil, action: nil)
            cancelsTouchesInView = false
            delaysTouchesBegan = false
            delaysTouchesEnded = false
            delegate = self
        }

        func gestureRecognizer(_ g: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith o: UIGestureRecognizer) -> Bool { true }
        override func canPrevent(_ g: UIGestureRecognizer) -> Bool { false }
        override func canBePrevented(by g: UIGestureRecognizer) -> Bool { false }

        private var size: CGSize { view?.bounds.size ?? .zero }

        override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
            guard start == nil, let t = touches.first else { return }
            let p = t.location(in: view)
            start = (p, t.timestamp)
            holdTimer?.invalidate()
            holdTimer = Timer.scheduledTimer(withTimeInterval: 0.6, repeats: false) { [weak self] _ in
                guard let self, self.start != nil else { return }
                self.on(.hold(p), self.size)
            }
        }

        override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent) {
            guard let s = start, let t = touches.first else { return }
            let p = t.location(in: view)
            if hypot(p.x - s.p.x, p.y - s.p.y) > 12 { drop() }
        }

        override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent) {
            if let s = start, let t = touches.first { on(.tap(s.p, t.timestamp - s.t), size) }
            if event.allTouches?.allSatisfy({ $0.phase == .ended || $0.phase == .cancelled }) ?? true { state = .failed }
            drop()
        }

        override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent) {
            drop()
            state = .failed
        }

        override func reset() { drop() }

        private func drop() {
            start = nil
            holdTimer?.invalidate()
            holdTimer = nil
        }
    }
}
