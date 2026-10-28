# Jade icon concepts, round 2 (2026-10-28): drawn from the login/landing tree (web/index.html,
# native LoginTree). Same lobed leaf outlines, wash and veins, same leaf greens, bark and paper.
#   python3 -I design/icon-concepts/gen_grove.py   → grove-*.svg + grove-gallery.html (+ grove-sheet.png)
import os, math
H = os.path.dirname(os.path.abspath(__file__))
PAPER, PAPER2, FOREST, FOREST2, INK = '#F4F2ED', '#EAE8E1', '#3F5147', '#5A7264', '#1C1C28'
LF = ['#B4C795', '#93AF6E', '#6E8F55', '#4B6B44']          # --lf-1…4
BARK, BARK2, VEIN, NIGHT = '#3B3428', '#5E5344', '#2B2822', '#14130F'

# the landing page's three lobed outlines and their offset washes (web/index.html OUTLINE / WASH)
OUTLINE = [
  'M0 0 C-12-5 -26-8 -33-19 C-40-30 -37-42 -26-47 C-19-50 -13-45 -11-50 C-7-58 7-58 11-50 C13-45 19-50 26-47 C37-42 40-30 33-19 C26-8 12-5 0 0 Z',
  'M0 0 C-14-4 -30-11 -33-24 C-36-38 -25-49 -12-48 C-5-48 -6-54 1-52 C14-49 29-42 31-27 C33-13 14-5 0 0 Z',
  'M0 0 C-10-8 -25-13 -27-27 C-29-41 -18-51 -3-51 C13-51 28-41 26-26 C24-12 11-8 0 0 Z']
WASH = [
  'M-2-4 C-11-9 -21-13 -26-21 C-32-30 -29-39 -20-43 C-14-46 -10-41 -8-45 C-5-51 5-51 8-45 C10-41 15-46 21-43 C29-39 32-30 26-21 C21-13 8-9 -2-4 Z',
  'M-2-5 C-13-8 -25-14 -27-25 C-30-36 -21-44 -10-43 C-4-43 -5-48 1-46 C12-43 24-37 26-25 C27-14 11-9 -2-5 Z',
  'M-1-5 C-9-12 -21-16 -23-27 C-25-38 -16-45 -3-45 C10-45 23-37 21-25 C19-13 9-12 -1-5 Z']

_n = [0]
def uid(p): _n[0] += 1; return f'{p}{_n[0]}'

def leaf(x, y, rot, s, c1, c2, vein=VEIN, veins=True, v=0, wash=True):
    """One landing-page leaf, base at (x,y), grown along its rotated −y, scaled s (52 units ≈ s·52 px)."""
    i = v % 3; cid = uid('c')
    vs = ''
    if veins:
        vs = f'<path d="M0 -2 Q1 -26 0 -45" stroke="{vein}" stroke-width="2.2" fill="none" opacity=".34" stroke-linecap="round"/>'
        for k in range(4):
            yy = -11 - k * 9.5; sp = 10 + k * 3.4; dy = yy - 8 - k * 1.6
            for sg in (-1, 1):
                vs += (f'<path d="M0 {yy} Q{sg*sp*.55:.1f} {yy-3:.1f} {sg*sp:.1f} {dy:.1f}" stroke="{vein}" '
                       f'stroke-width="1.2" fill="none" opacity=".22"/>')
        vs = f'<g clip-path="url(#{cid})">{vs}</g>'
    w = f'<path d="{WASH[i]}" fill="{c2}" opacity=".6" transform="translate(-3 -2.5)"/>' if wash else ''
    return (f'<defs><clipPath id="{cid}"><path d="{OUTLINE[i]}"/></clipPath></defs>'
            f'<g transform="translate({x} {y}) rotate({rot}) scale({s})">'
            f'<path d="{OUTLINE[i]}" fill="{c1}" stroke="{vein}" stroke-width="1" stroke-opacity=".17"/>{w}{vs}</g>')

def svg(body, bg=''):
    return f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 1024 1024" width="1024" height="1024">{bg}{body}</svg>'
def flat(c): return f'<rect width="1024" height="1024" fill="{c}"/>'
def grad(a, b):
    i = uid('g')
    return (f'<defs><linearGradient id="{i}" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="{a}"/>'
            f'<stop offset="1" stop-color="{b}"/></linearGradient></defs><rect width="1024" height="1024" fill="url(#{i})"/>')

# ── A · Grove: the landing tree, reduced to what survives at 60 px ──────────────────────────
def grove(bark=BARK, greens=LF, shadow='#00000018', vein=VEIN, mono=None):
    g = greens if mono is None else [mono] * 4
    trunk = (f'<path d="M488 800 C 494 700, 498 610, 500 520 L 524 520 C 526 610, 530 700, 536 800 Z" fill="{bark}"/>'
             f'<path d="M503 640 C 470 600, 430 570, 380 548" stroke="{bark}" stroke-width="22" fill="none" stroke-linecap="round"/>'
             f'<path d="M520 610 C 560 575, 600 555, 650 540" stroke="{bark}" stroke-width="20" fill="none" stroke-linecap="round"/>'
             f'<path d="M512 540 C 510 480, 512 430, 514 380" stroke="{bark}" stroke-width="16" fill="none" stroke-linecap="round"/>')
    ground = f'<ellipse cx="512" cy="804" rx="190" ry="20" fill="{shadow}"/>' if shadow else ''
    # canopy: back leaves darker, front leaves lighter — the landing page's depth cue
    L = [  # x, y, rot, scale, shade, outline
        (372, 560, -70, 2.6, 3, 0), (650, 548, 64, 2.6, 3, 1), (460, 470, -38, 2.8, 2, 2), (566, 462, 34, 2.8, 2, 0),
        (514, 392, -6, 3.0, 1, 1), (404, 500, -96, 2.4, 2, 2), (624, 488, 98, 2.4, 1, 1), (514, 560, 180, 2.0, 3, 2),
        (452, 600, -128, 2.2, 1, 0), (580, 596, 126, 2.2, 0, 1), (512, 300, 4, 2.2, 0, 2),
        (432, 416, -22, 2.4, 1, 2), (596, 410, 24, 2.4, 1, 0), (338, 498, -82, 2.1, 2, 1), (690, 488, 82, 2.1, 2, 2)]
    leaves = ''.join(leaf(x, y, r, s, g[sh], g[min(sh + 1, 3)] if mono is None else mono, vein, veins=mono is None, v=v,
                          wash=mono is None) for x, y, r, s, sh, v in L)
    return f'<g transform="translate(512 520) scale(1.2) translate(-512 -530)">{ground + trunk + leaves}</g>'

# ── B · Coin leaf: one landing leaf, big — round like a coin, alive like a leaf ───────────────
def coin(c1, c2, stem, vein=VEIN, veins=True):
    return (f'<path d="M512 812 C 512 780, 510 760, 506 742" stroke="{stem}" stroke-width="30" stroke-linecap="round" fill="none"/>'
            + leaf(506, 742, 0, 8.0, c1, c2, vein, veins=veins, v=0))

# ── C · Sapling: the sprout of round 1 grown up — a thin stem, three landing leaves ─────────
def sapling(stem, greens, vein=VEIN, shadow='#00000014'):
    s = (f'<path d="M512 806 C 510 710, 500 620, 512 500 C 520 440, 512 380, 508 340" stroke="{stem}" stroke-width="30" '
         f'stroke-linecap="round" fill="none"/>')
    gnd = f'<ellipse cx="512" cy="812" rx="150" ry="16" fill="{shadow}"/>' if shadow else ''
    return (gnd + s + leaf(506, 640, -62, 4.2, greens[2], greens[3], vein, v=1)
            + leaf(510, 510, 58, 4.4, greens[1], greens[2], vein, v=2)
            + leaf(508, 342, 0, 4.4, greens[0], greens[1], vein, v=0))

# ── D · Canopy ring: the crown seen from below — leaves fanned round one point ───────────────
def ring(greens, vein=VEIN, centre=PAPER):
    out = ''
    for k in range(7):
        a = k * 360 / 7 - 90
        out += leaf(512, 532, a + 90, 5.1, greens[k % 4], greens[(k + 1) % 4], vein, v=k)
    return out + f'<circle cx="512" cy="532" r="34" fill="{centre}"/>'

C = {}
C['grove-paper'] = svg(grove(), flat(PAPER))
C['grove-forest'] = svg(grove(bark='#2A241B', shadow='#00000030'), grad(FOREST2, FOREST))
C['grove-night'] = svg(grove(bark='#6B5E4C', shadow='#FFFFFF12', vein='#000'), grad('#22201A', NIGHT))
C['grove-tinted'] = svg(grove(bark='#FFFFFF', shadow=None, mono='#FFFFFF'), flat('#000'))
C['coin-forest'] = svg(coin(LF[0], LF[1], '#E9E4D6'), grad(FOREST2, FOREST))
C['coin-paper'] = svg(coin(LF[2], LF[3], BARK), flat(PAPER))
C['coin-gold'] = svg(coin('#D9B25C', '#B6892F', BARK, vein='#5A3E10'), grad('#2E3B33', '#1E2722'))
C['sapling-paper'] = svg(sapling(BARK, LF), flat(PAPER))
C['sapling-forest'] = svg(sapling('#EDE8DC', LF, shadow='#00000026'), grad(FOREST2, FOREST))
C['ring-paper'] = svg(ring(LF), flat(PAPER))
C['ring-forest'] = svg(ring(LF, centre=FOREST), grad(FOREST2, FOREST))
C['ring-night'] = svg(ring(LF, vein='#000', centre=NIGHT), grad('#22201A', NIGHT))

for k, s in C.items(): open(os.path.join(H, f'{k}.svg'), 'w').write(s)

mark = lambda s, vb: s.replace('viewBox="0 0 1024 1024" width="1024" height="1024"', f'viewBox="{vb}" width="104" height="104"')
lock = lambda s, bg, ink, vb='120 120 784 784': (f'<div class="lock" style="background:{bg};color:{ink}">{mark(s, vb)}<span>Jade</span></div>')
cards = ''.join(f'''<figure><div class="big">{s}</div><div class="row"><div class="home">{s}</div><div class="tiny">{s}</div></div>
<figcaption>{k}</figcaption></figure>''' for k, s in C.items())
locks = (lock(svg(grove(shadow=None)), PAPER, INK) + lock(svg(grove(bark='#CFC6B4', shadow=None)), NIGHT, '#F1ECE4')
         + lock(svg(coin(LF[2], LF[3], BARK)), PAPER, INK) + lock(svg(sapling(BARK, LF, shadow=None)), PAPER, INK))
open(os.path.join(H, 'grove-gallery.html'), 'w').write(f'''<!doctype html><meta charset="utf-8"><title>Jade icon concepts · grove</title>
<link href="https://fonts.googleapis.com/css2?family=Instrument+Serif&display=swap" rel="stylesheet">
<style>body{{margin:0;padding:28px;background:#E9E4D6;font:600 15px -apple-system,system-ui;color:#1F241E;width:1012px}}
h2{{font:400 34px 'Instrument Serif',serif;margin:6px 0 18px}}
main{{display:grid;grid-template-columns:repeat(4,232px);gap:24px}}figure{{margin:0}}
.big svg{{width:232px;height:232px;border-radius:52px;display:block;box-shadow:0 2px 10px #0002}}
.row{{display:flex;gap:14px;align-items:end;margin-top:10px}}.home svg{{width:60px;height:60px;border-radius:14px;display:block}}
.tiny svg{{width:29px;height:29px;border-radius:7px;display:block}}figcaption{{margin-top:6px}}
.locks{{display:grid;grid-template-columns:repeat(2,1fr);gap:16px;margin-top:30px}}
.lock{{display:flex;align-items:center;gap:14px;padding:22px 30px;border-radius:18px}}
.lock span{{font:400 84px/1 'Instrument Serif',serif;letter-spacing:-.5px}}</style>
<h2>Grove — icons from the landing tree</h2><main>{cards}</main><div class="locks">{locks}</div>''')
print('wrote', len(C))
