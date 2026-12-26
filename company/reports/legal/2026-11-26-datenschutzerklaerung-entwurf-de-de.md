# Jade Datenschutzerklärung — ENTWURF (Deutschland)

**Entwurf — keine Rechtsberatung — nicht anwaltlich geprüft.** Überarbeitet 2026-12-26 (Sprache, Kontolöschung, Alpha Vantage). Deutsche Fassung der englischen Revision vom 2026-12-26 (`2026-11-19-privacy-policy-draft-en.md`), erstellt am 2026-11-26 vom DSGVO/DPO-Spezialisten, Jade Co. Legal. Nicht veröffentlichen und in keinem Store einreichen, bevor eine echte Anwältin oder ein echter Anwalt sie geprüft hat und Karan sie freigegeben hat (Freigabeliste der Charta). Verbindlich für Struktur und Inhalt ist die englische Fassung; bei Abweichungen gilt sie.

**Fassung für Deutschland.** Maßgeblich sind die DSGVO und das Bundesdatenschutzgesetz (BDSG). Zuständig ist in Deutschland je nach Sitz der Gesellschaft eine Landesdatenschutzbehörde (oder für Telekommunikation und Post die BfDI); da das Sitzland der Gesellschaft noch offen ist, steht sie als Platzhalter in [SUPERVISORY AUTHORITY], hier mit dem Zusatz [STATE DATA PROTECTION AUTHORITY].

Code-Verweise stehen in HTML-Kommentaren (`<!-- functions/x/index.ts:NN -->`, Pfade unter `supabase/`). Sie sind für Legal zum Prüfen da und müssen vor der Veröffentlichung entfernt werden. Text in `[eckigen Klammern]` ist ein Platzhalter, eine Bedingung oder ein offener Punkt. Die Platzhalter bleiben absichtlich englisch, damit sie 1:1 mit der englischen Fassung abgeglichen werden können. Die Faktenbasis sind `company/reports/legal/2026-11-12-ropa-and-policy-redline.md` und `2026-11-12-partner-terms-register.md`. Der KI-Abschnitt funktioniert mit und ohne D-legal-5.

---

**Zuletzt aktualisiert: [DATE]**

## 1. Wer wir sind

Jade ist eine App für persönliche Finanzen für iPhone und Android. Verantwortlicher für deine Daten ist [CONTROLLER NAME], [ADDRESS] („wir“, „uns“). Kontakt für alles rund um diese Erklärung: [CONTACT EMAIL]. [We have not appointed a data protection officer. / DPO contact: to confirm.]

Diese Erklärung gilt für die Tarife Free und Plus. Funktionen, die es noch nicht gibt, sind nicht erfasst. Wir aktualisieren diese Erklärung, bevor sie starten.

## 2. Die Kurzfassung

Deine Finanzdaten liegen verschlüsselt auf deinem Smartphone, nicht auf unseren Servern.

Manche Funktionen brauchen einen Server. Wenn du eine davon nutzt, werden die dafür nötigen Daten für diese Anfrage von deinem Smartphone weggeschickt. Jede dieser Funktionen steht in Abschnitt 5. Ein paar Kontodaten speichern wir auf unseren Servern. Sie stehen in Abschnitt 4.

Wir verkaufen deine Daten nicht. Wir nutzen sie nicht für Werbung. Die App hat keine eigenen Analyse- oder Werbe-Tracker.

## 3. Was auf deinem Smartphone bleibt

Deine Umsätze, Budgets, Einkommen, Vorräte, Ziele, dein Chatverlauf und dein Profil liegen in einer verschlüsselten Datei auf deinem Smartphone. Der Schlüssel liegt im sicheren Speicher deines Geräts und wird nie an uns geschickt. Wir können diese Daten nicht lesen und nicht wiederherstellen. Wenn du dein Smartphone verlierst und keine Sicherung hast, sind sie weg.

Weil wir diese Daten nicht erhalten, können wir sie nicht für dich einsehen, berichtigen oder löschen. Das kannst du in der App selbst tun.

## 4. Was auf unseren Servern liegt

Unsere Server betreibt Supabase. Wir speichern nur Folgendes:

- **Dein Login.** Deine E-Mail-Adresse und ein Passwort-Hash oder deine Google-Anmeldeidentität, dazu Zeitpunkte der Anmeldungen. <!-- Supabase-managed auth.users; JWT check functions/ask-finly/index.ts:26, functions/bank/index.ts:65 -->
- **Dein Tarif.** Dein Tarif (Free oder Plus), wann er abläuft und wie du ihn bekommen hast (zum Beispiel über ein Abo im App Store oder bei Google Play). <!-- functions/revenuecat-webhook/index.ts:66-98; functions/_shared/entitlements.ts:80 -->
- **Nutzungszähler.** Wie oft du jede KI-Funktion im laufenden Zeitraum genutzt hast, damit wir Fair-Use-Grenzen anwenden können. <!-- functions/_shared/entitlements.ts:126 -->
- **Verzeichnis der Bankverbindungen** [if bank sync is in the launch build]. Eine Kennung für jede Bankverbindung und die Kennungen der Konten darunter, damit wir die Grenze für Verbindungen in deinem Tarif durchsetzen können. Wir speichern weder deine Umsätze noch deine Kontostände. <!-- functions/bank/index.ts:139-140; functions/_shared/entitlements.ts:141,151 -->
- **Stimmen für das gemeinsame Händlerverzeichnis** [only if you share them; see 5.8]. Ein Geschäftsname, eine Kategorie und ein pseudonymer Gerätecode. <!-- functions/merchant-dict/index.ts:89-91,106 -->

Der Gerätecode ist eine verschlüsselte (gehashte) Fassung deiner Konto-ID. Er ist pseudonym, nicht anonym. Wir können ihn neu berechnen, deshalb lässt sich eine Stimme auf dein Konto zurückführen. <!-- functions/merchant-dict/index.ts:89-91: SHA-256 of user id plus a server secret salt -->

Wir speichern deine Umsätze, Kontostände, Budgets, Bestände oder deinen Chatverlauf nicht auf unseren Servern.

Unsere Server führen außerdem technische Protokolle (zum Beispiel Uhrzeit der Anfrage und IP-Adresse) und Kostenzähler (welche Funktion lief, wie viele Tokens sie verbraucht hat). Die Kostenzähler enthalten weder deine Nutzer-ID noch deinen Prompt. <!-- functions/_shared/usage.ts:38-50 per 2026-11-12 RoPA row 23; platform request logs are unverified --> [Log content and retention: to confirm.]

## 5. Wohin deine Daten gehen, wenn du eine Funktion nutzt

In jedem Fall schickt dein Smartphone die Daten an unseren Server, und unser Server gibt sie weiter. Wenn nichts anderes steht, speichern wir weder die Anfrage noch die Antwort.

**5.1 Jade fragen (KI-Chat).** Gesendet wird: deine Frage, die letzten Chatnachrichten und eine Zusammenfassung, die auf deinem Smartphone erstellt wird (zum Beispiel Budgetzahlen und Summen je Kategorie). <!-- functions/ask-finly/index.ts:41 --> An: Anthropic, das die KI bereitstellt. Wozu: um dir zu antworten. Von uns gespeichert: nein, außer dem Nutzungszähler. Wenn du mit Plus nach Märkten, Geldanlage oder ähnlichen Themen fragst, kann Anthropic zusätzlich eine Websuche ausführen [only if a commercial Alpha Vantage licence is in place at launch (D-legal-6): und den Marktdatendienst Alpha Vantage abfragen], und zwar mit dem Text deiner Frage. <!-- functions/ask-finly/index.ts:64-68,74-75: research is on only when the tier is not free; Alpha Vantage MCP used when a key exists --> [Lawyer and Engineering: confirm this research path is in the Plus launch build. See Annex item A10.] Alles, was du eintippst, kann gesendet werden. Tipp bitte nichts ein, was ein Dienstleister nicht verarbeiten soll. **Sprechen statt tippen (iPhone).** Wenn du auf das Mikrofon tippst, wird deine Stimme auf deinem Smartphone in Text umgewandelt. Wir speichern die Aufnahme nicht und senden sie nirgendwohin. Du siehst den Text zuerst, und er geht erst an Anthropic, wenn du ihn abschickst, wie eine getippte Frage. <!-- iOS VoiceInput.swift:48-68, D-founder-20; not on Android --> Beim ersten Mal lädt dein iPhone eventuell Sprachdateien von Apple für deine Sprache herunter. **Rückblick-Check-in.** Wenn ein Rückblick bereitsteht, bittet Jade beim Öffnen der App außerdem Anthropic um eine kurze Check-in-Zeile, ohne dass du etwas antippst. <!-- iOS JadeRootView.swift:546→:735; Android MainActivity.kt:353→:306 --> Dafür wird dieselbe Art von Zusammenfassung verwendet wie bei einer Chatfrage. [if D-legal-5 ships: it runs only after you have allowed Ask Jade.]

**5.2 Kontoauszug importieren (PDF).** Gesendet wird: der Text, der auf deinem Smartphone aus deinem PDF gelesen wird. Vor dem Senden ersetzt dein Smartphone IBANs, Kartennummern, E-Mail-Adressen und Telefonnummern durch Platzhalter, und unser Server entfernt E-Mail-Adressen, IBANs und Kartennummern noch einmal. <!-- functions/parse-statement/index.ts:46,76; functions/_shared/redact.ts:16-34 --> Übrig bleiben Datum, Beträge und die Namen von Geschäften und Personen, an die du gezahlt hast. Es können auch andere Zahlen, Adressen oder ein Arbeitgebername enthalten sein. An: Anthropic. Wozu: um den Text in Umsätze umzuwandeln. Von uns gespeichert: nein. Die PDF-Datei selbst verlässt dein Smartphone nie. CSV- und Tabellenimporte werden auf deinem Smartphone gelesen und senden nichts. [Confirm with Engineering that CSV/XLSX parse on device.]

**5.3 Beleg scannen.** Das Foto wird auf deinem Smartphone gelesen. Der gelesene Text, deine Währung und deine Kategorienamen gehen an Anthropic, um die Posten aufzulisten. <!-- functions/parse-receipt/index.ts:47,71 --> Belegtext kann Angaben zum Geschäft, Posten und manchmal Reste von Zahlungsdaten enthalten. Von uns gespeichert: nein.

**5.4 Automatisches Kategorisieren.** Gesendet wird: Händlernamen, ob der Betrag eine Einnahme oder Ausgabe ist, die Beträge, deine Kategorienamen, dein Land, die Bezeichnungen und Beträge deiner Fixkosten und ein paar Beispiele deiner früheren Entscheidungen. <!-- functions/categorize/index.ts:37 --> An: Anthropic. Wozu: um eine Kategorie vorzuschlagen. Von uns gespeichert: nein. Jade probiert zuerst Regeln auf deinem Smartphone und das gemeinsame Händlerverzeichnis (5.8) und ruft die KI nur für Namen auf, die es nicht zuordnen kann. [Confirm in client code.] Das läuft automatisch, ohne dass du etwas antippst: nach jeder Banksynchronisierung und nach jedem Import eines Kontoauszugs. <!-- iOS JadeRootView.swift:539/:547/:242; Android MainActivity.kt:353, BankUI.kt:145/154, AddData.kt:268 --> [if D-legal-5 ships: it runs only after you have allowed it.] Der Servercode nimmt derzeit in dieser Anfrage auch den Namen der Kontoinhaberin oder des Kontoinhabers an <!-- functions/categorize/index.ts:37,91 -->; diese Erklärung setzt voraus, dass die Änderung der Security, die das verhindert, zuerst ausgespielt ist (Annex A1).

**5.5 Gönn-dir-Ideen.** Das ist ein eigener KI-Pfad, und er läuft automatisch: Jedes Mal, wenn sich deine Daten ändern, kann Jade die Gönn-dir-Idee neu berechnen, ohne dass du etwas antippst. <!-- iOS JadeRootView.swift:575→:635; Android MainActivity.kt:356→TreatModel.kt:26 --> Gesendet wird: dein freier Budgetbetrag, eine Ausgabengrenze, deine Währung sowie Namen und Kategorien letzter Händler. <!-- functions/suggest-treat/index.ts:46,66 --> Auf dem iPhone probiert Jade zuerst das Modell von Apple auf dem Gerät, dabei bleiben die Daten auf deinem iPhone; [confirm with Engineering what happens when that model is unavailable or fails: server call or no idea]. Auf Android ruft Jade immer unseren Server auf, der die Daten an Anthropic weitergibt. Von uns gespeichert: nein. [if D-legal-5 ships: it runs only after you have allowed it; on Android, if you say Not now, the treat card is hidden.]

**5.6 Banksynchronisierung** [if bank sync is in the launch build]. Du wählst deine Bank und erteilst die Zustimmung bei der Bank. Der Zugriff ist nur lesend. Die Zustimmung gilt etwa 89 Tage. <!-- functions/bank/index.ts:103-117 -->
- Bankenliste: dein Land (zwei Buchstaben) geht an Enable Banking Oy. <!-- functions/bank/index.ts:97-101 -->
- Verbinden: der Bankname, das Land und die Rücksprung-Adresse der App gehen an Enable Banking. <!-- functions/bank/index.ts:103-117 -->
- Zurück in die App: der Code, den die Bank zurückgibt, läuft durch eine unserer Funktionen, die ihn an die App übergibt. <!-- functions/bank-callback/index.ts:22-27 -->
- Verbindung abschließen: wir tauschen den Code mit Enable Banking aus. Wir speichern die Verbindungs-ID und die Konto-IDs (Abschnitt 4). <!-- functions/bank/index.ts:118-145 -->
- Umsätze lesen: unsere Funktion fragt bei Enable Banking deine gebuchten Umsätze ab und reicht sie an dein Smartphone weiter. Sie laufen über unseren Server, werden dort aber nicht gespeichert. Namen von Gegenparteien können andere Personen erkennbar machen. <!-- functions/bank/index.ts:147-221 -->
- Trennen: wir löschen die Verbindungszeile. <!-- functions/bank/index.ts:91-95 -->

Die datenschutzrechtliche Rolle von Enable Banking: [to confirm; see Annex A4]. Die eigene Datenschutzerklärung: [LINK].

**5.7 Abos.** Plus kaufst du über den App Store oder Google Play. Apple oder Google wickelt die Zahlung ab, wir sehen deine Kartennummer nie. Wir nutzen RevenueCat, um Abos zu verwalten. RevenueCat verknüpft deinen Kauf mit deiner Jade-Konto-ID und teilt uns deinen Tarif und das Ablaufdatum mit. <!-- functions/revenuecat-webhook/index.ts:55-100 --> RevenueCat erhält außerdem technische Daten aus der Kaufkomponente der App (die genaue Liste ist nicht geprüft; Annex A6). RevenueCat setzt Unterauftragsverarbeiter ein, darunter manche, die KI-Funktionen anbieten. [To confirm: whether this can be switched off for Jade.]

**5.8 Gemeinsames Händlerverzeichnis.** Jade nutzt ein gemeinsames Verzeichnis, das Geschäftsnamen Kategorien zuordnet, damit die KI seltener gebraucht wird. <!-- functions/merchant-dict/index.ts:75-83 --> Wenn dein Smartphone Namen nachschlägt, sendet es bis zu 300 normalisierte Geschäftsnamen. Wenn du teilst, sendet es einen Geschäftsnamen und die Basiskategorie, die du gewählt hast, zum Beispiel „Billa — Lebensmittel“. Es sendet keine Beträge, Daten oder Kontodaten und keine eigenen Kategorien. Geteilt werden nur diese Kategorien: Essen gehen, Lebensmittel, Abos, Einkaufen, Reisen, Fitness, Geschenke, Energie und Wasser, Handy und Internet, Versicherungen, Freizeit und Verkehr. Wohnen, Kreditraten, Kreditkarte, Gesundheit, Haushalt, Bargeld, Rechnungen, Glücksspiel und Gaming werden nie geteilt. <!-- merchant-dict/index.ts:31-38, D-security-15 2026-12-14 --> <!-- functions/merchant-dict/index.ts:31,86-132 --> Wir speichern eine Stimme pro Gerät (Abschnitt 4). Ein Name kommt erst in das gemeinsame Verzeichnis, wenn mindestens fünf Nutzerinnen und Nutzer übereinstimmen. <!-- functions/merchant-dict/index.ts:114-127 [confirm k=5 in code] --> [if D-legal-5 or a settings toggle makes sharing optional: Sharing is optional and you can switch it off in Settings. / otherwise: state the basis and the opt-out; see Annex A7.]

**5.9 Anmeldung.** E-Mail-Adresse und Passwort gehen an Supabase. Wenn du die Anmeldung mit Google nutzt, verarbeitet auch Google deine Anmeldung nach seiner eigenen Datenschutzerklärung.

**5.10 Nicht erfasste Funktionen.** Funktionen, die es noch nicht gibt, sind nicht erfasst. Wir aktualisieren diese Erklärung, bevor sie starten.

## 6. Zu den KI-Funktionen

Der Assistent ist eine KI, keine Person. Seine Antworten können falsch sein und sind keine Finanz-, Steuer- oder Rechtsberatung.

Die KI-Funktionen stellt Anthropic bereit, ein US-Unternehmen. Laut den Geschäftsbedingungen von Anthropic trainiert Anthropic seine Modelle nicht mit Inhalten von API-Kunden, und API-Eingaben und -Ausgaben werden standardmäßig innerhalb von 30 Tagen gelöscht, mit Ausnahmen für rechtliche Anforderungen und für Anfragen, die die Sicherheitssysteme markieren. (Quelle: Anthropic Commercial Terms und der Artikel zur Datenaufbewahrung auf privacy.claude.com, gelesen am 2026-11-12 über das Vertragsregister; Legal liest die Live-Seiten vor der Veröffentlichung noch einmal.) Anthropic-Auftragsverarbeitungsvertrag und Unterauftragsverarbeiter: [to confirm].

[if D-legal-5 ships] Bevor du jede KI-Funktion zum ersten Mal nutzt, zeigt Jade ein Fenster, das Anthropic nennt, sagt, was gesendet wird, und fragt „Erlauben“ oder „Jetzt nicht“. Wenn du „Jetzt nicht“ wählst, sendet diese Funktion nichts. Das kannst du später in den Einstellungen ändern. [Without the sheet, delete this paragraph. The legal basis in section 9 does not change either way: the sheet is an app-store requirement, not a GDPR consent switch.]

Manche KI-Pfade laufen ohne Tippen: der Rückblick-Check-in beim Öffnen der App (5.1), das automatische Kategorisieren nach einer Banksynchronisierung oder einem Kontoauszug-Import (5.4) und die Gönn-dir-Ideen, sobald sich deine Daten ändern (5.5). [if D-legal-5 ships: When it ships, none of these runs before you allow it. If you choose Not now, that path sends nothing, and Jade uses rules on your phone, the shared merchant list, and (on iPhone, for treat ideas) Apple's on-device model instead.] Jede andere KI-Funktion sendet nur dann Daten, wenn du sie nutzt. [Without D-legal-5, the automatic paths run as described above.]

## 7. Android: Texterkennung auf dem Gerät

Auf Android liest Jade Fotos und Scans mit der Google-ML-Kit-Texterkennung, die in die App eingebaut ist. <!-- native/android/app/build.gradle.kts:34 --> Das Bild und der Text werden auf deinem Smartphone verarbeitet und nicht an Google gesendet. ML Kit sendet aber technische Messwerte an Google darüber, wie die Komponente funktioniert und genutzt wird. Googles Bedingungen verlangen, dass wir dir das sagen (Google ML Kit Terms, https://developers.google.com/ml-kit/terms, geprüft am 2026-11-12). Wir erhalten diese Messwerte nicht und können sie nicht steuern. Google ist dafür eigenständig Verantwortlicher [to confirm]. Siehe Googles Datenschutzerklärung: [LINK]. Auf Android wird dein eigener Name noch nicht aus dem Text entfernt, bevor er zum Lesen gesendet wird [Annex A2; delete this sentence when the fix ships].

## 8. Wer deine Daten erhält

| Empfänger | Rolle | Ort | Übermittlungsgrundlage |
|---|---|---|---|
| Supabase (Pte. Ltd. und Gruppe) | Auftragsverarbeiter: Login, Datenbank, Serverfunktionen | Projektregion [to confirm: Frankfurt?]; Gruppe auch in den USA und Singapur | EU-Standardvertragsklauseln im Auftragsverarbeitungsvertrag (geprüft am 2026-11-12, https://supabase.com/legal/dpa); Region der Funktionsausführung [to confirm] |
| Anthropic | Auftragsverarbeiter: KI-Funktionen (5.1–5.5) | USA [to confirm] | [to confirm: SCCs or EU-US Data Privacy Framework]; Vertragstext noch nicht gelesen |
| Enable Banking Oy [if bank sync] | [to confirm: processor or independent controller] | Finnland/EU [to confirm] | [to confirm] |
| RevenueCat | Auftragsverarbeiter: Abo-Verwaltung | USA [to confirm] | EU-Standardvertragsklauseln laut Auftragsverarbeitungsvertrag (gelesen am 2026-11-12 über das Register); Data Privacy Framework nicht erwähnt |
| Apple (App Store) | Eigenständig Verantwortlicher: Zahlung, Vertrieb | laut Apple | Apples eigene Bedingungen |
| Google Play | Eigenständig Verantwortlicher: Zahlung, Vertrieb | laut Google | Googles eigene Bedingungen |
| Google (Anmeldung) | Eigenständig Verantwortlicher für die Anmeldung mit Google | USA | laut Google [to confirm] |
| Google (ML Kit), nur Android | Eigenständig Verantwortlicher für ML-Kit-Messwerte [to confirm] | USA [to confirm] | [to confirm] |
| Alpha Vantage und der Websuche-Anbieter des Recherche-Werkzeugs von Anthropic (nur Recherchefragen mit Plus) | Weitere Empfänger deines Fragetexts [to confirm role] | USA [to confirm] | [to confirm] |

Wir verkaufen keine personenbezogenen Daten.

## 9. Wozu wir deine Daten verwenden (Rechtsgrundlagen)

- **Um die Funktionen bereitzustellen, die du nutzt** (Login, Tarif, KI-Anfragen, Importe, Banksynchronisierung, Abo-Status, Nutzungsgrenzen): Art. 6 Abs. 1 lit. b DSGVO, Erfüllung eines Vertrags mit dir.
- **Bankdaten:** Art. 6 Abs. 1 lit. b DSGVO. Deine Zustimmung bei der Bank nach den Zahlungsdienste-Regeln ist etwas anderes als eine Einwilligung nach der DSGVO. [Lawyer to confirm.]
- **Fair-Use-Grenzen und Missbrauchsabwehr; Sicherheitsprotokolle der Server:** Art. 6 Abs. 1 lit. f DSGVO, unser berechtigtes Interesse an einem sicheren und bezahlbaren Betrieb. Du kannst widersprechen (Abschnitt 11).
- **Aufbewahrung von Kauf- und Steuerunterlagen:** Art. 6 Abs. 1 lit. c DSGVO, rechtliche Verpflichtung [period: Annex A5].
- **Gemeinsames Händlerverzeichnis:** [Art. 6(1)(a) consent if opt-in, or Art. 6(1)(f) with a balancing test; to be decided, Annex A7]. (Deutsch: Art. 6 Abs. 1 lit. a DSGVO, Einwilligung, wenn Opt-in, oder Art. 6 Abs. 1 lit. f DSGVO mit Interessenabwägung.)

Wenn du Jade eine Frage stellst, die Sensibles verrät (zum Beispiel zur Gesundheit), hast du sie selbst eingetippt. Wir suchen so etwas nicht gezielt. [Lawyer: Art. 9 question, Annex A11.] (Deutsch: Art. 9 DSGVO, Verarbeitung besonderer Kategorien personenbezogener Daten.)

Die Daten für eine Funktion zu liefern, ist nötig, um diese Funktion zu nutzen. Du kannst Jade ohne die KI- und Bankfunktionen nutzen.

## 10. Wie lange wir Daten speichern

Alle Fristen sind [proposed] und brauchen Prüfung durch Anwalt und Finance.

| Servertabelle | Was sie enthält | Speicherdauer [proposed] |
|---|---|---|
| Login (Supabase Auth) | E-Mail, Passwort-Hash, Anmeldeidentität | Bis du dein Konto löschst. Backup-Dauer bei Supabase: [to confirm] |
| Tarifeintrag (`entitlements`) | Tarif, Quelle, Ablauf | Wird gelöscht, wenn du dein Konto löschst. |
| Nutzungszähler | Funktion, Zeitraum, Anzahl | Laufender Zeitraum plus 3 Monate, und gelöscht mit deinem Konto |
| Verzeichnis der Bankverbindungen | Verbindungs-ID, Konto-IDs | Bis du die Verbindung trennst, oder 30 Tage nach Ablauf der Zustimmung, und gelöscht mit deinem Konto |
| Händler-Stimmen | Geschäftsname, Kategorie, Gerätecode | Bis du dein Konto löschst oder das Teilen widerrufst |
| Serverprotokolle | Anfragedaten, Kostenzähler | [to confirm; Supabase default] |

Anthropic: siehe Abschnitt 6. Serverzeilen werden gelöscht, wenn du in der App „Konto löschen“ nutzt. <!-- decision D-security-13, D-legal-4 (company/decisions.md:25-26); function deployed 2026-12-14 per HANDOFF -->

## 11. Deine Rechte

Du kannst von uns Auskunft, Berichtigung, Löschung, Einschränkung der Verarbeitung oder Datenübertragbarkeit für die Daten verlangen, die wir haben. Du kannst der Verarbeitung widersprechen, soweit sie auf unseren berechtigten Interessen beruht, und eine Einwilligung jederzeit widerrufen, wo wir uns auf sie stützen. Wir antworten innerhalb eines Monats.

**Konto löschen:** Nutze in der App den Ablauf „Konto löschen“. Er löscht deinen Login und die Serverzeilen aus Abschnitt 4 sofort, und du entscheidest, ob die Daten auf deinem Smartphone gelöscht werden oder bleiben. <!-- functions/delete-account/index.ts; iOS DeleteAccountUI.swift:59-64 --> Du kannst uns auch per E-Mail bitten; wir prüfen dann, ob das Konto dir gehört, löschen es und bestätigen es dir, spätestens einen Monat nach deiner Anfrage. [Email route: only once the manual procedure exists, see 2026-12-21-web-delete-page-review.md.] Wenn du die App löschst, ist dein Konto nicht gelöscht. Backups, die du selbst gespeichert hast, bleiben, wo du sie abgelegt hast.

Für alles andere schreib an [CONTACT EMAIL]. Du kannst dich bei der Datenschutzbehörde beschweren, wo du lebst oder arbeitest. In [country] ist das [SUPERVISORY AUTHORITY] (in Deutschland die zuständige Landesdatenschutzbehörde: [STATE DATA PROTECTION AUTHORITY]).

## 12. Kinder

Jade ist für Menschen ab 18, wie in unseren Bedingungen. Wir erheben wissentlich keine Daten von Personen unter 18. Wenn du glaubst, dass ein Kind ein Konto hat, melde dich bei uns.

## 13. Sicherheit

Die Daten auf deinem Smartphone sind verschlüsselt, der Schlüssel liegt im sicheren Speicher. Der Datenverkehr zu unseren Servern ist verschlüsselt. Unsere API-Schlüssel bleiben auf unseren Servern. Unsere Server verlangen ein angemeldetes Konto. Daten auf einem verlorenen Smartphone können wir nicht wiederherstellen.

## 14. Änderungen

Wir aktualisieren diese Erklärung vor neuen Funktionen, die ändern, was gesendet wird. Das Datum steht oben, und wesentliche Änderungen zeigen wir dir in der App.

## 15. Kontakt

[CONTROLLER NAME], [ADDRESS], [CONTACT EMAIL].

---

## Annex für die Anwältin / den Anwalt

Jeder Platzhalter und jedes „[to confirm]“, mit Grund.

**Platzhalter**

| Punkt | Warum |
|---|---|
| [CONTROLLER NAME], [ADDRESS] | Sitzland und Gesellschaft sind offen (L1). Art. 13 Abs. 1 lit. a DSGVO. Apple 5.1.1(ix) verlangt ebenfalls die juristische Person. |
| [CONTACT EMAIL] | Darf nicht Karans private Gmail-Adresse sein. Es braucht eine Rollenadresse. |
| [SUPERVISORY AUTHORITY] | Hängt von der Gesellschaft und dem Wohnsitz der Nutzerin oder des Nutzers ab: AT Datenschutzbehörde (DSB), DE Landesdatenschutzbehörde, SI IP RS, DK Datatilsynet. Für Deutschland: die zuständige Landesdatenschutzbehörde; welche, hängt vom Sitz (Bundesland) ab; [STATE DATA PROTECTION AUTHORITY] einsetzen. Beschwerderecht Art. 77 DSGVO. |
| [DATE], [LINK]s | Bei Veröffentlichung ausfüllen. |
| [if bank sync is in the launch build] | Hängt von der offenen Frage L2 ab (Agent oder Kunde des Kontoinformationsdienstleisters; Vertrag mit Enable Banking). |
| [if D-legal-5 ships] | Freigegeben 2026-12-13, auf iOS gebaut. Android offen. |
| [proposed]-Fristen (Abschnitt 10) | Im Code gibt es keine Aufbewahrungsfrist. |

**Zu prüfen**

| # | Punkt | Warum |
|---|---|---|
| A1 | `categorize` liest noch `account_holder` (`functions/categorize/index.ts:37,91`) | Die Erklärung sagt nicht, dass der Name gesendet wird, so Karans Entscheidung, aber der ausgespielte Code nimmt ihn noch an. Die Änderung der Security muss vor der Veröffentlichung ausgespielt sein. |
| A2 | Android hat keinen Detektor für den eigenen Namen; die Absicherung am Server deckt nur E-Mail, IBAN, Karte (`functions/_shared/redact.ts:16-34`) | Der Android-Satz in Abschnitt 7 ist eine Übergangslösung. Streichen, sobald behoben. |
| A3 | Supabase-Region und Ausführungsregion der Funktionen; Aufbewahrung von Logs und Backups | Nicht im Repo; die Frankfurt-Angabe ist ungeprüft. |
| A4 | Rolle von Enable Banking, Lizenzstatus, Auftragsverarbeitungsvertrag, Übermittlungen | Verantwortlicher oder Auftragsverarbeiter hängt von L2 ab; Vertrag nicht gefunden. Lizenzstatus nicht nennen, bevor er geprüft ist. |
| A5 | Vorschlag 2026-12-26: keine Ausnahme. Unser Server speichert keine Zahlungsbelege, nur den Tarifeintrag, und der wird gelöscht. Steuerliche Aufbewahrung betrifft die eigene Buchhaltung des Betreibers (Abrechnungen der Stores) | Steuerberatung: bestätigen, dass diese Abrechnungen keine Kunden nennen. |
| A6 | RevenueCat: vom SDK gesendete Daten, DPF-Status, KI-Unterauftragsverarbeiter, Aufbewahrung nach Löschung | Das Register vom 2026-11-12 nennt nur Standardvertragsklauseln. |
| A7 | Händler-Stimmen: Einwilligung oder berechtigtes Interesse; ob das Teilen in beiden Apps Opt-in ist; k=5; Gerätehash neu berechenbar | Client nicht geprüft; pseudonym, nicht anonym. |
| A8 | Erledigt 2026-11-26 aus dem Nachtrag zu 5.1.2(i): Rückblick-Check-in (ask-finly), categorize (Banksynchronisierung, Kontoauszug-Import) und suggest-treat laufen ohne Tippen; der alte Satz „Wenn du eine KI-Funktion nicht nutzt, wird nichts gesendet“ ist ersetzt. Offen: das erneute Senden des Chats nach der Anmeldung (AskModel.swift:163; AskUI.kt:251) ist nicht beschrieben; der `.task`-Preload von parse-statement auf iOS ist unbestätigt (StatementImportSheet.swift:62) | Apple 5.1.2(i). Engineering bestätigt die Zeilennummern. |
| A9 | Erledigt 2026-11-26: `suggest-treat` ist auf beiden Plattformen im Build (iOS probiert zuerst Apples Modell auf dem Gerät; Android ruft immer den Server auf). Offen: iOS-Rückfall, wenn das Modell auf dem Gerät nicht verfügbar ist | Abschnitt 5.5 neu geschrieben. |
| A10 | Plus-Recherchepfad in `ask-finly`: Websuche plus Alpha-Vantage-MCP für zahlende Tarife (`functions/ask-finly/index.ts:64-68,74-75`) | Widerspricht dem Geist von „keine Live-Kurse“; der kostenlose Alpha-Vantage-Schlüssel ist laut Register §7 nicht kommerziell; der API-Schlüssel geht in der MCP-URL an Anthropic. Entschieden 2026-12-21 (D-legal-6): kommerzielle Lizenz bis zum Launch, sonst abgeschaltet. |
| A11 | Art. 9 DSGVO: Freitext im Chat und Rückschlüsse aus Händlern | Braucht der Chat eine ausdrückliche Freigabe? |
| A12 | Anthropic-Auftragsverarbeitungsvertrag, Unterauftragsverarbeiter, SCC/DPF; die 30-Tage-Aufbewahrungszeile | Quelle nur über eine Zusammenfassung gelesen. |
| A13 | Rollen und Übermittlungen bei Google-Anmeldung und ML Kit | Googles Bedingungen nennen keine Rollen. |
| A14 | Datenschutzbeauftragte(r): keine(r) benannt | Anwendbarkeit von Art. 37 DSGVO (Benennung eines Datenschutzbeauftragten) ungeprüft. |
| A15 | Deutsche Fassung | Art. 12 Abs. 1 DSGVO (transparente Information in klarer und einfacher Sprache); Launch AT/DE. Diese Datei ist der Entwurf dazu. |
| A16 | Auf Kontoauszügen genannte Dritte (Art. 14 DSGVO: Informationspflicht, wenn die Daten nicht bei der betroffenen Person erhoben wurden) | Im Text nicht behandelt. |
| A17 | Ob der Wortlaut des Zustimmungsablaufs zur Banksynchronisierung zu Abschnitt 5.6 passt | Client nicht geprüft. |

Die clientseitigen Payload-Builder (was Swift und Kotlin tatsächlich in `context` und `texts` packen) wurden hier nicht geprüft; die Edge Functions zeigen nur, was der Server annimmt. `market` wird im gelesenen Code nicht zur Währungsumrechnung genutzt (kein passendes `from=` und keine Umrechnung in `functions/market/index.ts`), deshalb fehlen Marktdatenanbieter in dieser Erklärung (Live-Kurse und Charts liegen außerhalb des Launch-Umfangs).

## Terminologie-Hinweise für die Anwältin / den Anwalt (Deutschland)

- „Du“-Anrede (Jades Stimme), wie beauftragt; Behörden-Erklärungen wirken oft förmlicher. Bitte Tonalität prüfen.
- „Verantwortlicher“ (Art. 4 Nr. 7 DSGVO) ist als generisches Maskulinum im Text gewählt; geschlechtsneutral nur an wenigen Stellen („Kontoinhaberin oder Kontoinhaber“, „Nutzerinnen und Nutzer“). Einheitlich entscheiden.
- „Auftragsverarbeiter“ für processor, „eigenständig Verantwortlicher“ für independent controller, „Unterauftragsverarbeiter“ für sub-processor; ob Anthropic, Enable Banking und Google so einzuordnen sind, ist inhaltlich offen (Annex A4, A13).
- „Standardvertragsklauseln“ (SCCs) und „Data Privacy Framework“ (Datenschutzrahmen EU–USA) sind teils unübersetzt gelassen, weil die Offiziellform im Alltag englisch genutzt wird.
- „Zahlungsdienste-Regeln“ in Abschnitt 9 steht für die PSD2-Umsetzung (AT: ZaDiG 2018; DE: ZAG). Die genaue Norm ist zu ergänzen; bewusst nicht genannt, weil Verweis in der englischen Fassung fehlt.
- „Gönn-dir-Idee“ für „treat idea“ ist eine Produkt-Übersetzung, kein Rechtsbegriff; Produktteam bestätigt.
- „Rückblick-Check-in“ für „recap check-in“: UI-Begriff in der App prüfen.
- „Umsätze“ für transactions (Bankensprache) statt „Transaktionen"; „Kategorie“ statt „Rubrik“.
- Art. 6 Abs. 1 lit. f: „berechtigtes Interesse“ — die Interessenabwägung steht aus.
- „Smartphone“ statt „Handy“ (bundesdeutscher Gebrauch, neutral).
- „Landesdatenschutzbehörde“ ist ein Sammelbegriff; die amtlichen Namen unterscheiden sich je Bundesland (zum Beispiel „Landesbeauftragte für den Datenschutz“, „Landesamt“). Anwalt setzt die richtige Behörde ein.
- Bezug auf das BDSG steht nur im Hinweis oben; eine Rechtsgrundlage daraus wird nicht verwendet. Anwalt prüft, ob eine Nennung nötig ist (zum Beispiel § 26 BDSG gilt für Beschäftigte, nicht hier).

