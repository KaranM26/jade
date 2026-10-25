# A8 codemod: wrap user-facing Swift string literals in String(localized:) where they sit at a
# plain value position, so the compiler extracts them into the catalog. Conservative on purpose:
# anything it is unsure of is REPORTED, never rewritten.
#   python3 -I scratchpad/l10n_codemod.py FILE...            # dry run: what would change + what needs a hand
#   python3 -I scratchpad/l10n_codemod.py --write FILE...
import re, sys

def literals(src):
    """Top-level "…" literals as (start, end, has_nested) — end is past the closing quote.
    Skips raw (#"…"#) and multi-line (\"\"\") literals and comments; follows \\( … ) nesting."""
    out, i, n = [], 0, len(src)
    def scan_lit(j):            # j at opening quote; returns (end, nested)
        j += 1; nested = False
        while j < n:
            c = src[j]
            if c == '\\' and j + 1 < n and src[j+1] == '(':
                j = scan_expr(j + 2); nested = True; continue
            if c == '\\': j += 2; continue
            if c == '"': return j + 1, nested
            if c == '\n': return j, nested
            j += 1
        return j, nested
    def scan_expr(j):           # inside \( … ); returns index past the matching )
        depth = 1
        while j < n and depth:
            c = src[j]
            if c == '"': j, _ = scan_lit(j); continue
            if c == '(': depth += 1
            elif c == ')': depth -= 1
            j += 1
        return j
    while i < n:
        if src.startswith('//', i): i = src.find('\n', i); i = n if i < 0 else i; continue
        if src.startswith('/*', i): i = src.find('*/', i) + 2; continue
        if src.startswith('"""', i): i = src.find('"""', i + 3) + 3; continue
        if src[i] == '#' and i + 1 < n and src[i+1] == '"':
            k = src.find('"#', i + 2); i = k + 2; continue
        if src[i] == '"':
            e, nested = scan_lit(i); out.append((i, e, nested)); i = e; continue
        i += 1
    return out

# words with a SPACE between them (an identifier like "AppIcon-Amber" or "suggest-treat" has none), or one capitalised word
SENTENCE = re.compile(r'[A-Za-z]{2,} [A-Za-z]|[A-Za-z] [A-Za-z]{2,}|^[A-Z][a-z]{2,}[.…!?]?$')
KEYED = re.compile(r'(?:\b(?:Text|Button|Label|Section|Toggle|LabeledContent|navigationTitle|TextField|SecureField|Picker|Menu|Link|help|alert|confirmationDialog|ProgressView|ContentUnavailableView|Stepper|DatePicker|accessibilityLabel|accessibilityHint|accessibilityValue|PrimaryButton|SecondaryButton)\(\s*)$')
SKIP_LINE = re.compile(r'symbol: "|merchant: "|bankName: "|exchange: "|invoke\(|replacingOccurrences|range\(of:|^\s*case \w+ = "|@Guide|@Generable|print\(|fatalError|precondition|assert|Logger|forKey:|forResource:|String\(localized:|verbatim:|#Preview|LocalizedStringResource')
PREV_OK = set('(,:?=[{')

def plan(path):
    src = open(path).read()
    edits, manual = [], []
    for s, e, nested in literals(src):
        body = src[s+1:e-1]
        plain = re.sub(r'\\\((?:[^()]|\([^()]*\))*\)', ' ', body)
        if not SENTENCE.search(plain.strip()): continue
        ls = src.rfind('\n', 0, s) + 1; le = src.find('\n', e); le = len(src) if le < 0 else le
        line, lineno = src[ls:le], src.count('\n', 0, s) + 1
        if line.lstrip().startswith('//'): continue
        before = src[ls:s].rstrip(); after = src[e:le].lstrip()
        if KEYED.search(src[ls:s]): continue                       # already a LocalizedStringKey
        if SKIP_LINE.search(line): manual.append((lineno, 'skip-line', line.strip())); continue
        # a literal that is itself compared or searched for is code, not copy
        if re.search(r'(==|!=|hasPrefix\(|hasSuffix\(|contains\(|starts\(with:)\s*$', before) or re.match(r'(==|!=)', after):
            manual.append((lineno, 'compared', line.strip())); continue
        # "1 item" / "2 items" glued with a ternary inside the literal: needs two keys
        if re.search(r'\\\([^()]*==\s*1\s*\?\s*"', body):
            manual.append((lineno, 'plural', line.strip())); continue
        whole = src[:s].rstrip(); prev = whole[-1:]   # across line breaks: arrays of paragraphs
        prev_ok = prev in PREV_OK or re.search(r'\b(return|in|else|case [.\w]+:)$', whole) is not None
        nxt = after[:1]
        if before.endswith('+') or after.startswith('+'):
            manual.append((lineno, 'concatenated', line.strip())); continue
        if not prev_ok or nxt not in (')', ',', ']', ':', '}', '', '.', ';'):
            manual.append((lineno, 'position', line.strip())); continue
        if nested and re.search(r'\\\([^)]*"', body):                # literals inside its interpolations
            manual.append((lineno, 'nested-fragments', line.strip()))
        edits.append((s, e))
    return src, edits, manual

write = '--write' in sys.argv
for path in [a for a in sys.argv[1:] if not a.startswith('--')]:
    src, edits, manual = plan(path)
    out = src
    for s, e in sorted(edits, reverse=True):
        out = out[:s] + 'String(localized: ' + out[s:e] + ')' + out[e:]
    # a ternary must not mix a translated branch with an untranslated one
    for _ in range(3):
        out = re.sub(r'(String\(localized: "(?:[^"\\\n]|\\.)*"\)\s*:\s*)("(?=[^"\n]*[A-Za-z])(?:[^"\\\n]|\\.)*")(?=\s*[),\]\n}])', r'\1String(localized: \2)', out)
        out = re.sub(r'(\?\s*)("(?=[^"\n]*[A-Za-z])(?:[^"\\\n]|\\.)*")(\s*:\s*String\(localized:)', r'\1String(localized: \2)\3', out)
    print(f'== {path}: {len(edits)} wrapped, {len(manual)} for a hand')
    for ln, why, l in manual: print(f'   {ln:4} [{why}] {l[:170]}')
    if write and edits: open(path, 'w').write(out)
