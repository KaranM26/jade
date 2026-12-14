# python3 -I a11ydump.py <uiautomator xml> : one line per clickable/checkable/labelled node: class, text/desc, state, size in dp (2.625x)
import sys,re,xml.etree.ElementTree as ET
for n in ET.parse(sys.argv[1]).iter('node'):
    a=n.attrib; t=a.get('text',''); d=a.get('content-desc','')
    if not (a.get('clickable')=='true' or a.get('checkable')=='true' or t or d): continue
    x0,y0,x1,y1=map(int,re.findall(r'\d+',a['bounds'])); w,h=(x1-x0)/2.625,(y1-y0)/2.625
    st=' '.join(k for k in ('clickable','checkable','checked','selected') if a.get(k)=='true')
    print(f"{a['class'].split('.')[-1]:14s} {w:5.0f}x{h:<4.0f}dp {st:28s} text={t[:40]!r} desc={d[:60]!r}")
