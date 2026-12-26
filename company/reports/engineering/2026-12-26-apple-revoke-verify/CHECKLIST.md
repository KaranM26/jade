# D-security-16 Apple revoke step: checklist (written before running anything)
Root: .claude/worktrees/co-security-f72b20 (R = native/ios/JadeApp)

R1 Apple-only sheet, after confirm dialog
 1.1 AccountDeletion.signedInWithApple reads app_metadata.provider==apple OR providers contains apple (AccountDeletion.swift) ; test `provider` covers apple/email+apple/google/email/nil/garbage
 1.2 DeleteAccountUI: AppleReauth is called only inside run(), only `if apple`; run() is reached only from the confirmation dialog action (grep run() callers)
 1.3 non-Apple: code nil, body == {"confirm":"DELETE"}
R2 Code never persisted/logged
 2.1 grep diff added lines: no print/os_log/Logger/NSLog/UserDefaults/Keychain/dump near code
 2.2 body() puts code only in the request dict
R3 cancel/fail -> nil -> exact body, deletion proceeds
 3.1 AppleReauth error path finish(nil); run() passes nil on
 3.2 test deleteAccountNoCode (nil and "")
R4 release order
 4.1 retry only on CloudError.http(400,_) when withCode; once; result appleRevoked nil
 4.2 tests deleteAccountOldFunction, deleteAccountNoRetry pass (400 no code, 500 with code => no retry)
 4.3 function-first (new function, old app): body unchanged shape for no code (covered by 3.2)
R5 UI/copy
 5.1 done screen: `apple && r.appleRevoked != true` shows line
 5.2 review screen notice only `if apple`, above Delete button
 5.3 xcstrings: both new keys have "de"; two-arg string uses %1$@ and %2$@; EN key uses two %@ matched by two Brand.name args
R6 "anonym" gone from DeleteAccountUI + xcstrings entries for the section; new EN/DE strings exact
R7 no literal "Jade" in user-facing strings in diff; ANDROID_PENDING line accurate
R8 AppleReauth: resume exactly once on every path; object retained; MainActor sound; requestedScopes = []
Build log: grep errors/warnings for AppleReauth / DeleteAccountUI
Tests: swift test --filter "AccountDeletion|deleteAccount"
