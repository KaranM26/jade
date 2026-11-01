#!/usr/bin/env python3
"""Adversarial input for the import differential. Seeded."""
import json,os,random
R=random.Random(1031)
dates=['2026-10-05','05.10.2026','5.10.26','05/10/2026','5/1/26','05-10-2026','31.02.2026','29.02.2028','2026-13-01','Oct 5, 2026','October 5, 2026','5 Oct 2026','5 October 2026','2026/10/05','oct 5, 2026','05.10.2026 14:22','05.10.2026 14:22:07','05.10.2026, 2:22 PM','2026-10-05T14:22:00Z','Sept 5, 2026','Feb 31, 2026','1.1.1989','1.1.2101','','  ','abc','5.10','10/5/2026 extra','٠٥.١٠.٢٠٢٦','2026-1-5','00.10.2026','05.00.2026','5 Okt 2026','5 Mar 2026','5 MAR 2026','Mar 5,2026','Jan  5, 2026']
amounts=['1.234,56','1,234.56','-23,90','23,90-','(12,40)','−12,40','2.600','2.600,00','1,5','1.5','1,500','1.500','1,50','12','-0','0,00','€ 12,50','EUR 12.50','12,50 EUR',"1'234.50",'1 234,50','1\u00a0234,50','abc','','--5','5-5','(5','5)','+12,5','.5',',5','1.2.3','1,2,3','1.234.567,89','1,234,567.89','١٢','$-5.00','-$5.00','12.345.67','- 5','0.1','100.','1e5']
pii=['Max Mustermann','MUSTERMANN, MAX','mustermann max','Max  Mustermann','Maxine Mustermann','max.mustermann@example.com','AT61 1904 3002 3457 3201','AT611904300234573201','DE89370400440532013000','GB29 NWBK 6016 1331 9268 19','4111 1111 1111 1111','4111-1111-1111-1111','XXXX XXXX XXXX 1234','**** **** **** 1234','abcd efgh ijkl mnop','IBAN: AT61 1904 3002 3457 3201','Kontonummer 12345','Konto-Nr. 12345/678','BIC: GIBAATWWXXX','SWIFT code BKAUATWW','BIC gibaatww','+43 664 1234567','0043 664 1234567','+43 (664) 123-45-67','+43 664 1234567 05.10.2026','+4366412345.67','123456789','12345678901234','123456789.50','1.234.567,89','05.10.2026','Steuernummer: 12-345/6789','Customer ID 998877','Billa 12,50','Überweisung Müller Straße 5','ÄT61 1904 3002 3457 3201','éAT611904300234573201','Tel +49 30 123456','Mandatsreferenz: ABC123','Gläubiger-ID AT12ZZZ00000000001','a@b.c','Sort code 12-34-56','Account no. 12345678']
def line(): return ' '.join(R.sample(pii,R.randint(1,3)))
reds=[{'t':p,'h':'Max Mustermann'} for p in pii]+[{'t':line()+'\n'+line(),'h':R.choice(['Max Mustermann','Max','','O. Brien','Anna-Maria Müller','A B','Max (Test) Mustermann'])} for _ in range(300)]
heads=[['Buchungsdatum','Empfänger','Betrag'],['Date','Description','Amount','Balance'],['Datum','Text','Soll','Haben'],['Started Date','Description','Amount','Currency','State','Fee'],['Date','Merchant','Betrag (USD)'],['Datum','Verwendungszweck','Betrag','S/H'],['Date','Payee','Amount in GBP','Category'],['a','b','c'],['Buchung','Valuta','Partnername','Betrag','Währung','Kategorie']]
def csvfile():
    h=R.choice(heads); d=R.choice([';',',','\t']); rows=[]
    if R.random()<.3: rows.append(['Kontoauszug','Max Mustermann']); rows.append(['Datum','01.10.2026'])
    if R.random()<.85: rows.append(h)
    for _ in range(R.randint(0,14)):
        r=[]
        for c in h:
            l=c.lower()
            if 'dat' in l or l in('buchung','valuta'): r.append(R.choice(dates[:18]))
            elif l in('betrag','amount','soll','haben','balance','fee','c','betrag (usd)','amount in gbp'): r.append(R.choice(amounts[:24]))
            elif l=='s/h': r.append(R.choice(['S','H','Soll','x','']))
            elif l=='state': r.append(R.choice(['COMPLETED','REVERTED','declined','']))
            elif l in('currency','währung'): r.append(R.choice(['EUR','USD','GBP','eur','XX','']))
            elif l in('category','kategorie'): r.append(R.choice(['Lebensmittel','Groceries','eating out','Bargeld','Nope','']))
            else: r.append(R.choice(['Billa','SPAR, Wien','Gehalt Acme','Storno Zara','"Quoted" Shop','Café Müller','Mama','Netflix','','Mc Donald\'s 1040','Line\nBreak','Refund Amazon']))
        rows.append(r)
    def q(c):
        if d in c or '"' in c or '\n' in c or R.random()<.1: return '"'+c.replace('"','""')+'"'
        return c
    nl=R.choice(['\n','\r\n'])
    t=nl.join(d.join(q(c) for c in r) for r in rows)+R.choice(['',nl])
    if R.random()<.05: t='\ufeff'+t
    return t
csvs=[csvfile() for _ in range(300)]
root='native/ios/JadeApp/Tests/JadeCoreTests/'
for f in('credits.csv','umsatzliste.csv'): csvs.append(open(root+f,encoding='utf-8',errors='replace').read())
csvs+=['','\n\n','a','="05.10.2026";Billa;-5','"unterminated;x','x"y;z','a;b\n"c""d";e']
store={'profiles':[{'id':'p','income':2600,'invest_goal':0,'cycle_day':1,'currency':'EUR','country':'AT','display_name':'Max Mustermann'}],
 'transactions':[{'id':'t1','date':'2026-10-05','amount':12.5,'category':'groceries','merchant':'Billa','source':'bank'},{'id':'t2','date':'2026-10-05','amount':5,'category':'other','merchant':'Shop (12.40 GBP)'}],
 'incomes':[{'id':'i1','date':'2026-10-05','amount':2600,'label':'Gehalt Acme'}]}
json.dump({'dates':dates,'amounts':amounts,'redact':reds,'csv':csvs,'store':store},open(os.path.expanduser('~/Library/Caches/jade-android/fixtures/import_inputs.json'),'w'),ensure_ascii=False)
print(len(dates),len(amounts),len(reds),len(csvs))
