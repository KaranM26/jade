#!/usr/bin/env python3
"""Adversarial treat stores, weighted to every boundary of the gate. Real Swift answers them (AndroidTreatFixtureTests); Kotlin must agree."""
import json,os,random
r=random.Random(11); out=[]
CUR=['EUR','EUR','EUR','USD','GBP','HUF','JPY','INR','CHF',None,'']
CATS=['eating_out','groceries','shopping','travel','fitness','gaming','gifting','subscriptions','other']
NAMES=['Billa','BILLA','billa ','Pizza Mari','Gelateria Romano','Café Zentral','  ','','👨‍👩‍👧‍👦 Family Shop','x'*70,'é'*65,'Ünder','ß Shop','Spar','Hofer','dm','Lidl','Mpreis','Merkur','Penny','Ikea','Thalia','OMV','Hervis','Zara','Müller']
for i in range(420):
    inc=r.choice([0,100,400,1000,1500,2600,9000]); fixed=r.choice([0,0,300,800,2000]); inv=r.choice([0,0,100,300])
    cd=r.choice([1,1,5,15,28]); day=r.choice([5,6,7,8,9,10,14,15,16,20,25,28])
    today=f'2026-10-{day:02d}'
    p={'id':'p','income':inc,'invest_goal':inv,'cycle_day':cd,'fixed_expenses':[{'label':'Rent','amount':fixed}] if fixed else []}
    c=r.choice(CUR)
    if c is not None: p['currency']=c
    if r.random()<.2: p['charts_include_fixed']=True
    if r.random()<.1: p['first_cycle_from']=f'2026-10-{r.randint(1,day):02d}'
    tx=[]
    for j in range(r.choice([0,1,3,14,15,16,17,30])):
        tx.append({'id':f't{j}','date':f'2026-10-{r.randint(1,day):02d}','amount':r.choice([1,4.5,9,10,14.99,15,15.01,40,-9]),'merchant':r.choice(NAMES)+(str(j) if r.random()<.7 else ''),'category':r.choice(CATS),'excluded':r.random()<.08})
    debts=[]
    if r.random()<.3:
        b=r.choice([0,50,100,300,900,3000]); debts.append({'id':'d','label':'A','principal':b,'balance':b,'direction':r.choice(['owe','owed'])})
    rec=None
    if r.random()<.5:
        base=__import__('datetime').datetime(2026,10,day,12,tzinfo=__import__('datetime').timezone.utc).timestamp()*1000
        gap=r.choice([0,86400e3,5*86400e3,5*86400e3+1,6*86400e3,6*86400e3,6.5*86400e3,7*86400e3-1,7*86400e3,7*86400e3+1,20*86400e3])
        rec={'ts':base-gap,'cycle_start':r.choice(['2026-09-01','2026-10-01','2026-10-05']),'category':r.choice(CATS+['']),'cap':r.choice([0,5,10,2.5]),'tagged':r.choice([None,None,'t1'])}
    out.append({'store':{'profiles':[p],'transactions':tx,'incomes':[{'id':'i','date':f'2026-10-01','amount':inc}] if inc else [],'debts':debts},'today':today,'rec':rec})
R=os.path.expanduser('~/Library/Caches/jade-android/fixtures'); os.makedirs(R,exist_ok=True)
json.dump(out,open(R+'/treat_inputs.json','w',encoding='utf-8'),ensure_ascii=False); print(len(out))
