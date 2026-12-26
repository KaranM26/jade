#!/usr/bin/env python3
"""Assemble self-contained journey docs: skeleton + inlined journey.css + body fragment.

Fragments live in scratchpad/frag/<key>.html and hold ONLY the body content
(everything between <div class="wrap"> and </div>, plus a footer line).
"""
import os, sys, re

ROOT = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "../../../.."))
J = os.path.join(ROOT, "product/journeys/stay-in-control-this-cycle")
FRAG = os.path.join(os.path.dirname(os.path.abspath(__file__)))
CSS = open(os.path.expanduser("~/.claude/skills/journey/assets/journey.css")).read()

# key -> (out path relative to J, title, nav id)
PAGES = {
    "index":     ("index.html",           "Stay in control this cycle · Jade", "index"),
    "map":       ("02-journey-map.html",  "02 · Journey map — Stay in control this cycle · Jade", "map"),
    "blueprint": ("03-blueprint.html",    "03 · Service blueprint — Stay in control this cycle · Jade", "bp"),
    "buildplan": ("04-build-plan.html",   "04 · Build plan — Stay in control this cycle · Jade", "bpl"),
    "flows":     ("flows/index.html",     "Flow deep dives — Jade", "flows"),
}
FLOWS = [
    ("f01", "flows/01-onboarding.html",       "Flow 01 · Onboarding — Jade"),
    ("f02", "flows/02-connect-data.html",     "Flow 02 · Get the money in — Jade"),
    ("f03", "flows/03-verdict.html",          "Flow 03 · The verdict — Jade"),
    ("f04", "flows/04-trust-and-correct.html","Flow 04 · Trust and correct — Jade"),
    ("f05", "flows/05-ask-jade.html",         "Flow 05 · Ask Jade — Jade"),
    ("f06", "flows/06-cycle-close.html",      "Flow 06 · Cycle close and recap — Jade"),
    ("f07", "flows/07-lapse-return.html",     "Flow 07 · Lapse and return — Jade"),
    ("f08", "flows/08-invest.html",           "Flow 08 · Invest — Jade"),
    ("f09", "flows/09-paywall.html",          "Flow 09 · Paywall — Jade"),
    ("f10", "flows/10-identity.html",         "Flow 10 · Identity: theme, language, settings — Jade"),
    ("f11", "flows/11-adjacent.html",         "Flow 11 · Adjacent modules — Jade"),
    ("f12", "flows/12-receipt-lines.html",   "Flow 12 · Receipt lines — Jade"),
    ("f13", "flows/13-delete-account.html",  "Flow 13 · Delete account — Jade"),
    ("f14", "flows/14-ai-consent.html",      "Flow 14 · AI consent — Jade"),
    ("f15", "flows/15-money-model.html",     "Flow 15 · The money model — Jade"),
    ("f16", "flows/16-shorter-setup-and-history.html", "Flow 16 · Shorter setup, calmer History — Jade"),
]
for k, path, title in FLOWS:
    PAGES[k] = (path, title, k)

NAV = [
    ("index",  "index.html",                            "Overview"),
    ("frame",  "01-frame.html",                          "1 · Frame"),
    ("map",    "02-journey-map.html",                    "2 · Map"),
    ("res",    "../../research/mobbin-patterns.html",     "Patterns"),
    ("bp",     "03-blueprint.html",                       "3 · Blueprint"),
    ("bpl",    "04-build-plan.html",                      "4 · Build plan"),
    ("flows",  "flows/index.html",                        "Flows"),
]


def nav_html(current, depth):
    out = []
    for nid, href, label in NAV:
        if depth == 1:
            if href.startswith("../../"):
                href = "../" + href
            elif href.startswith("flows/"):
                href = href.split("/", 1)[1]
            else:
                href = "../" + href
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
  <span class="crumb">Jade &middot; stay in control this cycle</span>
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
        foot = f"product/journeys/stay-in-control-this-cycle/{rel} &middot; /journey skill"
        m = re.search(r'^FOOTER:\s*(.+)$', body, re.M)
        if m:
            foot = m.group(1).strip()
            body = body[:m.start()] + body[m.end():]
        depth = 1 if rel.startswith("flows/") else 0
        html = SKEL.format(title=title, css=CSS, nav=nav_html(navid, depth), body=body.strip(), foot=foot)
        out = os.path.join(J, rel)
        os.makedirs(os.path.dirname(out), exist_ok=True)
        open(out, "w").write(html)
        print("  wrote", rel, f"({len(html)//1024}KB)")


if __name__ == "__main__":
    build(sys.argv[1:] or None)
