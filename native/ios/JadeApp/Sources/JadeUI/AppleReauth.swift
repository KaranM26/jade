import Foundation
#if canImport(AuthenticationServices) && os(iOS)
import AuthenticationServices
import UIKit

/// D-security-16: one fresh Sign in with Apple sheet at account deletion, for its single-use authorization code
/// (valid five minutes), which the server trades for Apple's token and revokes. The code is returned to the
/// caller and goes straight into the delete request: never stored, never logged. Cancel or any failure gives
/// nil, and deletion carries on without it.
@MainActor
final class AppleReauth: NSObject, ASAuthorizationControllerDelegate, ASAuthorizationControllerPresentationContextProviding {
    private var continuation: CheckedContinuation<String?, Never>?
    /// The controller's delegate is weak, so this object holds the controller and itself until a callback
    /// resumes the continuation; `finish` breaks the cycle.
    private var controller: ASAuthorizationController?
    private var keepAlive: AppleReauth?

    static func authorizationCode() async -> String? {
        let r = AppleReauth()
        return await withCheckedContinuation { c in
            r.continuation = c
            let req = ASAuthorizationAppleIDProvider().createRequest()
            req.requestedScopes = []   // no name, no email: only the code
            let ctl = ASAuthorizationController(authorizationRequests: [req])
            ctl.delegate = r
            ctl.presentationContextProvider = r
            r.controller = ctl
            r.keepAlive = r
            ctl.performRequests()
        }
    }

    private func finish(_ code: String?) {
        continuation?.resume(returning: code); continuation = nil
        controller = nil; keepAlive = nil
    }

    nonisolated func authorizationController(controller: ASAuthorizationController, didCompleteWithAuthorization authorization: ASAuthorization) {
        let code = (authorization.credential as? ASAuthorizationAppleIDCredential)?.authorizationCode.flatMap { String(data: $0, encoding: .utf8) }
        MainActor.assumeIsolated { finish(code) }
    }

    nonisolated func authorizationController(controller: ASAuthorizationController, didCompleteWithError error: Error) {
        MainActor.assumeIsolated { finish(nil) }   // cancelled or failed: delete without the revoke
    }

    nonisolated func presentationAnchor(for controller: ASAuthorizationController) -> ASPresentationAnchor {
        MainActor.assumeIsolated {
            let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
            if let key = scenes.flatMap(\.windows).first(where: \.isKeyWindow) { return key }
            if let any = scenes.flatMap(\.windows).first { return any }
            return UIWindow(windowScene: scenes[0])   // the delete screen is on screen, so a scene exists
        }
    }
}
#endif
