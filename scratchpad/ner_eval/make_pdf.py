#!/usr/bin/env python3
"""A synthetic bank statement PDF (no real data) with a fake holder, IBAN and payees. usage: make_pdf.py out.pdf [rows]"""
import sys,random
r=random.Random(7);n=int(sys.argv[2]) if len(sys.argv)>2 else 40
head=["Testbank AG Kontoauszug 10/2026","Kontoinhaber: Karl Beispiel","IBAN: AT61 1904 3002 3457 3201","BIC: GIBAATWWXXX",""]
shops=["BILLA DANKT 1234","SPAR 4711 WIEN","HOFER DANKT","Wiener Linien","Netflix","dm drogerie markt","OMV Tankstelle","Cafe Central","Trafik Mayer","Zalando Payments"]
people=["Miete Anna Huber","Ueberweisung an Zoran Petrovic","Dauerauftrag Familie Yilmaz","Rueckzahlung sean o brien"]
L=head+[]
for i in range(n):
    d=f"{r.randint(1,28):02d}.10.2026"
    m=r.choice(people) if i%7==0 else r.choice(shops)
    L.append(f"{d}  {m}  -{r.randint(3,700)},{r.randint(10,99)}")
L.append("28.10.2026  GEHALT Beispiel GmbH  +2.600,00")
P=[L[i:i+48] for i in range(0,len(L),48)]
objs={};objs[1]="<</Type/Catalog/Pages 2 0 R>>";kids=[];k=4
objs[3]="<</Type/Font/Subtype/Type1/BaseFont/Helvetica>>"
for pg in P:
    c="BT /F1 10 Tf 40 800 Td 14 TL\n"+"\n".join("("+t.replace("\\","").replace("(","").replace(")","")+") Tj T*" for t in pg)+"\nET"
    objs[k]=f"<</Type/Page/Parent 2 0 R/MediaBox[0 0 595 842]/Resources<</Font<</F1 3 0 R>>>>/Contents {k+1} 0 R>>"
    objs[k+1]=f"<</Length {len(c)}>>\nstream\n{c}\nendstream";kids.append(f"{k} 0 R");k+=2
objs[2]=f"<</Type/Pages/Kids[{' '.join(kids)}]/Count {len(kids)}>>"
b="%PDF-1.4\n";off={}
for i in sorted(objs): off[i]=len(b);b+=f"{i} 0 obj\n{objs[i]}\nendobj\n"
x=len(b);b+=f"xref\n0 {len(objs)+1}\n0000000000 65535 f \n"+"".join(f"{off[i]:010d} 00000 n \n" for i in sorted(objs))+f"trailer<</Size {len(objs)+1}/Root 1 0 R>>\nstartxref\n{x}\n%%EOF\n"
open(sys.argv[1],"w",encoding="latin1").write(b)
