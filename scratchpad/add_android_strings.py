#!/usr/bin/env python3
"""Adds strings to values and values-de. arg: JSON file of {name: english} or {name: [english, catalog key]}. German only ever from the iOS catalog; a string with no match stays English and is listed."""
import json,re,sys,html
cat=json.load(open('native/ios/JadeDevice/Jade/Localizable.xcstrings',encoding='utf-8'))['strings']
def norm(s): return re.sub(r'\s+',' ',s.replace('’',"'")).strip().lower()
idx={norm(k):k for k in cat}
def esc(s): return html.escape(s,quote=False).replace("'","\\'").replace('"','\\"').replace('@','\\@') if False else s.replace('&','&amp;').replace('<','&lt;').replace("'","\\'").replace('"','\\"')
def to_android(de,en):
    types=re.findall(r'%\d\$([sd])',en) or None
    i=[0]
    def f(m):
        n=int(m.group(1)) if m.group(1) else i[0]+1; i[0]+=1
        return '%%%d$%s'%(n,'d' if m.group(2)=='lld' else 's')
    return re.sub(r'%(?:(\d)\$)?(@|lld)',f,de)
spec=json.load(open(sys.argv[1],encoding='utf-8')); out={}; missing=[]
for name,v in spec.items():
    en,key=(v+[None])[:2] if isinstance(v,list) else (v,None)
    k=idx.get(norm(key or re.sub(r'%\d\$d','%lld',re.sub(r'%\d\$s','%@',en))))
    de=cat[k].get('localizations',{}).get('de',{}).get('stringUnit',{}).get('value') if k else None
    if de: de=to_android(de,en)
    else: missing.append(name); de=en
    out[name]=(en,de)
for f,i in (('values',0),('values-de',1)):
    q=f'native/android/app/src/main/res/{f}/strings.xml'; s=open(q,encoding='utf-8').read()
    add=''.join(f'    <string name="{n}">{esc(v[i])}</string>\n' for n,v in out.items() if f'name="{n}"' not in s)
    open(q,'w',encoding='utf-8').write(s.replace('</resources>',add+'</resources>'))
print('added',len(out),'no German in the catalog:',missing)
