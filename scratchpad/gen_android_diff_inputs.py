#!/usr/bin/env python3
import os
"""Adversarial stores + ops for the Swift-vs-Kotlin differential. Seeded, so reruns are stable."""
import json,os,random
R=random.Random(20261031)
T='2026-10-16'
def day(n): 
    import datetime as D; return (D.date(2026,10,16)+D.timedelta(days=n)).isoformat()
MERCH=['Billa','BILLA DANKT 1234 WIEN','Spar','SPAR Filiale Graz','Hofer KG','Cafe Central','SUMUP *CAFE','SQ *ROASTERS','PAYPAL *SHOP','Kreditkartenabrechnung Bank Austria','Visa Abrechnung','Milo Anselm Varnholt','Mama','Überweisung an Papa','Wien Energie','Netflix','NETFLIX.COM 4412','Rent 2026','Rentokil','Sister','Bankomat Behebung','','   ','1234','Müller','Mueller','Amazon','AMZN Mktp','Figlmüller','Max Mustermann','Rückzahlung Anna','Dr. Arzt Praxis','Kinderarzt Wien','Tierarzt','Unknown Shop GmbH','Zara Refund','Storno Zara','Gehalt Acme','Salary ACME','Savings Pocket','Darlehen Bank','Zinsen','Interest']
CATS=['groceries','eating_out','other','','shopping','bills','cash','household','kids','uncategorised']
SRC=['bank','import','ocr','manual',None]
def tx(i):
    d={'id':f't{i}','date':day(R.randint(-45,3)),'amount':R.choice([48.10,48.1,12.5,1.005,100,0.01,250,3480.5,19.99,-20,-48.10,-0.5,75]),'category':R.choice(CATS),'merchant':R.choice(MERCH)}
    s=R.choice(SRC)
    if s: d['source']=s
    if R.random()<.15: d['excluded']=R.choice([True,False,None])
    if R.random()<.1: d['currency']=R.choice(['USD','EUR','HUF','XXX'])
    if R.random()<.1: d['kind']=R.choice(['refund','repaid'])
    if R.random()<.15: d['tx_date']=day(R.randint(-45,3))
    if R.random()<.15: d['booked_date']=day(R.randint(-45,3))
    if R.random()<.05: d['external_id']=None
    if R.random()<.06: d['debt_linked']='d1'
    if R.random()<.15: d['receipt_id']=f'g{R.randint(1,3)}'
    if R.random()<.08: d['settled_by']=R.choice(['t1','t2','g1','missing'])
    if R.random()<.5: d['created_at']=day(R.randint(-45,3))+'T10:00:00.000Z'
    return d
def inc(i):
    d={'id':f'i{i}','date':day(R.randint(-45,3)),'amount':R.choice([2600,1200,400,50,1300.5,10]),'label':R.choice(MERCH)}
    if R.random()<.15: d['excluded']=R.choice([True,False])
    if R.random()<.2: d['kind']=R.choice(['income','transfer','debt'])
    if R.random()<.05: d['debt_linked']='d1'
    return d
def store():
    n=R.randint(0,40)
    tid=[tx(i) for i in range(n)]; ins=[inc(i) for i in range(R.randint(0,8))]
    p={'id':'p','income':2600,'invest_goal':R.choice([0,300]),'cycle_day':R.choice([1,15,28,31]),'currency':R.choice(['EUR','EUR','USD']),'country':R.choice(['AT','DE','FR']),'display_name':R.choice(['Max Mustermann','Joren','  ',''])}
    if R.random()<.6: p['fixed_expenses']=[{'label':R.choice(['Rent','Sister','Netflix','Gym','  ']),'amount':R.choice([780,200,15])} for _ in range(R.randint(0,3))]
    if R.random()<.5: p['merchant_rules']={R.choice(['billa','spar','netflix','unknown shop gmbh']):R.choice(CATS[:6]) for _ in range(R.randint(1,3))}
    if R.random()<.3: p['excluded_merchants']=[R.choice(['netflix','billa','mama'])]
    if R.random()<.3: p['credit_rules']={R.choice(['zinsen','mama','max mustermann']):R.choice(['income','refund','repaid','transfer','debt'])}
    s={'profiles':[p],'transactions':tid,'incomes':ins,'holdings':[{'id':'h','ticker':'VWCE','qty':1.50}],'pantry_items':[]}
    if R.random()<.6: s['debts']=[{'id':'d1','label':'Sister','principal':5800,'balance':R.choice([5800,0,100.5]),'linked_keys':R.sample(['milo anselm varnholt','mama','max mustermann','sister'],R.randint(0,3)),**({'link_repay':R.choice([True,False])} if R.random()<.7 else {}),**({'direction':R.choice(['owe','owed'])} if R.random()<.7 else {})}]
    if R.random()<.2: s['reconcile_declined']=[{'id':'x','receipt_id':'t1','bank_id':'t2'}]
    if R.random()<.2: s['custom_categories']=[{'key':'kids','label':'Kids','keywords':['toys','lego']}]
    return s
out=[]
for k in range(600):
    s=store()
    ids=[t['id'] for t in s['transactions']]; iids=[e['id'] for e in s['incomes']]
    ops={'afterInsert':{}, 'sorting':{}, 'reconcile':{}}
    keys=['billa','spar','netflix','unknown','mama','milo anselm varnholt']
    out.append({'store':s,'today':T,'key':R.choice(keys),'cat':R.choice(['groceries','bills','kids']),
      'pick':R.sample(ids,min(len(ids),R.randint(0,4))),'pickInc':R.sample(iids,min(len(iids),R.randint(0,2))),'kind':R.choice(['income','refund','repaid','transfer','debt']),'on':R.random()<.5})
json.dump(out,open(os.path.expanduser('~/Library/Caches/jade-android/fixtures/diff_inputs.json'),'w'),ensure_ascii=False)
print(len(out))
