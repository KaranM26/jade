# D-security-16 Apple revoke step: report (2026-12-26)
Verdict: PASS WITH CONCERNS. Nothing wrong-number-shaped found. No source edited.
Tests: `swift test --filter "AccountDeletion|deleteAccount"` -> "Test run with 10 tests in 3 suites passed", exit=0 (log: scratchpad/apple-verify/test.log).
Paths below relative to worktree .claude/worktrees/co-security-f72b20; J = native/ios/JadeApp/Sources.

| Req | Result | Evidence |
|---|---|---|
| R1 | PASS | signedInWithApple: J/JadeCore/AccountDeletion.swift:52-60 (provider=="apple" or providers contains). Tests `provider` (apple, email+apple, google, email, nil, garbage) pass. Sheet only at J/JadeUI/DeleteAccountUI.swift:155 `if apple`, inside run(); run() is called only from the confirmationDialog button (:94, "Delete your Brand account?"). Non-Apple: code nil. |
| R2 | PASS | grep of all added diff lines for print/os_log/Logger/NSLog/UserDefaults/Keychain/dump: no hits. Code lives only in a local var and body(appleCode:) (AccountDeletion.swift:44-47). |
| R3 | PASS | AppleReauth.swift didCompleteWithError -> finish(nil); run() passes nil; test deleteAccountNoCode (nil and "") asserts exactly 1 key, 1 request, appleRevoked nil: passed. |
| R4 | PASS | AccountDeletion.swift:76 `catch CloudError.http(400, _) where withCode` retries once with body(); test deleteAccountOldFunction (2 requests, 2 keys then 1, appleRevoked nil) passed; deleteAccountNoRetry (400 no code = 1 request, 500 with code = 1 request, both throw) passed. Function-first (new fn, old app): old app sends no code, shape unchanged. App-first (old fn): retry path. Note: the retried call is outside the do/catch, so a failure of the retry throws normally. |
| R5 | PASS | Done line at DeleteAccountUI.swift:190 `apple && r.appleRevoked != true`; review notice at :75 `if apple`, directly above the Delete button (:79). xcstrings (parsed as JSON): both new keys have "de"; DE for the 2-arg string uses %1$@ ... %2$@ (verified in diff). EN key has two %@ matching two Brand.name args. EN/DE text matches the brief. |
| R6 | PASS | `grep anonym` in DeleteAccountUI.swift: no hits; in Localizable.xcstrings: no hits; old key removed; new EN key "Merchant names already in the shared list, with a count and no link to you" has the exact DE "Händlernamen, die schon in der gemeinsamen Liste sind, mit einer Anzahl und ohne Bezug zu dir". |
| R7 | PASS | No literal "Jade" in added Swift lines (only Brand.name, :75, :190, and the dialog). ANDROID_PENDING.md:60 D-security-16 line matches the code: body(appleCode:), signedInWithApple, deleteAccount(appleCode:) retry, AppleReauth, DeleteAccountUI all exist; Android keeps {"confirm":"DELETE"}. |
| R8 | PASS WITH CONCERNS | Resume once: finish() nils the continuation after resuming, so any repeated callback is a no-op; both delegate callbacks route to finish. requestedScopes = [] (AppleReauth.swift:20). MainActor: callbacks nonisolated + MainActor.assumeIsolated (ASAuthorizationController calls delegates on main; builds clean under the project's settings). See concerns 1-2. |

Build log (scratchpad/ios-build.log): `** BUILD SUCCEEDED **`; no errors. Only warning in the changed files: AppleReauth.swift:44:68 `'init()' was deprecated in iOS 26.0: Use init(windowScene:) instead` (the `ASPresentationAnchor()` fallback). Nothing for DeleteAccountUI.

## Concerns (none blocking, none verifiable without a device)
1. Lifetime (R8): `r` is held only by an associated object on `ctl` (AppleReauth.swift:23), and `ctl` is a local. ASAuthorizationController.delegate is weak, so if iOS did not retain `ctl` while its sheet is up, `r` would be freed with the continuation never resumed, and deletion would hang before `working = true` (no spinner, no error). Apple's own sample code also holds the controller only locally and works, but this was not run on a device/simulator (told not to). The code comment ("through the controller's delegate reference") is inaccurate: the delegate is weak; the association is what keeps it. Cheap hardening: keep `ctl` in a static/instance property until finish().
2. Deprecated `UIWindow()` fallback at AppleReauth.swift:44, iOS 26 warning only; reached only if there is no key window.
3. `apple` is set in a `.task` (DeleteAccountUI.swift ~36) after an async currentSession() call; if the person somehow reached Delete before it returned, the notice and sheet would be skipped (deletion still works). Negligible.
4. Retry after a failed attempt: "Try again" shows a fresh Apple sheet again (code is single-use, so correct), worth knowing for the UX walk.
Not checked: the real Apple sheet, the real function (deploy waits on Karan), Design's copy against its source doc beyond the brief's strings.
