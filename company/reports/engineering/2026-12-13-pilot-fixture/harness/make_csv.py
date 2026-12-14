#!/usr/bin/env python3
"""Pilot fixture: one fictional Austrian current account (holder Lena Huber), 2026-08-28 .. 2026-12-12.
Three full pay cycles (payday ~28th) plus the current one to date. Deterministic: same output every run.
Not a byte copy of any bank's export: generic AT-bank columns, German header, ';' and 1.234,56 amounts."""
import sys
from datetime import date, timedelta
CYC = [date(2026,8,28), date(2026,9,28), date(2026,10,28), date(2026,11,27)]  # Nov 28 is a Saturday: paid Friday
rows = []  # (booking date, text, amount)
def add(d, text, amt): rows.append((d, text, amt))
for i, s in enumerate(CYC):
    m = s.month  # salary month label
    sal = 5630.00 if m == 11 else 3180.00        # November: salary incl. Weihnachtsremuneration (14 salaries in AT)
    add(s, f"Lohn/Gehalt {m:02d}/2026 Lena Huber ALPENTECH SOFTWARE GMBH", sal)
    def d(off): return s + timedelta(days=off)
    add(d(1), "Umbuchung auf Sparkonto AT61 2011 1822 3344 5566 Lena Huber", -300.00)
    add(d(4), "Dauerauftrag Miete Top 12 Hausverwaltung Gruber GmbH", -890.00)
    add(d(6), "Spotify AB Stockholm SE P2A1B3C4D5", -11.99)
    add(d(8), "A1 Telekom Austria AG Rechnung 7712093381", -25.90)
    add(d(13), f"Kreditkartenabrechnung Mastercard {((s.month) % 12) or 12:02d}/2026 Karte ****4417", -(412.30, 287.65, 503.10, 198.40)[i])
    add(d(17), "NETFLIX.COM 866-579-7172 NL", -13.99)
    for k, (off, shop, amt) in enumerate([(1,"BILLA DANKT 6113 WIEN 1100 K1 18:02",42.37),(5,"SPAR DANKT 5521 WIEN 1070",18.90),
                                         (9,"HOFER DANKT 0423 WIEN 1100",61.14),(12,"BILLA DANKT 6113 WIEN 1100 K3 09:47",27.80),
                                         (16,"SPAR DANKT 5521 WIEN 1070",33.05),(20,"HOFER DANKT 0423 WIEN 1100",54.66),
                                         (24,"BILLA PLUS DANKT 7740 WIEN 1060",38.21)]):
        add(d(off), shop, -round(amt + i*1.15 - k*0.3, 2))
    add(d(3), "dm drogerie markt DANKT 1128 WIEN", -(19.45 + i*3))
    add(d(10), "Wiener Linien GmbH Monatskarte Online", -51.00)
    add(d(11), "Bargeldbehebung Automat 8821 Wien Mariahilfer Str. 85 Karte 1", -100.00)
    add(d(7), "PayPal Europe S.a.r.l. et Cie S.C.A 1040098345223/PP.8213.PP/. ZALANDO SE, Ihr Einkauf bei ZALANDO SE", -(59.95, 89.90, 44.95, 129.00)[i])
    add(d(15), "AMAZON EU S.A R.L., NIEDERLASSUNG DEUTSCHLAND 305-4417321-88907" + str(12+i) + " AMZN Mktp DE", -(34.99, 21.49, 67.80, 15.99)[i])
    add(d(14), "Pizzeria Riva Wien 1070 Karte 1", -(68.40, 46.20, 72.00, 39.50)[i])
    add(d(19), "Cafe Sperl Wien 1060", -(14.80, 9.60, 22.40, 11.20)[i])
    add(d(21), "OMV 2134 WIEN TANKSTELLE", -(58.20, 0, 61.75, 0)[i]) if i % 2 == 0 else None
# one-offs
add(date(2026,9,16), "Jakob Steiner Pizza Freitag Anteil", 24.00)                                   # friend pays back a share
add(date(2026,10,9), "PayPal Europe S.a.r.l. et Cie S.C.A 1040098345223/PP.8213.PP/. Rueckzahlung ZALANDO SE Retoure", 89.90)  # refund
add(date(2026,10,20), "PRET A MANGER LONDON GB GBP 8,45 Kurs 0,845 Karte 1", -10.00)              # foreign currency (booked in EUR)
add(date(2026,10,21), "TFL TRAVEL CH LONDON GB GBP 16,40 Kurs 0,845 Karte 1", -19.41)
add(date(2026,10,24), "Umbuchung von Sparkonto AT61 2011 1822 3344 5566 Lena Huber", 200.00)      # transfer in from savings
add(date(2026,11,12), "Habenzinsen 01.07.-30.09.2026", 0.84)                                       # interest (income)
rows = [r for r in rows if r and r[2] != 0 and r[0] <= date(2026,12,12)]
rows.sort(key=lambda r: (r[0], r[1]))
def de(x): s = f"{abs(x):,.2f}".replace(",", "X").replace(".", ",").replace("X", "."); return ("-" if x < 0 else "") + s
bal = 2140.55
out = ["Buchungsdatum;Valutadatum;Empfänger/Auftraggeber;Betrag;Währung;Saldo"]
for dt, text, amt in rows:
    bal = round(bal + amt, 2)
    v = dt.strftime("%d.%m.%Y")
    out.append(f'{v};{v};"{text}";{de(amt)};EUR;{de(bal)}')
sys.stdout.write("\r\n".join(out) + "\r\n")
sys.stderr.write(f"{len(rows)} rows, closing balance {bal}\n")
