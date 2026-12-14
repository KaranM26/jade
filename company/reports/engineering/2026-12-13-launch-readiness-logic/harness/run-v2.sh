#!/bin/zsh
# Money-model oracle. Usage: zsh run-v2.sh [ios-src-dir]   (default ~/Library/Caches/jade-ios-src, Founder's synced copy)
# PASS on every V line = the model behaves as agreed (all-flows §1.5–1.7). Compare with expected-output-v2.txt.
H=${0:A:h}; S=${1:-~/Library/Caches/jade-ios-src}; W=$(mktemp -d /tmp/jade-oracle.XXXXXX)
mkdir -p $W/Sources/logic; sed 's/logic/logic/' $H/Package.swift > $W/Package.swift; cp $H/oracle-v2.swift $W/Sources/logic/main.swift
cp -R $S/JadeApp/Sources/JadeCore $W/Sources/JadeCore; rsync -a --exclude .build $S/JadeStore $W/
(cd $W && nice -n 15 swift build --scratch-path $W/.b -j 2 -Xswiftc -enable-testing 2>&1 | grep -E "error:|Build comp") || exit 1
$W/.b/debug/logic $H/../../2026-12-13-pilot-fixture/pilot-statement.csv
echo "scratch: $W (delete when done)"
