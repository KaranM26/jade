#!/usr/bin/env python3
"""Adversarial stores for the cycle close and recap. Seeded. Non-object rows and non-array tables are left out: iOS's JadeDB.table reads those as empty (known, in HANDOFF)."""
import json,os,random,datetime as D
R=random.Random(606); T=D.date(2026,10,16)
def day(n): return (T+D.timedelta(days=n)).isoformat()
MERCH=['BILLA DANKT 1234 WIEN','Amazon.de 123','Café Müller GmbH','  \t ','***','SPAR Filiale Graz','Zara','Wiener Linien','PAYPAL *NETFLIX','','Stadt Wien']
CATS=['groceries','eating_out','shopping','other','','subscriptions','cash','my_custom','travel','bills']
def tx():
    out=[]
    n=R.choice([0,2,3,4,5,9,20,60,120])
    fav=R.choice(MERCH)
    for i in range(n):
        x={'id':f't{i}','date':day(-R.randint(0,125)),'amount':R.choice([9.99,12.5,49,120,3.2,799,-15,-40.25,0,0.005,1234.565,round(R.uniform(1,300),2)]),'category':R.choice(CATS),'merchant':fav if R.random()<.45 else R.choice(MERCH)}
        if R.random()<.07: x['excluded']=True
        if R.random()<.15: x['receipt_id']=f'g{R.randint(1,3)}'
        out.append(x)
    return out
def rec(start,bad=None):
    r={'start':start,'end':day(-1),'budget':R.choice([1000,1500.5,0]),'actual':R.choice([900,1600.25,1000]),'verdict':R.choice(['under','over','weird']),'top':[{'category':R.choice(CATS),'amount':R.choice([100,250.5,-3])} for _ in range(R.randint(0,3))]}
    if R.random()<.5: r['closed_at']=R.choice(['2026-01-01T00:00:00Z',None])
    if bad=='quoted': r['budget']='1000'
    if bad=='nostart': del r['start']
    if bad=='topnull': r['top']=None
    if bad=='badtop': r['top']=[{'category':'x','amount':'1'}]
    return r
def store():
    p={'id':'p','income':R.choice([2600,300,0,1500.5,50]),'invest_goal':R.choice([0,300]),'cycle_day':R.choice([1,15,28,31]),'currency':R.choice(['EUR','USD','HUF','GBP','XXX']),'country':'AT'}
    if R.random()<.3: p['fixed_expenses']=[{'label':'Rent','amount':R.choice([700,2000])}]
    if R.random()<.2: p['charts_include_fixed']=True
    if R.random()<.15: p['first_cycle_from']=day(-R.randint(0,100))
    if R.random()<.15: p['payday_learn']=False
    inc=[{'id':f'i{k}','date':day(-R.randint(0,125)),'amount':R.choice([2600,1400,50,12.5]),'label':'Salary'} for k in range(R.randint(0,5))]
    hist=[]
    for _ in range(R.choice([0,0,0,1,2,3,5])):
        hist.append(rec(day(-R.randint(0,200)),R.choice([None,None,None,None,'quoted','nostart','topnull','badtop'])))
    s={'profiles':[p] if R.random()>.03 else [],'transactions':tx(),'incomes':inc}
    if R.random()>.1: s['cycle_history']=hist
    if R.random()<.1: s['recap_checkin']=[{'cycle':day(-30),'text':'x'}]
    if R.random()<.2: s['mood_log']=[{'cycle':day(-30*k),'mood':R.choice([1,5,'3']),'at':day(-1)} for k in range(R.choice([1,30]))]
    if R.random()<.15: s['cycle_extras']=[{'id':'e','start':day(-40),'amount':200,'status':'added'}]
    return s
cases=[{'store':store(),'today':day(R.choice([0,0,0,-1,1,15,-16])),'seen':None} for _ in range(500)]
for c in cases:
    if R.random()<.15 and c['store'].get('cycle_history'): c['seen']=R.choice(c['store']['cycle_history']).get('start')
R2=os.path.expanduser('~/Library/Caches/jade-android/fixtures/recap_inputs.json')
json.dump(cases,open(R2,'w'),ensure_ascii=False); print(len(cases),'recap stores')
