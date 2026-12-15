#!/usr/bin/env python3
"""Assemble self-contained journey docs: skeleton + inlined journey.css + body fragment.

Same pattern as the stay-in-control-this-cycle journey: fragments hold ONLY the
body content (what sits inside div.wrap), plus an optional `FOOTER:` line.
"""
import os, sys, re

ROOT = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "../../../.."))
SLUG = "know-when-it-hits-my-number"
J = os.path.join(ROOT, "product/journeys", SLUG)
FRAG = os.path.dirname(os.path.abspath(__file__))
CSS = open(os.path.expanduser("~/.claude/skills/journey/assets/journey.css")).read()

# key -> (out path relative to J, title, nav id)
PAGES = {
    "index":     ("index.html",          "Know when it hits my number · Jade", "index"),
    "frame":     ("01-frame.html",       "01 · Frame — Know when it hits my number · Jade", "frame"),
    "map":       ("02-journey-map.html", "02 · Journey map — Know when it hits my number · Jade", "map"),
    "blueprint": ("03-blueprint.html",   "03 · Service blueprint — Know when it hits my number · Jade", "bp"),
    "buildplan": ("04-build-plan.html",  "04 · Build plan — Know when it hits my number · Jade", "bpl"),
}

NAV = [
    ("index", "index.html",          "Overview"),
    ("frame", "01-frame.html",       "1 · Frame"),
    ("map",   "02-journey-map.html", "2 · Map"),
    ("bp",    "03-blueprint.html",   "3 · Blueprint"),
    ("bpl",   "04-build-plan.html",  "4 · Build plan"),
]


def nav_html(current):
    out = []
    for nid, href, label in NAV:
        cur = ' aria-current="page"' if nid == current else ''
        out.append(f'    <a href="{href}"{cur}>{label}</a>')
    return "\n".join(out)


SKEL = """<!doctype html>
<html lang="en"><head>
<meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
<title>{title}</title>
<style>
{css}
</style>
</head><body>
<header class="top"><div class="top-in">
  <span class="crumb">Jade &middot; know when it hits my number</span>
  <nav>
{nav}
  </nav>
</div></header>
<div class="wrap">
{body}
</div>
<footer>{foot}</footer>
</body></html>
"""


def build(keys=None):
    for key, (rel, title, navid) in PAGES.items():
        if keys and key not in keys:
            continue
        fp = os.path.join(FRAG, key + "-body.html")
        if not os.path.exists(fp):
            print("  skip (no fragment):", key)
            continue
        body = open(fp).read()
        foot = f"product/journeys/{SLUG}/{rel} &middot; /journey skill"
        m = re.search(r'^FOOTER:\s*(.+)$', body, re.M)
        if m:
            foot = m.group(1).strip()
            body = body[:m.start()] + body[m.end():]
        html = SKEL.format(title=title, css=CSS, nav=nav_html(navid), body=body.strip(), foot=foot)
        out = os.path.join(J, rel)
        os.makedirs(os.path.dirname(out), exist_ok=True)
        open(out, "w").write(html)
        print("  wrote", rel, f"({len(html)//1024}KB)")


if __name__ == "__main__":
    build(sys.argv[1:] or None)
