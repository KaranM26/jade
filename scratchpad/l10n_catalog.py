# A8: fill native/ios/JadeDevice/Jade/Localizable.xcstrings with German.
#   1. seed: every key whose English matches a web STRINGS.en value takes the web's STRINGS.de
#      ({var} placeholders mapped onto the key's %@/%lld by position);
#   2. then scratchpad/de_native.json (key → German, written for the native-only copy) on top.
#   python3 -I scratchpad/l10n_catalog.py           # write + coverage report
#   python3 -I scratchpad/l10n_catalog.py --check   # exit 1 unless every translatable key has German
import json, re, subprocess, sys
CAT = 'native/ios/JadeDevice/Jade/Localizable.xcstrings'
src = open('web/app.html').read()
a = src.index('const STRINGS={'); b = src.index('\n};', a) + 3
S = json.loads(subprocess.run(['node', '-e', src[a:b] + '\nprocess.stdout.write(JSON.stringify(STRINGS));'],
                              capture_output=True, text=True, check=True).stdout)
SPEC = re.compile(r'%(?:\d+\$)?(?:@|lld|ld|d|lf|f|\.\d+f)')
VAR = re.compile(r'\{(\w+)\}')
def norm_key(k): return re.sub(r'\s+', ' ', SPEC.sub('§', k)).strip()
def norm_web(s): return re.sub(r'\s+', ' ', VAR.sub('§', s)).strip()
web = {}
for key, en in S['en'].items():
    de = S['de'].get(key)
    if isinstance(en, str) and isinstance(de, str) and '<' not in en: web.setdefault(norm_web(en), (en, de))

def place(key, en, de):
    """The web's German with its {vars} turned into the key's specifiers, positional when >1."""
    specs = [re.sub(r'^%\d+\$', '%', m) for m in SPEC.findall(key)]
    names = VAR.findall(en)
    if len(specs) != len(names): return None
    pos = {}
    for i, n in enumerate(names): pos.setdefault(n, i)
    positional = len(specs) > 1 or any(len(re.findall(r'\{' + n + r'\}', de)) > 1 for n in names)
    def rep(m):
        i = pos.get(m.group(1))
        if i is None: return m.group(0)
        s = specs[i]
        return s if positional is False else '%' + str(i + 1) + '$' + s[1:]
    out = VAR.sub(rep, de)
    return None if VAR.search(out) else out

def translatable(k): return re.search(r'[A-Za-z]{2,}', SPEC.sub('', k)) is not None

cat = json.load(open(CAT))
native = json.load(open('scratchpad/de_native.json')) if __import__('os').path.exists('scratchpad/de_native.json') else {}
seeded = mine = 0; missing = []; conflicts = []
for k, v in cat['strings'].items():
    if not translatable(k):
        v.clear(); v['shouldTranslate'] = False; continue
    de = None
    if k in native: de = native[k]; mine += 1
    else:
        hit = web.get(norm_key(k))
        if hit: de = place(k, *hit); seeded += de is not None
    loc = v.setdefault('localizations', {})
    if de is None:
        loc.pop('de', None); missing.append(k); continue
    # English as the key reads (the sync may have left a positional rewrite of it)
    loc['de'] = {'stringUnit': {'state': 'translated', 'value': de}}
    # same specifiers on both sides, or the app would crash formatting
    def specs_of(s):   # {(position, type)}: a repeated positional is fine, a missing or extra one is not
        found = SPEC.findall(s); bare = [x for x in found if not re.match(r'%\d+\$', x)]
        if bare and len(bare) != len(found): return None          # never mix bare and positional
        return {(i + 1, x[1:]) for i, x in enumerate(found)} if bare else {(int(re.match(r'%(\d+)\$', x).group(1)), re.sub(r'^%\d+\$', '', x)) for x in found}
    want = {(i + 1, re.sub(r'^%\d+\$', '', x).lstrip('%')) for i, x in enumerate(SPEC.findall(k))}
    if specs_of(de) is None or specs_of(de) != want:
        if k in native: sys.exit(f'specifier mismatch in de_native.json:\n  {k!r}\n  {de!r}')
        loc.pop('de', None); missing.append(k); seeded -= 1; conflicts.append(k)
json.dump(cat, open(CAT, 'w'), ensure_ascii=False, indent=2, sort_keys=True); open(CAT, 'a').write('\n')
total = sum(1 for k in cat['strings'] if translatable(k))
print(f'translatable {total} · from the web {seeded} · native-only {mine} · missing {len(missing)} (of which {len(conflicts)} web German drops a placeholder)')
if '--missing' in sys.argv:
    json.dump({k: '' for k in sorted(missing)}, open('scratchpad/de_missing.json', 'w'), ensure_ascii=False, indent=1)
if '--check' in sys.argv and missing: sys.exit(1)
