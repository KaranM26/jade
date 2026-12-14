#!/bin/zsh
# Usage: run.sh /path/to/native   (the dir that holds ios/ and android/). Builds in a mktemp dir; touches nothing else.
# Optional: run.sh /path/to/native <case-prefix>   e.g. D1, P7, crash
N=${1:?usage: run.sh /path/to/native [case]}; CASE=${2:-all}; H=${0:A:h}
W=$(mktemp -d /tmp/jade-repro.XXXXXX)
mkdir -p $W/Sources/repro; cp $H/Package.swift $W/; cp $H/Sources/repro/*.swift $W/Sources/repro/
cp -R $N/ios/JadeApp/Sources/JadeCore $W/Sources/JadeCore; rsync -a --exclude .build $N/ios/JadeStore $W/   # not cp: a live checkout's .build hangs on iCloud
(cd $W && nice -n 15 swift build --scratch-path $W/.b -j 2 -Xswiftc -enable-testing 2>&1 | grep -E "error:|Build comp") || exit 1
$W/.b/debug/repro $CASE
# Android: calls the compiled Kotlin core (no Gradle). Only valid if the classes are newer than every source file.
C=~/Library/Caches/jade-android/core/classes/kotlin/main; J="/Applications/Android Studio.app/Contents/jbr/Contents/Home/bin"
K=$(find ~/.gradle/caches -name 'kotlin-stdlib-2*.jar' | head -1)
if [ -d "$C" ] && [ -x "$J/java" ] && [ -n "$K" ] && [ -z "$(find $N/android/core/src/main -name '*.kt' -newer $C/jade/core/StatementImport.class | head -1)" ]; then
  mkdir -p $W/a && "$J/javac" -cp "$C:$K" -d $W/a $H/android/A.java && "$J/java" -Xmx128m -cp "$W/a:$C:$K" A
else echo "Android probes skipped (classes missing or older than a source file)"; fi
echo "scratch: $W (delete when done)"
