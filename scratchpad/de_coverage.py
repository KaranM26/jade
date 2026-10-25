# A8 sizing: how much of the native app's copy the web's German dictionary already covers.
#   node -e "…" is not needed: this reads STRINGS straight out of web/app.html.
#   python3 -I scratchpad/de_coverage.py            # summary
#   python3 -I scratchpad/de_coverage.py --misses   # every native literal with no web match
import json, re, glob, subprocess, sys
src = open('web/app.html').read()
a = src.index('const STRINGS={'); b = src.index('\n};', a) + 3
js = src[a:b] + '\nprocess.stdout.write(JSON.stringify(STRINGS));'
S = json.loads(subprocess.run(['node', '-e', js], capture_output=True, text=True, check=True).stdout)
en = S['en']
norm = lambda s: re.sub(r'\s+', ' ', s.replace('{app}', 'Jade').replace('\\(Brand.name)', 'Jade')).strip()
by_en = {norm(v): k for k, v in en.items() if isinstance(v, str)}
lits = set()
for f in glob.glob('native/ios/JadeApp/Sources/Jade*/*.swift'):
    for m in re.finditer(r'"((?:[^"\\\n]|\\.)*)"', open(f).read()):
        s = m.group(1)
        if re.search(r'[A-Za-z]{2,} [A-Za-z]{2,}', s) or re.match(r'^[A-Z][a-z]+$', s): lits.add(s)
plain = sorted(l for l in lits if '\\(' not in l or '\\(Brand.name)' in l)
hit = [l for l in plain if norm(l) in by_en]
print(f'web keys {len(en)} (de {len(S["de"])}) · native sentence-like literals {len(lits)} · '
      f'without interpolation {len(plain)} · exact web EN matches {len(hit)} ({100*len(hit)//max(len(plain),1)}%)')
if '--misses' in sys.argv:
    for l in plain:
        if norm(l) not in by_en: print('  ', l)
