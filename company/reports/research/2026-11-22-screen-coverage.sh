#!/bin/sh
# Reproduces the screen inventory and the per-file visible-string extraction for the
# 2026-11-22 simplicity review. Read-only. Usage: sh screen-coverage.sh [strings <file.swift>]
R=/Users/karanmody/Documents/Finance/finly-cloud/native
IOS=$R/ios/JadeApp/Sources/JadeUI
AND=$R/android/app/src/main/kotlin/app/finly/mobile
if [ "$1" = "strings" ]; then
  # every literal the user can read: Text("..."), String(localized: "..."), Button("..."), navigationTitle, Section("...")
  grep -nE 'Text\("|String\(localized: "|Button\("|navigationTitle\("|Section\("|Label\("|TextField\("|placeholder' "$IOS/$2" | sed -E 's/^([0-9]+):[[:space:]]*/\1: /' | cut -c1-230
  exit 0
fi
echo "iOS view structs (screens, sheets, cards, steps, components):"
grep -rhE "struct [A-Za-z0-9_]+: *View" "$IOS"/*.swift | wc -l
echo "iOS files:"; ls "$IOS"/*.swift | wc -l
echo "Android composables named Screen/Sheet/Card/Dialog/Flow/Page/Step:"
grep -rhE "^\s*(private |internal )?fun [A-Za-z0-9_]*(Screen|Sheet|Card|Dialog|Flow|Page|Step|Section)\(" "$AND"/*.kt | wc -l
echo "Android string resources (en / de):"
grep -c "<string " "$R/android/app/src/main/res/values/strings.xml" "$R/android/app/src/main/res/values-de/strings.xml"
echo "iOS xcstrings keys:"
grep -c '^    "' "$R/ios/JadeDevice/Jade/Localizable.xcstrings"
