"""Builds sheet.html (side-by-side comparison) next to the SVGs gen.py wrote."""
import json, sys
OUT = sys.argv[1]
opts = json.load(open(f'{OUT}/options.json'))

def ios(src, px, extra=''):
    r = round(px * 0.2237, 1)   # iOS continuous-corner radius ≈ 22.37% of the side
    return f'<img src="{src}" width="{px}" height="{px}" style="border-radius:{r}px;{extra}">'

def tinted(px, tint):
    r = round(px * 0.2237, 1)
    return (f'<span class="tw" style="width:{px}px;height:{px}px;border-radius:{r}px"><img src="tinted.svg" width="{px}" height="{px}">'
            f'<i style="background:{tint}"></i></span>')

def clear(px):
    r = round(px * 0.2237, 1)
    return (f'<span class="cl" style="width:{px}px;height:{px}px;border-radius:{r}px"><img src="monochrome.svg" width="{px}" height="{px}"></span>')

def adaptive(src, px, shape):
    rad = '50%' if shape == 'circle' else f'{round(px*.3)}px'
    return f'<img src="{src}" width="{px}" height="{px}" style="border-radius:{rad}">'

def themed(px):
    return f'<span class="th" style="width:{px}px;height:{px}px"><img src="monochrome.svg" width="{px}" height="{px}"></span>'

rows = ''
for o in opts:
    k = o['k']
    big = ios(f'{k}.svg', 200)
    small = lambda src: ''.join(f'<div class="sz">{ios(src, p)}<em>{p}</em></div>' for p in (29, 40, 60))
    rows += f'''<section class="opt"><div class="hd"><h2>{o["n"]}</h2><p>{o["note"]}</p></div>
<div class="row">
 <div class="cell"><b>1024 master</b>{big}</div>
 <div class="cell wall light"><b>Light wallpaper · 29 / 40 / 60 px</b><div class="sm">{small(f"{k}.svg")}</div></div>
 <div class="cell wall darkw"><b>Dark wallpaper · 29 / 40 / 60 px</b><div class="sm">{small(f"{k}.svg")}</div></div>
 <div class="cell wall darkw"><b>iOS dark-mode icon</b><div class="sm">{small(f"{k}-dark.svg")}</div></div>
 <div class="cell wall light"><b>Android adaptive · circle / squircle</b><div class="sm">{adaptive(f"{k}.svg", 48, "circle")}{adaptive(f"{k}.svg", 48, "sq")}{adaptive(f"{k}.svg", 32, "circle")}</div></div>
</div></section>'''

shared = f'''<section class="opt"><div class="hd"><h2>Modes that drop the gradient (same for every option)</h2>
<p>iOS tinted: a grayscale leaf on black that the system colours (HIG, "App icons"). iOS 26 clear: an approximation, a light leaf over a glassy tile. Android 13+ themed: a one-colour silhouette. In all three the background gradient is gone, so the leaf alone must carry the icon. <b>The shipped Android icon has no &lt;monochrome&gt; layer at all</b>, so today themed-icon users get the full-colour icon.</p></div>
<div class="row">
 <div class="cell wall light"><b>iOS tinted (moss tint) · 29 / 40 / 60</b><div class="sm">{''.join(f'<div class="sz">{tinted(p, "#B7C792")}<em>{p}</em></div>' for p in (29,40,60))}</div></div>
 <div class="cell wall photo"><b>iOS 26 clear (approx.) · 29 / 40 / 60</b><div class="sm">{''.join(f'<div class="sz">{clear(p)}<em>{p}</em></div>' for p in (29,40,60))}</div></div>
 <div class="cell wall light"><b>Android themed (monochrome)</b><div class="sm">{themed(48)}{themed(32)}</div></div>
</div></section>'''

html = f'''<!doctype html><meta charset="utf-8"><title>Gradient icon options</title><style>
body{{margin:0;padding:24px;background:#EFE7D7;color:#2B2A28;font:14px/1.4 -apple-system,system-ui,sans-serif}}
h1{{font-size:22px;margin:0 0 4px}} .sub{{color:#55534E;margin:0 0 18px}}
.opt{{background:#FBF7EF;border:1px solid #E0D5C0;border-radius:14px;padding:14px 16px;margin:0 0 14px}}
.hd h2{{font-size:16px;margin:0}} .hd p{{margin:2px 0 10px;color:#55534E;max-width:1100px}}
.row{{display:flex;gap:12px;align-items:stretch;flex-wrap:wrap}}
.cell{{display:flex;flex-direction:column;gap:8px;padding:10px;border-radius:10px;min-width:150px}}
.cell b{{font-size:11px;font-weight:600;color:inherit;opacity:.75}}
.light{{background:linear-gradient(160deg,#E9EEF3,#D7DEE6);color:#222}}
.darkw{{background:linear-gradient(160deg,#1E2228,#0E1013);color:#ddd}}
.photo{{background:linear-gradient(135deg,#C46A3A,#3B5C7A 55%,#1D2A20);color:#fff}}
.sm{{display:flex;gap:14px;align-items:flex-end}} .sz{{display:flex;flex-direction:column;align-items:center;gap:3px}}
.sz em{{font-style:normal;font-size:10px;opacity:.6}}
img{{display:block}}
.tw{{position:relative;display:block;overflow:hidden;background:#000}} .tw i{{position:absolute;inset:0;mix-blend-mode:multiply}}
.cl{{display:block;overflow:hidden;background:rgba(255,255,255,.18);box-shadow:inset 0 0 0 1px rgba(255,255,255,.35);backdrop-filter:blur(8px)}}
.cl img{{filter:invert(1);opacity:.85}}
.th{{display:block;border-radius:50%;overflow:hidden;background:#DCE5C8}} .th img{{filter:invert(21%) sepia(18%) saturate(900%) hue-rotate(40deg) brightness(.9)}}
</style><h1>D-design-1 · gradient app icon: options</h1>
<p class="sub">Same coin-forest leaf; only fills change. Small sizes are drawn at 1 CSS px = 1 px, so a dpr-1 screenshot shows the true pixels. Generated 2026-11-03 by gen.py + sheet.py.</p>
{rows}{shared}'''
open(f'{OUT}/sheet.html', 'w').write(html)
print('sheet ok')
