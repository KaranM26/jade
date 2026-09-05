#!/usr/bin/env python3
"""Assemble a journey page: inline the skill CSS into a body fragment, then validate.
usage: build.py <body.html> "<title>" <out.html>"""
import sys, re, pathlib, html.parser

body_p, title, out_p = pathlib.Path(sys.argv[1]), sys.argv[2], pathlib.Path(sys.argv[3])
css = (pathlib.Path.home() / '.claude/skills/journey/assets/journey.css').read_text()
body = body_p.read_text()

for bad in ('<style', '</style'):
    if bad in css:
        sys.exit(f"FATAL: CSS contains the literal {bad!r} — it would break the page")

doc = ('<!doctype html>\n<html lang="en"><head>\n<meta charset="utf-8">'
       '<meta name="viewport" content="width=device-width,initial-scale=1">\n'
       f'<title>{title}</title>\n<style>\n{css}</style>\n</head><body>\n{body}</body></html>\n')
out_p.parent.mkdir(parents=True, exist_ok=True)
out_p.write_text(doc)

fail = []
if doc.count('<style>') != 1 or doc.count('</style>') != 1: fail.append("style element count")
ext = [u for u in re.findall(r'(?:src|href)\s*=\s*"([^"]+)"', doc) if re.match(r'https?:|//|data:', u)]
if ext: fail.append(f"external resources: {ext}")

cssblk = doc.split('<style>')[1].split('</style>')[0]
markup = doc.split('</style>')[1]
defined = set(re.findall(r'\.([a-zA-Z][\w-]*)', cssblk))
used = set()
for m in re.findall(r'class="([^"]+)"', markup): used.update(m.split())
if used - defined: fail.append(f"unstyled classes: {sorted(used-defined)}")

VOID = {'meta','br','img','input','hr','path','rect','circle','line','use','polygon','area','source'}
class P(html.parser.HTMLParser):
    def __init__(s): super().__init__(); s.st=[]; s.err=[]
    def handle_startendtag(s,t,a): pass
    def handle_starttag(s,t,a):
        if t not in VOID: s.st.append(t)
    def handle_endtag(s,t):
        if not s.st or s.st[-1]!=t: s.err.append(f"</{t}> vs open <{s.st[-1] if s.st else '-'}>")
        else: s.st.pop()
p = P(); p.feed(doc)
if p.err: fail.append(f"tag mismatches: {p.err[:5]}")
if p.st: fail.append(f"unclosed: {p.st}")

# every SVG needs an accessible name
for svg in re.findall(r'<svg[^>]*>', markup):
    if 'aria-label' not in svg: fail.append("svg without aria-label")

print(f"{out_p}  {len(doc)//1024} KB  ·  {len(used)} classes")
print("  VALIDATION: " + ("FAILED — " + " | ".join(fail) if fail else "all checks passed ✓"))
sys.exit(1 if fail else 0)
