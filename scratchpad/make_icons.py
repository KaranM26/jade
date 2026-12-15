import os
"""Generate one app icon per palette.

The mark is the same jade leaf the app uses as its brandmark (ICONS.leaf in
app.html), set on the palette's own deep accent with the cream leaf body and a
gold midrib - i.e. the existing icon's composition, re-tinted five ways.

Rendered through the headless browser rather than a raster library so the
geometry comes from the very same SVG path the app ships.
"""
import json, pathlib, base64
from playwright.sync_api import sync_playwright

ROOT = pathlib.Path(os.path.expanduser("~/Documents/Finance/finly-cloud"))

# deep / mid accent per palette, taken from the light-mode --forest / --forest-2
# Jade first: it is the default palette, so it is also the DEFAULT app icon.
PALETTES = [
    ("Jade",   "#22322A", "#3F5147", "#5A7264"),
    # v3 (2026-08-05). Amber and Ember are black-accent palettes, so their icon
    # takes the COLOUR BLOCK (the hero) rather than --forest, which is near-black
    # — otherwise both icons are a black tile with a black tree on it.
    ("Amber",  "#6E4E00", "#946800", "#C28A00"),
    ("Dusk",   "#12457F", "#2171CC", "#5597E9"),
    ("Rouge",  "#8A2F32", "#C24549", "#E37372"),
    ("Orchid", "#553380", "#865BC4", "#A682E1"),
]
# The jade tree, filled. Same construction as the in-app brandmark (ICONS.tree):
# three round canopy clusters on a straight trunk in a footed pot. Filled rather
# than stroked because a 1.5px stroke scaled to 1024 is either hairline or clumsy.
TREE = """
  <circle cx="12" cy="6.2" r="3.4" fill="{cream}"/>
  <circle cx="6.5" cy="10" r="2.9" fill="{cream}"/>
  <circle cx="17.5" cy="10" r="2.9" fill="{cream}"/>
  <rect x="11.05" y="8.6" width="1.9" height="9.2" rx=".85" fill="{gold}"/>
  <path d="M8.4 17.5h7.2l-1.1 3.9H9.5z" fill="{cream}"/>
"""
CREAM, GOLD = "#F4F1E6", "#C8992F"

def page_html(deep, mid, light):
    # 1024 canvas; the leaf occupies the central ~62% the way the current icon does
    return f"""<div style="margin:0;width:1024px;height:1024px">
<svg width="1024" height="1024" viewBox="0 0 1024 1024" xmlns="http://www.w3.org/2000/svg">
  <defs>
    <linearGradient id="bg" x1="0" y1="0" x2="0" y2="1">
      <stop offset="0" stop-color="{mid}"/><stop offset="1" stop-color="{deep}"/>
    </linearGradient>
    <radialGradient id="sheen" cx="28%" cy="18%" r="78%">
      <stop offset="0" stop-color="{light}" stop-opacity=".55"/>
      <stop offset="1" stop-color="{light}" stop-opacity="0"/>
    </radialGradient>
  </defs>
  <rect width="1024" height="1024" fill="url(#bg)"/>
  <rect width="1024" height="1024" fill="url(#sheen)"/>
  <g transform="translate(512 512) scale(30) translate(-12 -13.2)">
    {TREE.format(cream=CREAM, gold=GOLD)}
  </g>
</svg></div>"""

CONTENTS = {"images": [{"filename": "icon.png", "idiom": "universal",
                        "platform": "ios", "size": "1024x1024"}],
            "info": {"author": "xcode", "version": 1}}

def main():
    xc = ROOT / "ios/App/App/Assets.xcassets"
    web = ROOT / "web/icons"
    made = []
    with sync_playwright() as p:
        b = p.chromium.launch()
        pg = b.new_page(viewport={"width": 1024, "height": 1024})
        for name, deep, mid, light in PALETTES:
            pg.set_content(page_html(deep, mid, light))
            png = pg.screenshot(clip={"x": 0, "y": 0, "width": 1024, "height": 1024},
                                omit_background=True)
            d = xc / f"AppIcon-{name}.appiconset"
            d.mkdir(parents=True, exist_ok=True)
            (d / "icon.png").write_bytes(png)
            (d / "Contents.json").write_text(json.dumps(CONTENTS, indent=2))
            (web / f"icon-palette-{name.lower()}.png").write_bytes(png)
            made.append(name)
        # the primary AppIcon is the default palette's icon, i.e. Jade
        pg.set_content(page_html(*PALETTES[0][1:]))
        png = pg.screenshot(clip={"x": 0, "y": 0, "width": 1024, "height": 1024})
        (xc / "AppIcon.appiconset/AppIcon-512@2x.png").write_bytes(png)
        for sz in (180, 192, 512):
            pg.set_viewport_size({"width": sz, "height": sz})
            pg.set_content(page_html(*PALETTES[0][1:]).replace('width="1024" height="1024" viewBox',
                                                               f'width="{sz}" height="{sz}" viewBox')
                                                      .replace("width:1024px;height:1024px",
                                                               f"width:{sz}px;height:{sz}px"))
            (web / f"icon-{sz}.png").write_bytes(
                pg.screenshot(clip={"x": 0, "y": 0, "width": sz, "height": sz}))
        b.close()
    print("generated:", made, "+ default AppIcon + web icons 180/192/512")

main()
