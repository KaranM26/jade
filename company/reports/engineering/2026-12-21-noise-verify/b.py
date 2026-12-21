import json,re,sys,collections
src=open(sys.argv[1],encoding='utf-8').read()
body=src[src.index('func refineBills'):src.index('/// `refineBills` for a classifier')]
# each `if has([...]) { return "x" }` ; lists may span lines
rules=[]
for m in re.finditer(r'if has\(\[(.*?)\]\)\s*\{\s*return "(\w+)"',body,re.S):
    rules.append(([w for w in re.findall(r'"([^"]*)"',m.group(1))],m.group(2)))
print("rules:",[(len(w),c) for w,c in rules])
def refine(mer):
    l=mer.lower()
    for ws,c in rules:
        if any(w in l for w in ws): return c
    return "bills"
for n in "ABCD":
    p=f"{sys.argv[2]}/corpus_{n}.json"
    L=json.load(open(p,encoding='utf-8'))["lines"]
    ch=collections.Counter(); bad=0
    for x in L:
        r=refine(x["merchant"]) if x["expected"]=="bills" else x["expected"]
        if r!=x["expected"]:
            ch[(x["expected"],r)]+=1
            if x["expected"]!="bills": bad+=1
    print(n,"lines",len(L),"expected=bills",sum(x["expected"]=="bills" for x in L),"changed",sum(ch.values()),dict(ch),"non-bills changed",bad)
