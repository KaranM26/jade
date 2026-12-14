#!/bin/sh
# Runs delete-account against fakes (no network, no Supabase): guard, order, failures, no id in logs.
# Needs Node 23+ (runs .ts directly). Usage: sh supabase/functions/delete-account/test/run.sh
set -e
D=$(cd "$(dirname "$0")" && pwd); W=$(mktemp -d)
{ echo 'import { createClient } from "./fake.ts";'; grep -v '^import ' "$D/../index.ts"; } > "$W/da_under_test.ts"
cp "$D/fake.ts" "$D/run.ts" "$W/"
cd "$W" && node run.ts 2>&1 | grep -E "^(PASS|FAIL)"
