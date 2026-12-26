#!/bin/sh
# Runs bank against fakes (no network, no Supabase): account ownership, path tricks, disconnect revokes, ledger failure.
# Needs Node 23+ (runs .ts directly). Usage: sh supabase/functions/bank/test/run.sh
set -e
D=$(cd "$(dirname "$0")" && pwd); W=$(mktemp -d)
{ echo 'import { activeBankSessions, createClient, gate, gateDenial } from "./fake.ts";'; grep -v '^import ' "$D/../index.ts"; } > "$W/bank_under_test.ts"
cp "$D/fake.ts" "$D/run.ts" "$W/"
cd "$W"; node run.ts > out.txt 2>&1 || { cat out.txt; exit 1; }
grep -E "^(PASS|FAIL)" out.txt; ! grep -q "^FAIL" out.txt
