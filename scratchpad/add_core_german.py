#!/usr/bin/env python3
"""Adds to core's de.json 'tr' from the iOS catalog: each English with {0}, {1} matched against the catalog key with %@/%lld. Prints what has no German; those stay English."""
import json,re,sys
cat=json.load(open('native/ios/JadeDevice/Jade/Localizable.xcstrings',encoding='utf-8'))['strings']
def shape(s): return re.sub(r'%(?:\d\$)?(?:@|lld)','{}',s)
idx={shape(k):k for k in cat}
p='native/android/core/src/main/resources/jade/de.json'; d=json.load(open(p,encoding='utf-8')); miss=[]
for en in json.load(open(sys.argv[1],encoding='utf-8')):
    k=idx.get(re.sub(r'\{\d\}','{}',en))
    v=cat[k].get('localizations',{}).get('de',{}).get('stringUnit',{}).get('value') if k else None
    if not v: miss.append(en); continue
    i=[0]
    def f(m):
        n=int(m.group(1))-1 if m.group(1) else i[0]; i[0]+=1; return '{%d}'%n
    d['tr'][en]=re.sub(r'%(?:(\d)\$)?(?:@|lld)',f,v)
json.dump(d,open(p,'w',encoding='utf-8'),ensure_ascii=False,indent=0); open(p,'a').write('\n'); print('no German:',miss)
