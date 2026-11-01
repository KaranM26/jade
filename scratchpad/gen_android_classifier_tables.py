#!/usr/bin/env python3
"""Lifts the classifier's literal tables out of Classifier.swift into the Android resource, so no keyword is retyped.
A resource, not Kotlin literals: 1,400 strings in one initialiser overruns the JVM's 64 KB method limit.
Run from the repo root. --check fails if the checked-in file is stale."""
import json,re,sys
src=open('native/ios/JadeApp/Sources/JadeCore/Classifier.swift',encoding='utf-8').read()
def literal(name):
    m=re.search(r'static let '+name+r'\b[^=]*=\s*\[',src); assert m,name
    i=m.end()-1
    def val(i):
        while True:
            c=src[i]
            if c.isspace() or c==',': i+=1
            elif src.startswith('//',i): i=src.index('\n',i)
            else: break
        c=src[i]
        if c=='"':
            j=i+1; out=''
            while src[j]!='"':
                if src[j]=='\\': out+={'"':'"','\\':'\\','n':'\n'}[src[j+1]]; j+=2
                else: out+=src[j]; j+=1
            return out,j+1
        assert c in '[(',(name,src[i:i+40])
        close=']' if c=='[' else ')'; i+=1; items=[]
        while True:
            while src[i].isspace() or src[i]==',': i+=1
            if src.startswith('//',i): i=src.index('\n',i); continue
            if src[i]==close: return items,i+1
            v,i=val(i); items.append(v)
    return val(i)[0]
out={n:literal(n) for n in ['keywordMap','localMap','compoundModifiers','compoundHeads','mccMap']}
text=json.dumps(out,ensure_ascii=False,indent=0)+'\n'
p='native/android/core/src/main/resources/jade/classifier_tables.json'
if '--check' in sys.argv:
    sys.exit(0 if open(p,encoding='utf-8').read()==text else 'classifier_tables.json is stale: rerun scratchpad/gen_android_classifier_tables.py')
open(p,'w',encoding='utf-8').write(text)
print({k:(len(v),sum(len(e[1]) for e in v)) for k,v in out.items()})
