#!/usr/bin/env python3
"""values-de from the iOS catalog, by exact English match. Nothing is translated here: a string with no match stays English and is listed."""
import json,re,sys,xml.etree.ElementTree as T,html
cat=json.load(open('native/ios/JadeDevice/Jade/Localizable.xcstrings',encoding='utf-8'))['strings']
def norm(s): return re.sub(r'\s+',' ',s.replace('’',"'").replace('…','...').replace('—','-').replace(' - ',' ').lower()).strip()
idx={}
for k,v in cat.items():
    u=v.get('localizations',{}).get('de',{}).get('stringUnit',{}).get('value')
    if u: idx.setdefault(re.sub(r'%(\d\$)?(lld|@)','%',norm(k)),(k,u))
root=T.parse('native/android/app/src/main/res/values/strings.xml').getroot()
def toAnd(de,args):
    # the catalog's %@ / %lld in order, or %1$@ positional → Android's typed positions
    n=[0]
    def sub(m):
        if m.group(1): i=int(m.group(1)[0])
        else: n[0]+=1; i=n[0]
        return f'%{i}${args[i-1]}'
    return re.sub(r'%(\d\$)?(?:lld|@)',sub,de)
out=[];miss=[]
for e in root:
    name=e.get('name')
    if e.tag=='string':
        en=e.text or ''
        if name=='app_name': continue
        en2=en.replace("\\'","'")
        args=[m.group(1) for m in re.finditer(r'%\d\$([sd])',en2)]
        key=re.sub(r'%\d\$[sd]','%',norm(en2)).replace('%%','%')
        h=idx.get(key)
        if h:
            d=toAnd(h[1],args)
            if '%%' in en and '%%' not in d: d=re.sub(r'(?<![\d$s])%(?![\d])','%%',d)
            out.append(f'    <string name="{name}">{html.escape(d,quote=False).replace(chr(39),chr(92)+chr(39))}</string>')
        else: miss.append((name,en2))
    else:
        items=[(i.get('quantity'),i.text) for i in e]
        other=[t for q,t in items if q=='other'][0].replace("\\'","'")
        args=[m.group(1) for m in re.finditer(r'%\d\$([sd])',other)]
        key=re.sub(r'%\d\$[sd]','%',norm(other)); h=idx.get(key)
        if h:
            d=toAnd(h[1],args).replace(chr(39),chr(92)+chr(39))
            # German's singular reuses the number form: only "other" is known from the catalog
            out.append(f'    <plurals name="{name}"><item quantity="one">{html.escape(d,quote=False)}</item><item quantity="other">{html.escape(d,quote=False)}</item></plurals>')
        else: miss.append((name,other))
# NOT from the catalog: Android wording iOS does not have, written by Claude on 2026-10-31, not reviewed by a German speaker.
MANUAL={'hd_total':'%1$s · insgesamt %2$s%3$s','ob_after_save':'nach Fixkosten und einem Sparziel von %1$s%2$s','ob_look_year':'Bei %1$s%2$s pro Zyklus sind das %3$s%4$s, die du im Jahr zurücklegst.','ob_connect_body':'Wähle, wie ich an deine Umsätze komme. Du kannst später jederzeit mehr hinzufügen.','sc_statement_d':'Eine CSV- oder Excel-Datei, gratis, immer','ob_nudge_body':'Ich melde mich in den Momenten, die zählen, ohne dich zuzuspammen.','ch_tap':'Tippe auf einen Balken, um Ausgaben und Einnahmen zu sehen.','ch_ivs_foot':'Hat sich jeder Zyklus selbst getragen? Fixkosten zählen als Ausgaben.','ch_spending':'Ausgaben','ch_income':'Einnahmen','ch_merchant_foot':'Kalendermonate. Überträge und alles als nicht gezählt Markierte bleiben draußen; Rückerstattungen gehen vom Geschäft ab.','ch_all':'Alle zeigen','close':'Schließen','ch_avg_day':'Im Schnitt %1$s pro Tag.','ch_avg_month':'Im Schnitt %1$s pro Monat.','ch_kept':'Du hast in deinen letzten %2$d vollen Zyklen %1$s behalten.','ch_short':'In deinen letzten %2$d vollen Zyklen haben dir %1$s gefehlt.','ch_steady':'%1$s bleibt stabil.','ch_rose':'%1$s ist im letzten Zyklus um %2$s gestiegen.','ch_fell':'%1$s ist im letzten Zyklus um %2$s gefallen.','ch_spent':'Ausgegeben %1$s','ch_received':'Erhalten %1$s','ch_nothing':'Nichts in diesem Zeitraum.','ch_over':'Ausgaben im Zeitverlauf','ch_ivs':'Einnahmen und Ausgaben','ch_compare':'Kategorien vergleichen','ch_merchant':'Nach Händler','ch_week':'Woche','ch_month':'Monat','ch_year':'Jahr','ch_current':'Aktuell','lock_title':'%1$s entsperren','lock_body':'Deine Daten sind auf diesem Gerät verschlüsselt. Bestätige, dass du es bist, um %1$s zu öffnen.','lock_failed':'Das konnte nicht bestätigt werden. Versuch es noch einmal.','lock_toggle':'Sperren, wenn %1$s öffnet','lock_note':'Fragt nach Fingerabdruck oder Displaysperre, wenn %1$s öffnet, und wieder nach fünf Minuten Abwesenheit. Auch eine Änderung hier fragt nach.','lock_unavailable':'Richte dafür eine Displaysperre auf diesem Telefon ein.','import_replace_note': 'Die Daten auf diesem Gerät werden durch den Inhalt dieser Datei ersetzt. Beides wird nicht zusammengeführt.', 'import_passphrase_note': 'Deine Passphrase wird nie gespeichert und verlässt dieses Gerät nie. Sobald die Datei offen ist, versiegelt %1$s die Daten neu, mit einem Schlüssel im Keystore dieses Telefons.', 'err_passphrase': 'Die Datei ließ sich nicht öffnen. Entweder stimmt die Passphrase nicht oder die Datei ist beschädigt. Von hier aus sieht beides gleich aus.', 'err_version': 'Dieses Backup hat Version %d, die diese App noch nicht versteht.', 'err_store_unreadable': 'Die Daten auf diesem Telefon ließen sich nicht öffnen. Es wurde nichts verändert. Ein importiertes Backup ersetzt sie.', 'rows_skipped': '%1$d Zeilen konnten nicht gelesen werden und zählen nicht mit.', 'export_button': 'Backup exportieren', 'export_note': 'Nur diese Passphrase öffnet die Datei. Sie wird nie gespeichert, nirgendwohin gesendet und kann nicht wiederhergestellt werden. Geht sie verloren, ist das Backup verloren. Nimm etwas Langes.', 'export_sealing': 'Wird versiegelt…', 'export_done': 'Backup gespeichert.', 'err_too_short': 'Mindestens 8 Zeichen. Länger ist besser als raffinierter.', 'err_mismatch': 'Die stimmen nicht überein.', 'rc_purchase_body': 'Dein %1$s-Beleg vom %2$s und die am %4$s gebuchte Kartenzahlung über %3$s sehen nach einem Einkauf aus.', 'rc_payment_body': 'Deine Bank und dein Kontoauszug zeigen beide %1$s bei %2$s am %3$s.', 'rv_body': 'Das sind %1$s dieses Zyklus, die %2$s nicht zuordnen kann. Wenn du das klärst, stimmt die Zahl.', 'spending_top': '%1$s macht %2$d%% davon aus.', 'per_month': '%1$s/Monat', 'not_counted': 'nicht gezählt', 'hist_search': 'Umsätze suchen', 'hist_nothing': 'Nichts gefunden.', 'note_more': '%1$s mehr als üblich bei %2$s', 'note_less': '%1$s weniger als üblich bei %2$s', 'cat_note': 'Alle Zahlungen an %1$s wandern mit, und der nächste Import landet auch hier.', 'cat_moved': '%1$s liegt jetzt unter %2$s.', 'set_remove': 'Meine Daten von diesem Telefon entfernen', 'set_remove_title': 'Alles entfernen?', 'set_remove_body': 'Das löscht das Budget und seinen Schlüssel von diesem Telefon. Es gibt keine Kopie auf einem Server: Ohne Backup kommt es nicht zurück.', 'set_font': 'Hanken Grotesk, SIL Open Font License', 'ob_hi_body': 'Ein paar kurze Fragen, damit ich zu deinem Geld passe. Etwa zwei Minuten.', 'ob_name_body': 'Und wo du lebst: Daraus ergibt sich deine Währung.', 'goal_bills': 'Rechnungen und Abos', 'ob_income_body': 'Was auf deinem Konto ankommt, und der Tag, an dem dein Zyklus beginnt, meist der Zahltag. So folge ich deinem echten Monat, nicht dem Kalender.', 'ob_fixed_body': 'Miete, Handy, Fitnessstudio: die Kosten, die abgehen, bevor du einen Cent ausgibst.', 'ob_fixed_label': 'Was', 'gap_no': 'Nein', 'ob_mod_body': 'Nach deinen Antworten. Tippe zum Ein- oder Ausschalten: Es ist deine App.', 'ob_look_day': '≈ %1$s/Tag für die nächsten %2$d Tage', 'ob_look_short': 'Dein erster Zyklus ist kurz, er läuft bis zum nächsten Zahltag, und bekommt deshalb nur diesen Teil. Danach sind es %1$s.', 'ob_error': 'Dein Budget konnte nicht gespeichert werden.', 'add_date': 'Datum (JJJJ-MM-TT)', 'add_what_exp': 'Händler, z. B. BILLA', 'add_what_inc': 'Von, z. B. Gehalt', 'st_body': 'Eine CSV- oder Excel-Datei deiner Bank wird auf diesem Telefon gelesen, verlässt es nie und ist immer gratis. PDFs kommen mit der Anmeldung.', 'st_unreadable': 'Diese Datei ließ sich nicht als CSV- oder Excel-Auszug lesen.', 'st_need_amount': 'Wähle eine Betragsspalte.', 'st_summary': '%1$d neu, %2$d schon da, %3$d unlesbar, %4$d übersprungen', 'st_done': '%1$d Zeilen hinzugefügt.', 'st_dup': 'schon da', 'st_repeat': 'doppelt in dieser Datei', 'mod_none': 'Hier ist nichts eingeschaltet. Module findest du in den Einstellungen.', 'name_label': 'Name', 'date_label': 'Datum (JJJJ-MM-TT)', 'plan_safe': 'Sicher ausgeben pro Woche', 'plan_left': '%1$s bleiben nach dem Geplanten, über %2$d Tage', 'plan_out': 'Geplant raus', 'plan_in': 'Erwartet rein (nicht gezählt)', 'plan_add_out': 'Zahlung planen', 'plan_add_in': 'Geld erwarten', 'plan_settled': 'schon bezahlt', 'plan_outside': 'nach diesem Zyklus', 'plan_none': 'Noch nichts geplant.', 'pause_title': 'Einen Moment wert', 'pause_days': 'Das sind etwa %1$d Tage deiner Alltagsausgaben.', 'pause_after': 'Es bleiben %1$s in diesem Zyklus.', 'pause_over': 'Damit bist du in diesem Zyklus %1$s drüber.', 'pause_confirm': 'Einplanen', 'pause_wait': 'Einplanen (%1$d)', 'subs_total': '%1$s pro Monat, %2$s pro Jahr', 'subs_pct': '%1$d%% deines Zyklusbudgets', 'subs_none': 'Noch keine wiederkehrenden Zahlungen gefunden.', 'subs_month': '%1$s/Monat', 'subs_charges': '%1$d Abbuchungen · zuletzt %2$s', 'subs_quiet': 'still geworden', 'debt_owe': 'Du schuldest %1$s', 'debt_owed': 'Dir geschuldet: %1$s', 'debt_none': 'Keine Schulden erfasst.', 'debt_repaid': '%1$d%% zurückgezahlt', 'debt_pay': 'Zahlung erfassen', 'debt_more': 'Erhöhen', 'sav_net': 'Dein Sicherheitsnetz', 'sav_of': '%1$s von %2$s Ziel', 'sav_monthly': 'Monatlich', 'sav_rate': 'Jahresrendite (%%)', 'sav_result': '%1$s in %2$d Jahren, davon %3$s Wachstum.', 'sav_never': 'noch nicht gemeldet', 'shop_week': '%1$s von %2$s diese Woche für Lebensmittel', 'shop_list': 'Einkaufen, etwa %1$s', 'shop_pantry': 'Vorrat', 'shop_none': 'Füge hinzu, was du regelmäßig kaufst, und die Liste entsteht, bevor es ausgeht.', 'shop_add': 'Artikel hinzufügen', 'shop_every': 'Alle wie viele Tage', 'shop_price': 'Preis', 'pf_none': 'Füge hinzu, was du besitzt, um den Wert zu sehen. Nur Nachverfolgung, nie eine Empfehlung.', 'pf_add': 'Position hinzufügen', 'pf_buy': 'Kaufpreis', 'pf_now': 'Aktueller Preis (optional)', 'pf_date': 'Gekauft am (JJJJ-MM-TT, optional)', 'pf_excluded': '%1$d nicht enthalten: kein Kurs für %2$s.', 'pf_mixed': 'In %1$s zum festen Kurs der App; Währungsbewegungen seit dem Kauf sind nicht enthalten.', 'pf_live': 'Die Preise sind deine Eingaben. Live-Kurse kommen mit der Anmeldung.', 'pf_held': '%1$s gehalten', 'wl_none': 'Aktien und ETFs, die du im Blick behältst, mit deinen eigenen Notizen.'}
PLURALS={'shop_due_over': ('1 Tag überfällig', '%1$d Tage überfällig'), 'shop_due_in': ('morgen fällig', 'in %1$d Tagen fällig')}
def x(t): return html.escape(t,quote=False).replace(chr(39),chr(92)+chr(39))
still=[]
out.append('    <!-- Written by Claude, not from the iOS catalog, not yet reviewed -->')
for n,t in miss:
    if n in PLURALS: out.append(f'    <plurals name="{n}"><item quantity="one">{x(PLURALS[n][0])}</item><item quantity="other">{x(PLURALS[n][1])}</item></plurals>')
    elif n in MANUAL: out.append(f'    <string name="{n}">{x(MANUAL[n])}</string>')
    else: still.append(n)
print('manual',len(miss)-len(still),'still English:',still)
miss=[]
p='native/android/app/src/main/res/values-de/strings.xml'
import os; os.makedirs(os.path.dirname(p),exist_ok=True)
open(p,'w',encoding='utf-8').write('<?xml version="1.0" encoding="utf-8"?>\n<!-- Generated by scratchpad/gen_android_german.py from the iOS catalog. Do not hand-edit. -->\n<resources>\n'+'\n'.join(out)+'\n</resources>\n')
print('matched',len(out),'missing',len(miss))
for n,t in miss: print(f'  {n}: {t[:80]}')
