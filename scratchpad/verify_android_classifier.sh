#!/bin/zsh
# Regenerates what the REAL Swift says for the classifier corpus and the store operations. The Kotlin tests then compare against those files.
set -euo pipefail
ROOT="${0:A:h:h}"; cd "$ROOT"
python3 -I scratchpad/gen_android_classifier_tables.py --check
R="$HOME/Library/Caches/jade-android/fixtures"; mkdir -p "$R"
[[ -f "$R/diff_inputs.json" ]] || python3 -I scratchpad/gen_android_diff_inputs.py
[[ -f "$R/import_inputs.json" ]] || python3 -I scratchpad/gen_android_import_inputs.py
[[ -f "$R/module_inputs.json" ]] || python3 -I scratchpad/gen_android_module_inputs.py
[[ -f "$R/recap_inputs.json" ]] || python3 -I scratchpad/gen_android_recap_inputs.py
[[ -f "$R/mask_inputs.json" ]] || python3 -I scratchpad/gen_android_mask_inputs.py
[[ -f "$R/treat_inputs.json" ]] || python3 -I scratchpad/gen_android_treat_inputs.py
(cd native/ios/JadeApp && JADE_CLASSIFIER_IN="$R/classifier_inputs.json" JADE_CLASSIFIER_OUT="$R/classifier_swift.json" \
  JADE_MASK_IN="$R/mask_inputs.json" JADE_MASK_OUT="$R/mask_swift.json" JADE_TREAT_IN="$R/treat_inputs.json" JADE_TREAT_OUT="$R/treat_swift.json" JADE_DIFF_IN="$R/diff_inputs.json" JADE_DIFF_OUT="$R/diff_swift.json" JADE_IMPORT_IN="$R/import_inputs.json" JADE_IMPORT_OUT="$R/import_swift.json" JADE_MODULES_IN="$R/module_inputs.json" JADE_MODULES_OUT="$R/module_swift.json" JADE_RECAP_IN="$R/recap_inputs.json" JADE_RECAP_OUT="$R/recap_swift.json" \
  swift test --scratch-path "$HOME/Library/Caches/jade-android/swift-build" --filter 'AndroidMaskFixtureTests|AndroidTreatFixtureTests|AndroidClassifierFixtureTests|AndroidDiffFixtureTests|AndroidImportFixtureTests|AndroidModuleFixtureTests|AndroidRecapFixtureTests' 2>&1 | tail -4 | cut -c1-200)
ls -la "$R" | cut -c30-
python3 -I - <<'P'
import json,os
R=os.path.expanduser('~/Library/Caches/jade-android/fixtures'); D=R+'/device'; os.makedirs(D,exist_ok=True)
i=json.load(open(R+'/import_inputs.json')); w=json.load(open(R+'/import_swift.json'))
json.dump({'dates':i['dates'],'amounts':i['amounts'],'redact':i['redact'],'wantDates':w['dates'],'wantAmounts':w['amounts'],'wantRedact':[r['text'] for r in w['redact']],'csv':i['csv'],'wantCsv':[r['rows'] for r in w['csv']]},open(D+'/import.json','w'),ensure_ascii=False)
c=json.load(open(R+'/classifier_swift.json'))
json.dump(c,open(D+'/classifier.json','w'),ensure_ascii=False)
P
