#!/bin/zsh
# Rebuilds the fixture from scratch against a copy of the iOS source and checks it.
# Usage: zsh run.sh [ios-src-dir]   default ~/Library/Caches/jade-ios-src-engineering (an rsync of native/ios)
H=${0:A:h}; S=${1:-~/Library/Caches/jade-ios-src-engineering}; W=$(mktemp -d /tmp/jade-fixture.XXXXXX)
mkdir -p $W/Sources/fixture; cp $H/Package.swift $W/; cp $H/main.swift $W/Sources/fixture/
cp -R $S/JadeApp/Sources/JadeCore $W/Sources/JadeCore; rsync -a --exclude .build $S/JadeStore $W/
python3 $H/make_csv.py > $W/pilot-statement.csv || exit 1
cmp -s $W/pilot-statement.csv $H/../pilot-statement.csv && echo "CSV identical to the shipped one" || echo "CSV DIFFERS from the shipped one"
(cd $W && nice -n 15 swift build --scratch-path $W/.b -j 2 -Xswiftc -enable-testing 2>&1 | grep -E "error:|Build comp") || exit 1
$W/.b/debug/fixture $W/pilot-statement.csv $W/out.finlybackup jade-pilot-2026
echo "scratch: $W (delete when done)"
