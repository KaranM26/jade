# Jade icon concepts, drawn from the native Overview (2026-10-25). Not wired into the app.
#   python3 -I design/icon-concepts/gen.py   → one SVG per concept + gallery.html
import os
H = os.path.dirname(os.path.abspath(__file__))
MOSS, MOSS2, CREAM, PALE, APRICOT, NIGHT, CLAY = '#424D40', '#323B30', '#F3EFE2', '#BFE0A0', '#E9A5A1', '#13110C', '#B0402A'

def svg(body, bg):
    return f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 1024 1024" width="1024" height="1024">{bg}{body}</svg>'
_n = [0]
def grad(a, b):
    _n[0] += 1; i = f'g{_n[0]}'   # unique: the gallery inlines every SVG into one document
    return (f'<defs><linearGradient id="{i}" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="{a}"/>'
            f'<stop offset="1" stop-color="{b}"/></linearGradient></defs><rect width="1024" height="1024" fill="url(#{i})"/>')
def bars(heights, colors, base=760, w=92, gap=40):
    n = len(heights); x0 = (1024 - (n * w + (n - 1) * gap)) / 2
    return ''.join(f'<rect x="{x0 + i*(w+gap):.1f}" y="{base-h}" width="{w}" height="{h}" rx="{w/2}" fill="{c}"/>'
                   for i, (h, c) in enumerate(zip(heights, colors)))

C = {}
# The sprout: the Overview's pace line (spend climbing through the cycle) ending in a leaf —
# spending under control, money growing (the Savings tree). Centred inside iOS's safe area.
LINE = 'M200 760 C 330 755, 420 690, 500 600 S 640 420, 720 360'
LEAFP = 'M0 0 C 30 -110, 170 -160, 270 -110 C 200 -10, 80 30, 0 0 Z'
def leaf(x, y, rot, s, fill, vein, flip=False):
    return (f'<g transform="translate({x} {y}) rotate({rot}) scale({s} {-s if flip else s})"><path d="{LEAFP}" fill="{fill}"/>'
            f'<path d="M8 -6 C 90 -62, 160 -95, 236 -106" fill="none" stroke="{vein}" stroke-width="10" stroke-linecap="round"/></g>')
def sprout(line, leaf1, vein, w=66, leaf2=None):
    g = (f'<path d="{LINE}" fill="none" stroke="{line}" stroke-width="{w}" stroke-linecap="round"/>'
         + leaf(716, 362, -28, 1.12, leaf1, vein)                        # the main leaf, up and right
         + leaf(716, 362, -138, 0.8, leaf2 or leaf1, vein, flip=True))   # a younger one, up and left: a seedling's V
    return f'<g transform="translate(512 512) scale(.84) translate(-546 -451)">{g}</g>'
C['sprout-light'] = svg(sprout(CREAM, PALE, '#7FA866'), grad('#56634F', MOSS2))
C['sprout-dark'] = svg(sprout('#F1ECE4', '#9DC27A', '#5E7F48'), grad('#26221A', NIGHT))
C['sprout-tinted'] = svg(sprout('#FFFFFF', '#FFFFFF', '#00000030'), '<rect width="1024" height="1024" fill="#000"/>')
C['sprout-cream'] = svg(sprout(MOSS, '#6E9A5E', '#4F7A44'), f'<rect width="1024" height="1024" fill="{CREAM}"/>')
C['sprout-apricot'] = svg(sprout(NIGHT, '#3F6B3A', '#2C4E29'), f'<rect width="1024" height="1024" fill="{APRICOT}"/>')
C['sprout-mark'] = svg(sprout(MOSS, '#6E9A5E', '#4F7A44', w=74), '')

for k, s in C.items(): open(os.path.join(H, f'{k}.svg'), 'w').write(s)

cards = ''.join(f'''<figure><div class="big">{s}</div><div class="row"><div class="home">{s}</div><div class="tiny">{s}</div></div>
<figcaption>{k}</figcaption></figure>''' for k, s in C.items())
open(os.path.join(H, 'gallery.html'), 'w').write(f'''<!doctype html><meta charset="utf-8"><title>Jade icon concepts</title>
<style>body{{margin:0;padding:28px;background:#E9E4D6;font:600 15px -apple-system,system-ui;color:#1F241E}}
main{{display:grid;grid-template-columns:repeat(3,300px);gap:28px}}figure{{margin:0}}
.big svg{{width:300px;height:300px;border-radius:67px;display:block;box-shadow:0 2px 10px #0002}}
.row{{display:flex;gap:16px;align-items:end;margin-top:12px}}.home svg{{width:62px;height:62px;border-radius:14px;display:block}}
.tiny svg{{width:29px;height:29px;border-radius:7px;display:block}}figcaption{{margin-top:8px}}</style><main>{cards}</main>''')
print('wrote', len(C))
