import Testing
import Foundation
@testable import JadeCore

struct AppLockTests {
    let on = LockSettings(enabled: true, asked: true)

    @Test("a cold launch locks only when the owner chose it and the device can check them")
    func launch() {
        #expect(LockPolicy.lockedAtLaunch(on, canAuthenticate: true))
        #expect(!LockPolicy.lockedAtLaunch(on, canAuthenticate: false))     // no passcode, no biometrics: nothing to check against
        #expect(!LockPolicy.lockedAtLaunch(LockSettings(), canAuthenticate: true))
    }

    @Test("back from the background: a glance is not an absence; five minutes is")
    func relock() {
        let t = Date(timeIntervalSince1970: 1_000_000)
        #expect(!LockPolicy.relock(on, canAuthenticate: true, backgroundedAt: t, now: t.addingTimeInterval(299)))
        #expect(LockPolicy.relock(on, canAuthenticate: true, backgroundedAt: t, now: t.addingTimeInterval(300)))
        #expect(!LockPolicy.relock(on, canAuthenticate: true, backgroundedAt: nil, now: t))      // never left
        #expect(!LockPolicy.relock(LockSettings(), canAuthenticate: true, backgroundedAt: t, now: t.addingTimeInterval(9999)))
        #expect(!LockPolicy.relock(on, canAuthenticate: false, backgroundedAt: t, now: t.addingTimeInterval(9999)))
    }

    @Test("the opt-in is asked once, with biometrics, once there is data")
    func offer() {
        #expect(LockPolicy.offerDue(LockSettings(), hasBiometrics: true, hasData: true))
        #expect(!LockPolicy.offerDue(LockSettings(asked: true), hasBiometrics: true, hasData: true))   // "Not now" is an answer
        #expect(!LockPolicy.offerDue(LockSettings(enabled: true), hasBiometrics: true, hasData: true))
        #expect(!LockPolicy.offerDue(LockSettings(), hasBiometrics: false, hasData: true))
        #expect(!LockPolicy.offerDue(LockSettings(), hasBiometrics: true, hasData: false))
    }
}
