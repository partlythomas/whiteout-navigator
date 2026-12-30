// Covers: #49 -- the audio session is configured once and activated only when needed,
// so cues and speech make no blocking session calls on the main thread while navigating.
import XCTest
@testable import WhiteoutNavigator

@MainActor
final class AudioSessionGateTests: XCTestCase {
    private var configures = 0
    private var activations: [Bool] = []

    private func gate(failActivate: Bool = false) -> AudioSessionGate {
        AudioSessionGate(configure: { self.configures += 1 },
                         setActive: { on in
                             if failActivate && on { throw NSError(domain: "test", code: 1) }
                             self.activations.append(on)
                         })
    }

    func testManyCuesActivateOnce() {
        let g = gate()
        for _ in 0..<20 { g.activate() }          // every tone and spoken phrase
        XCTAssertEqual(configures, 1)
        XCTAssertEqual(activations, [true])
    }

    func testDeactivateThenActivateAgain() {
        let g = gate()
        g.activate(); g.deactivate(); g.deactivate(); g.activate()
        XCTAssertEqual(configures, 1)
        XCTAssertEqual(activations, [true, false, true])
    }

    func testInterruptionForcesActivation() {
        let g = gate()
        g.activate(); g.markInactive(); g.activate()
        XCTAssertEqual(activations, [true, true])
    }

    func testFailedActivationIsRetried() {
        let g = gate(failActivate: true)
        g.activate(); g.activate()
        XCTAssertFalse(g.isActive)
        XCTAssertEqual(activations, [])
    }
}
