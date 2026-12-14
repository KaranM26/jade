#!/bin/zsh
# Setup stress test (D-founder-30). Usage: zsh run.sh [ios-src]  (default: Engineering's sync of the main checkout)
H=${0:A:h}; S=${1:-~/Library/Caches/jade-ios-src-engineering}; W=$(mktemp -d /tmp/jade-setup.XXXXXX)
mkdir -p $W/Sources/logic; cp $H/../../2026-12-13-launch-readiness-logic/harness/Package.swift $W/; cp $H/main.swift $W/Sources/logic/main.swift
cp -R $S/JadeApp/Sources/JadeCore $W/Sources/JadeCore; rsync -a --exclude .build $S/JadeStore $W/
(cd $W && nice -n 15 swift build --scratch-path $W/.b -j 2 -Xswiftc -enable-testing 2>&1 | grep -E "error:|Build comp") || { echo "scratch: $W"; exit 1; }
$W/.b/debug/logic
echo "scratch: $W (delete when done)"
