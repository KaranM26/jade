#!/usr/bin/env python3
import os
"""Adversarial mask cases: names beside merchants, umlauts, identifiers, placeholders. Real Swift answers them (AndroidMaskFixtureTests); Kotlin must agree."""
import json,os,random
r=random.Random(23); out=[]
NAMES=['Joren Ostrow','Anna Huber','Anna','Hans Müller','Hans','Müller','Lukas Steiner','MARIA GONZALEZ','Jürgen Weiß','Jurgen Weiss','Eva Maria','Marie-Luise Berger','Mohammed Ali',"O'Brien Sean",'Ana','Li','Sophie Dr. Graf','X','']
MERCH=['BILLA 1234','Hans im Glück','Eva Maria Kiosk','Annahof Café','Spar','Paypal Europe','Müller','Max Mara','Paul Bakery','Überweisung an Hans Müller','Miete Anna Huber','Sarah Wiener GmbH','Martin Bauer KG','Ali Baba','Thomas Philipps']
TXT=['Joren owes Anna 20','anna huber paid','Rent to Hans Müller, 700','Hans im Glück 12,40 with Hans','Eva Maria Kiosk and Eva Maria','IBAN AT61 1904 3002 3457 3201','DE89370400440532013000 from Anna','card 4111-1111-1111-1111','****4821','xxxx xxxx xxxx xxxx','mail hans@example.com','+43 660 1234567','0043660123456','1,234.56 on 2026-10-03','Hauptstraße 12','Mariahilfer Str. 88/4','221 Baker Street','[Person 3] and [You]','[Anna] brackets','Paul sent Sarah money','Thomas Philipps bei Anna-Maria','Jürgen, jurgen, JURGEN','Dr Hans Müller','Maria Gonzalez sent 20','Peter','Sparkasse Peter','Peter Paypal','Müller GmbH','Max Mustermann','Klara im Café','Gabriel Bank','ÉVA Élisabeth','Zoë','Maximilian von Trapp','what did I spend at Billa?','Anna\nHuber','Anna  Huber','Anna Huber-Meier','AnnaHuber','Anna_Huber','Anna1']
for i in range(320):
    k=r.choice
    tx=[{'id':f't{j}','date':'2026-10-03','merchant':k(MERCH),'amount':9,'category':k(['groceries','other']),**({'kind':k(['repaid','debt','transfer'])} if r.random()<.15 else {})} for j in range(r.randint(0,5))]
    inc=[{'id':f'i{j}','date':'2026-10-02','amount':5,'label':k(NAMES),**({'kind':k(['debt','transfer','repaid'])} if r.random()<.6 else {})} for j in range(r.randint(0,3))]
    debts=[{'id':f'd{j}','label':k(NAMES) or 'A','principal':1,'balance':1,**({'linked_keys':[k(NAMES)]} if r.random()<.3 else {})} for j in range(r.randint(0,3))]
    p={'id':'p','income':2600,'invest_goal':0,'cycle_day':1,'merchant_rules':{'billa':'groceries',**({'annahof':'eating_out'} if r.random()<.5 else {})},'fixed_expenses':[{'label':k(['Rent','Rent to Hans Müller','Gym','Miete Anna Huber']),'amount':700}]}
    n=k(NAMES)
    if n: p['display_name']=n
    out.append({'store':{'profiles':[p],'transactions':tx,'incomes':inc,'debts':debts},'extra':r.sample(TXT,r.randint(0,2)),'senders':r.sample(NAMES+['Paypal Europe','Sarah Wiener GmbH'],r.randint(0,2)),'texts':r.sample(TXT,6)+r.sample(MERCH,2)})
R=os.path.expanduser('~/Library/Caches/jade-android/fixtures'); os.makedirs(R,exist_ok=True)
json.dump(out,open(R+'/mask_inputs.json','w',encoding='utf-8'),ensure_ascii=False); print(len(out))
