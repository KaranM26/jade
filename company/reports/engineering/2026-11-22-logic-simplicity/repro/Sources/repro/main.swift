import Foundation
@testable import JadeCore
setvbuf(stdout, nil, _IOLBF, 0)
let args = Array(CommandLine.arguments.dropFirst())
// crash cases run alone, in a child process, so the harness can report the signal
if args.first == "crash" { runCrash(args.dropFirst().first ?? ""); exit(0) }
nonisolated(unsafe) var all: [(String, () -> Void)] = []
registerD1(&all); registerBudget(&all); registerMore(&all); registerMore2(&all); registerMore3(&all)
let want = args.first
for (n, f) in all where want == nil || want == "all" || n.hasPrefix(want!) { f() }
// run each crash case as a child of this binary
for c in ["d20", "d5", "shop_freq"] where want == nil || want == "all" || want == "crash" {
    let p = Process(); p.executableURL = URL(fileURLWithPath: CommandLine.arguments[0]); p.arguments = ["crash", c]
    let err = Pipe(); p.standardError = err; p.standardOutput = Pipe()
    try! p.run(); p.waitUntilExit()
    out("crash.\(c)", "exit status=\(p.terminationStatus) reason=\(p.terminationReason == .uncaughtSignal ? "signal" : "exit")")
}
