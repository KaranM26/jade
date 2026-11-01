#!/usr/bin/env python3
"""Adversarial stores for the money and invest modules. Seeded."""
import json,os,random,datetime as D
R=random.Random(4242); T=D.date(2026,10,16)
def day(n): return (T+D.timedelta(days=n)).isoformat()
SUBS=['Amazon.de 123','AMZN Mktp','PAYPAL *AMAZON','Stadt Wien','Café Müller GmbH Wien','Shop (32906.00 INR)','Sparkasse','SPAR Filiale Graz','Wiener Linien','Hofer Thomas','   ','Netflix','NETFLIX.COM 4412','Spotify #123','Gym *Club','Adobe','Disney+','Billa','Bäckerei','Rent 2026','Rentokil','Sister','A very long merchant name that runs past twenty eight units','Bankomat']
def store():
    tx=[];i=0
    for m in R.sample(SUBS,R.randint(0,6)):
        pattern=R.choice(['monthly','twice','quarterly','annual','weekly','erratic','rise','single','double'])
        amt=R.choice([9.99,12.5,49,120,3.2,799]); n=R.randint(1,8); d=-R.randint(0,40)
        for k in range(n):
            gap={'monthly':30,'twice':15,'quarterly':91,'annual':365,'weekly':7,'erratic':R.randint(1,60),'rise':30,'single':0,'double':30}[pattern]
            a=amt
            if pattern=='erratic': a=amt*R.uniform(.5,2)
            if pattern=='rise' and k>=n//2+1: a=amt*R.choice([1.1,1.3,1.59,1.7])
            x={'id':f't{i}','date':day(d-gap*k),'amount':round(a,2),'category':R.choice(['subscriptions','other','groceries','cash','eating_out']),'merchant':m}; i+=1
            if R.random()<.08: x['excluded']=True
            if R.random()<.05: x['debt_linked']='d'
            if R.random()<.06: x['receipt_id']=f'g{R.randint(1,2)}'
            tx.append(x)
            if pattern=='double' and R.random()<.4: tx.append({**x,'id':f't{i}','date':day(d-gap*k+R.randint(1,5))}); i+=1
    p={'id':'p','income':R.choice([2600,0,1500.5]),'invest_goal':R.choice([0,300]),'cycle_day':R.choice([1,15,28,31]),'currency':R.choice(['EUR','USD','HUF','GBP']),'country':'AT'}
    if R.random()<.5: p['savings_extra']=R.choice([1500,'250.5','',None,0])
    if R.random()<.5: p['fixed_expenses']=[{'label':'Rent','amount':700}]
    if R.random()<.2: p['user_id']='u'
    up=[{'id':f'u{k}','kind':R.choice(['in','out','weird']),'label':R.choice(['Netflix','Rent','Rent 2026','Zadar','']),'amount':R.choice([9.99,12.5,700,'250','',None,1200]),'date':day(R.randint(-5,25)),'note':R.choice(['','x'])} for k in range(R.randint(0,5))]
    pan=[{'id':f'p{k}','name':R.choice(['Milk','Bio Milch 1L','Eggs','Xy','Coffee beans']),'emoji':R.choice(['','🥛',None]),'price':R.choice([1.39,'2.20',0,None]),'freq_days':R.choice([5,'14',0,None,30,200]),'last_bought':R.choice([day(-R.randint(0,40)),'','bad']),**({'bought_log':sorted({day(-R.randint(0,90)) for _ in range(R.randint(0,14))})} if R.random()<.6 else {})} for k in range(R.randint(0,5))]
    hold=[{'id':f'h{k}','symbol':R.choice(['VWCE','VWCE.DE','AAPL','NOVO-B.CO','BP.L','SHOP.TO','X.ZZ','ARS.BA','aapl']),'name':'N','qty':R.choice([12,'1.5',0,None]),'buy_price':R.choice([105.2,'180',0]),'current_price':R.choice([118.4,212.5,0,'9']),**({'currency':R.choice(['EUR','USD','GBP','ARS','XXX','eur'])} if R.random()<.8 else {}),**({'currency_src':'listing'} if R.random()<.5 else {}),**({'buy_date':R.choice([day(-400),day(-40),day(3),'bad',''])} if R.random()<.6 else {}),'buy_date_confirmed':R.choice([True,False,'yes',1,0,None]),**({'created_at':day(-R.randint(1,900))+'T00:00:00.000Z'} if R.random()<.6 else {})} for k in range(R.randint(0,4))]
    banks=[{'id':f'b{k}','account_uid':f'a{k}','bank_name':R.choice(['Erste','Revolut',None]),'iban_masked':'··1','account_type':R.choice(['CARD','CACC']),**({'balance':R.choice([3920.55,-240.1,'12',None]),'balance_at':R.choice([day(-1)+'T10:00:00.000Z',day(-3)+'T10:00:00Z',None]),'balance_type':'CLBD'} if R.random()<.7 else {}),'balance_adj':R.choice([0,100,'50',None]),'balance_all':R.choice([[],[{'type':'CLBD','amount':5,'cl':True}]])} for k in range(R.randint(0,3))]
    return {'profiles':[p],'transactions':tx,'incomes':[{'id':f'i{k}','date':day(-R.randint(0,70)),'amount':R.choice([2600,50,12.5]),'label':R.choice(['Salary','Amazon Refund','','Stadt Wien'])} for k in range(R.randint(0,4))],'upcoming':up,'pantry_items':pan,'holdings':hold,'bank_connections':banks,
            'watchlist':[{'id':'w1','symbol':'NVDA','name':'n','note':'x','created_at':'2026-01-01'}] if R.random()<.5 else [],
            'subscription_overrides':[{'id':'o','merchant_key':R.choice(['netflix.com','billa','bankomat']),'status':R.choice(['excluded','included'])}] if R.random()<.3 else [],
            'price_targets':[{'id':'pt','symbol':R.choice(['AAPL','NVDA','ZZZ']),'fired_at':R.choice([None,'','2026-01-01'])}] if R.random()<.5 else []}
out=[]
for k in range(400):
    s=store(); out.append({'store':s,'today':T.isoformat(),'amount':R.choice([5,50,400,5000]),'receipt':R.choice(['MILK 1,39\nEGGS 3.49','Bio Milch 2,10\nX','', 'coffee beans 8.99 extra 123,456']),'proj':[R.choice([0,1000,-50.5]),R.choice([0,100,-5]),R.choice([0,5,25,-9,7.3]),R.choice([0,1,10,99])]})
# exact boundaries: band gaps, the 12% creep and spread, the 60% rise cap, 5-day events, 20-day twice-monthly gaps, active windows
def bstore(rows):
    return {'profiles':[{'id':'p','income':2600,'invest_goal':0,'cycle_day':1,'currency':'EUR'}],'transactions':[{'id':f't{i}','date':day(d),'amount':a,'category':c,'merchant':'Acme'} for i,(d,a,c) in enumerate(rows)],'incomes':[]}
cases=[]
for g in (5,6,10,11,20,21,45,46,135,136,400,401):
    for cat in('subscriptions','other'):
        cases.append([(-g*k,10.0,cat) for k in range(4)])
for f in (1.11,1.12,1.1201,1.13,1.59,1.6,1.61):
    for cat in('subscriptions','other'):
        cases.append([(-90,10.0,cat),(-60,10.0,cat),(-30,10.0*f,cat),(0,10.0*f,cat)])
        cases.append([(-30,10.0,cat),(0,10.0*f,cat)])
for since in (45,52,53,54,55,144,145,144+7,559,560):
    cases.append([(-since-30,9.99,'subscriptions'),(-since,9.99,'subscriptions')])
for r in cases: out.append({'store':bstore(r),'today':T.isoformat(),'amount':50,'receipt':'','proj':[0,100,5,10]})
json.dump(out,open(os.path.expanduser('~/Library/Caches/jade-android/fixtures/module_inputs.json'),'w'),ensure_ascii=False); print(len(out))
