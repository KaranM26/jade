#!/bin/zsh
# Swift side of the Android money-model differential. Usage: zsh run.sh [ios-src] ; then on Android: ./gradlew :core:test --tests '*MoneyDifferential*'
H=${0:A:h}; S=${1:-~/Library/Caches/jade-ios-src}; W=$(mktemp -d /tmp/jade-mdiff.XXXXXX); O=~/Library/Caches/jade-android/fixtures; mkdir -p $O
mkdir -p $W/Sources/logic; cp $H/../2026-12-13-launch-readiness-logic/harness/Package.swift $W/; cp $H/gen.swift $W/Sources/logic/main.swift
cp -R $S/JadeApp/Sources/JadeCore $W/Sources/JadeCore; rsync -a --exclude .build $S/JadeStore $W/
(cd $W && nice -n 15 swift build --scratch-path $W/.b -j 2 -Xswiftc -enable-testing 2>&1 | grep -E "error:|Build comp") || exit 1
$W/.b/debug/logic $O ${2:-400}
echo "scratch: $W (delete when done)"
