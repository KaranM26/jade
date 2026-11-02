#!/usr/bin/env python3
"""Scores the name detectors on lines.json. usage: score.py results.json apple.json lines.json"""
import json,re,sys,collections
R,Ap,L=[json.load(open(p,encoding='utf-8')) for p in sys.argv[1:4]]
tok=lambda s:re.findall(r"[^\W\d_]+",s.casefold())
rows={r['text']:dict(r) for r in R['rows']}
for a in Ap: rows[a['text']]['apple']=a['apple']
print(R['desc']);print({k:R[k] for k in('loadMs','n','medianMs','p95Ms','maxMs','heapMb')})
ds=['list','narrow','model','modelN','apple']
def hit(line,d): return {t for s in rows[line][d] for t in tok(s)}
tot=sum(len(n['must']) for n in L['names'])
for d in ds:
    got=sum(1 for n in L['names'] for m in n['must'] if set(tok(m))<=hit(n['text'],d))
    whole=sum(1 for n in L['names'] if all(set(tok(m))<=hit(n['text'],d) for m in n['must']))
    fp=[c for c in L['clean'] if rows[c][d]]
    print(f"{d:7} name words hidden {got}/{tot}  lines fully hidden {whole}/{len(L['names'])}  clean lines wrongly flagged {len(fp)}/{len(L['clean'])}")
    print('   flagged:',[(c,rows[c][d]) for c in fp])
for d in ds:
    print(d,'missed:',[m for n in L['names'] for m in n['must'] if not set(tok(m))<=hit(n['text'],d)])
print('model output per name line:')
for n in L['names']: print('  ',n['text'],'->',rows[n['text']]['modelN'])
# the differential fixture: names only Apple's tagger found
cnt=collections.Counter();mod=collections.Counter();nar=collections.Counter()
for f in R['fixture']:
    m={t for s in f['model'] for t in tok(s)};w={t for s in f['narrow'] for t in tok(s)}
    for t in f['tagger']:
        cnt[t]+=1
        if set(tok(t))<=m: mod[t]+=1
        if set(tok(t))<=w: nar[t]+=1
print('fixture cases',len(R['fixture']),'tagger-only names',sum(cnt.values()),'model has',sum(mod.values()),'narrow has',sum(nar.values()))
print({k:(mod[k],nar[k],v) for k,v in cnt.most_common(25)})
