#!/bin/zsh
# Launch-readiness logic probes. Usage: zsh run.sh [ios-src-dir]
# ios-src-dir defaults to ~/Library/Caches/jade-ios-src-engineering (an rsync of native/ios from the main checkout).
H=${0:A:h}; S=${1:-~/Library/Caches/jade-ios-src-engineering}; W=$(mktemp -d /tmp/jade-logic.XXXXXX)
mkdir -p $W/Sources/logic; cp $H/Package.swift $W/; cp $H/main.swift $W/Sources/logic/
cp -R $S/JadeApp/Sources/JadeCore $W/Sources/JadeCore; rsync -a --exclude .build $S/JadeStore $W/
(cd $W && nice -n 15 swift build --scratch-path $W/.b -j 2 -Xswiftc -enable-testing 2>&1 | grep -E "error:|Build comp") || exit 1
$W/.b/debug/logic $H/../../2026-12-13-pilot-fixture/pilot-statement.csv
echo "scratch: $W (delete when done)"
