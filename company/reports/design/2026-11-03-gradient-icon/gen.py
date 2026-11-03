"""Gradient app-icon options for D-design-1. Writes SVGs + sheet.html into OUT.
Leaf geometry is coin-forest.svg's, unchanged; only fills/backgrounds vary."""
import os, sys
OUT = sys.argv[1]
os.makedirs(OUT, exist_ok=True)

LEAF = "M0 0 C-12-5 -26-8 -33-19 C-40-30 -37-42 -26-47 C-19-50 -13-45 -11-50 C-7-58 7-58 11-50 C13-45 19-50 26-47 C37-42 40-30 33-19 C26-8 12-5 0 0 Z"
INNER = "M-2-4 C-11-9 -21-13 -26-21 C-32-30 -29-39 -20-43 C-14-46 -10-41 -8-45 C-5-51 5-51 8-45 C10-41 15-46 21-43 C29-39 32-30 26-21 C21-13 8-9 -2-4 Z"
VEINS = [(-11.0, 5.5, 10.0, 19.0), (-20.5, 7.4, 13.4, 30.1), (-30.0, 9.2, 16.8, 41.2), (-39.5, 11.1, 20.2, 52.3)]

def leaf(uid, fill, inner, inner_op, vein, stem, outline_op=.17, vein_op=(.34, .22)):
    v = f'<path d="M0 -2 Q1 -26 0 -45" stroke="{vein}" stroke-width="2.2" fill="none" opacity="{vein_op[0]}" stroke-linecap="round"/>'
    for y, cx, ex, ey in VEINS:
        for s in (-1, 1):
            v += f'<path d="M0 {y} Q{s*cx} {y-3} {s*ex} {-ey}" stroke="{vein}" stroke-width="1.2" fill="none" opacity="{vein_op[1]}"/>'
    return (f'<path d="M512 812 C 512 780, 510 760, 506 742" stroke="{stem}" stroke-width="30" stroke-linecap="round" fill="none"/>'
            f'<defs><clipPath id="c{uid}"><path d="{LEAF}"/></clipPath></defs>'
            f'<g transform="translate(506 742) scale(8)"><path d="{LEAF}" fill="{fill}" stroke="#2B2822" stroke-width="1" stroke-opacity="{outline_op}"/>'
            f'<path d="{INNER}" fill="{inner}" opacity="{inner_op}" transform="translate(-3 -2.5)"/>'
            f'<g clip-path="url(#c{uid})">{v}</g></g>')

def lin(i, a, b, x2=0, y2=1, mid=None):
    m = f'<stop offset=".5" stop-color="{mid}"/>' if mid else ''
    return f'<linearGradient id="{i}" x1="0" y1="0" x2="{x2}" y2="{y2}"><stop offset="0" stop-color="{a}"/>{m}<stop offset="1" stop-color="{b}"/></linearGradient>'

def rad(i, a, b, cx=.3, cy=.22, r=1.05, mid=None):
    m = f'<stop offset=".55" stop-color="{mid}"/>' if mid else ''
    return f'<radialGradient id="{i}" cx="{cx}" cy="{cy}" r="{r}"><stop offset="0" stop-color="{a}"/>{m}<stop offset="1" stop-color="{b}"/></radialGradient>'

def svg(defs, bg, body):
    return f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 1024 1024" width="1024" height="1024"><defs>{defs}</defs><rect width="1024" height="1024" fill="{bg}"/>{body}</svg>'

# Each option: (key, name, note, light-svg, dark-svg). Dark = iOS dark-mode icon (dark ground, leaf lit).
O = []
# 0 · current, for reference (byte-identical colours to the shipped AppIcon / coin-forest.svg)
O.append(('current', 'Shipped today', 'Gradient exists but spans #5A7264→#3F5147: ~8% lightness, reads flat. Slate-green, not a moss value.',
    svg(lin('b0', '#5A7264', '#3F5147'), 'url(#b0)', leaf('0', '#B4C795', '#93AF6E', .6, '#2B2822', '#E9E4D6')),
    svg(lin('b0d', '#2A2E2B', '#1C1F1D'), 'url(#b0d)', leaf('0d', '#B4C795', '#93AF6E', .6, '#2B2822', '#E9E4D6'))))
# A · Moss dusk: vertical, Leaf in Shade at the top falling to deep moss and below
O.append(('a-moss-dusk', 'A · Moss dusk', 'Vertical: Leaf in Shade #7A8B57 → deep moss #45522F → #2C3620. Same leaf. The safest step: the shipped icon, made moss and given real range.',
    svg(lin('bA', '#7A8B57', '#2C3620', mid='#45522F'), 'url(#bA)', leaf('A', '#C3D3A0', '#93AF6E', .6, '#2B2822', '#EFE7D7')),
    svg(lin('bAd', '#323A26', '#1A1E15'), 'url(#bAd)', leaf('Ad', '#B7C792', '#8FA868', .6, '#1E211A', '#E7DCC8'))))
# B · Canopy light: radial light from top-left, leaf with its own top-lit gradient
O.append(('b-canopy-light', 'B · Canopy light', 'Radial: sunlight from the top-left (#8C9C62) through moss #45522F to #232B19 corners; the leaf is top-lit pale moss #D8EAB0 → #93AF6E. Most "app-store" of the four.',
    svg(rad('bB', '#8C9C62', '#232B19', mid='#45522F') + lin('lB', '#D8EAB0', '#93AF6E'), 'url(#bB)', leaf('B', 'url(#lB)', '#7E9A5B', .45, '#2B2822', '#F2ECDD')),
    svg(rad('bBd', '#3E4A2C', '#15190F', mid='#252C1B') + lin('lBd', '#CFE0A6', '#8AA563'), 'url(#bBd)', leaf('Bd', 'url(#lBd)', '#6E8A4E', .45, '#1E211A', '#E7DCC8'))))
# C · Plaster leaf: inverted, a cream leaf on a diagonal moss ground
O.append(('c-plaster-leaf', 'C · Plaster leaf', 'Diagonal: Leaf in Shade #7A8B57 top-left → #2B3320 bottom-right; the leaf flips to Warm Plaster #F2ECDD → #E7DCC8. Highest contrast, so it holds best at 29 px, and ties to the dark-mode hero card.',
    svg(lin('bC', '#7A8B57', '#2B3320', x2=1, y2=1) + lin('lC', '#FBF7EF', '#E1D4BB'), 'url(#bC)', leaf('C', 'url(#lC)', '#D8CCB5', .55, '#45522F', '#F2ECDD', outline_op=.12, vein_op=(.45, .3))),
    svg(lin('bCd', '#343C29', '#171A13', x2=1, y2=1) + lin('lCd', '#F2ECDD', '#D8CCB5'), 'url(#bCd)', leaf('Cd', 'url(#lCd)', '#C9BCA3', .55, '#45522F', '#E7DCC8', outline_op=.12, vein_op=(.45, .3)))))
# D · Forest floor: two-stop moss with a lit band behind the leaf (a glow, no blur filter)
O.append(('d-forest-glow', 'D · Forest glow', 'Deep moss #45522F → #26301B, plus a soft pale-moss glow (radial, 0→35% alpha) behind the leaf. Moodiest; the leaf sits in light. Glow is a gradient, not a blur, so it ports to an Android vector.',
    svg(lin('bD', '#4F5D36', '#222A18') + rad('gD', '#C9DA9E', '#C9DA9E', cx=.5, cy=.55, r=.42).replace('stop-color="#C9DA9E"/></radialGradient>', 'stop-color="#C9DA9E" stop-opacity="0"/></radialGradient>').replace('<stop offset="0" stop-color="#C9DA9E"/>', '<stop offset="0" stop-color="#C9DA9E" stop-opacity=".38"/>'),
        'url(#bD)', '<rect width="1024" height="1024" fill="url(#gD)"/>' + leaf('D', '#C3D3A0', '#93AF6E', .6, '#2B2822', '#EFE7D7')),
    svg(lin('bDd', '#2A3220', '#12150E') + rad('gDd', '#B7C792', '#B7C792', cx=.5, cy=.55, r=.42).replace('stop-color="#B7C792"/></radialGradient>', 'stop-color="#B7C792" stop-opacity="0"/></radialGradient>').replace('<stop offset="0" stop-color="#B7C792"/>', '<stop offset="0" stop-color="#B7C792" stop-opacity=".22"/>'),
        'url(#bDd)', '<rect width="1024" height="1024" fill="url(#gDd)"/>' + leaf('Dd', '#B7C792', '#8FA868', .6, '#1E211A', '#E7DCC8'))))

# Tinted (iOS: a grayscale image on black, the system applies the tint) and monochrome (Android 13+:
# one-colour silhouette). Same for every option: the gradient is dropped in these modes by design.
TINT = svg('', '#000', leaf('T', '#E6E6E6', '#FFFFFF', .35, '#000000', '#BDBDBD', outline_op=0, vein_op=(.5, .35)))
MONO = '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 1024 1024" width="1024" height="1024">' + leaf('M', '#000', '#000', 0, '#000', '#000', outline_op=0, vein_op=(0, 0)).replace('fill="#000" stroke="#2B2822"', 'fill="#000" stroke="none"') + '</svg>'

for k, n, note, l, d in O:
    open(f'{OUT}/{k}.svg', 'w').write(l)
    open(f'{OUT}/{k}-dark.svg', 'w').write(d)
open(f'{OUT}/tinted.svg', 'w').write(TINT)
open(f'{OUT}/monochrome.svg', 'w').write(MONO)

import json
json.dump([{'k': k, 'n': n, 'note': note} for k, n, note, _, _ in O], open(f'{OUT}/options.json', 'w'), indent=1)
print('ok', len(O))
