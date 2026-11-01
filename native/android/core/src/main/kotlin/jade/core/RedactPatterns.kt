package jade.core

// Generated from StatementImport.swift: the one thing between a statement and the server is not retyped. Do not hand-edit.
internal const val REDACT_LABELS = "IBAN|BIC|SWIFT(?:[ -]?code)?|Kontonummer|Konto-?Nr\\.?|Kto\\.?-?Nr\\.?|BLZ|Bankleitzahl|Bank ?account|Account ?(?:number|no\\.?|nr\\.?)|Acct\\.? ?no\\.?|Sort ?code|Steuer-?(?:nummer|Nr\\.?|ID)|USt-?IdNr\\.?|UID-?Nr\\.?|VAT ?(?:no\\.?|number|ID)|Tax ?(?:ID|number)|Kundennummer|Kunden-?Nr\\.?|Customer ?(?:number|no\\.?|ID)|Karten-?(?:nummer|Nr\\.?)|Card ?(?:number|no\\.?)|Telefon|Tel\\.?|Phone|Mobil(?:funk)?"
internal const val REDACT_VALUE = "((?:[A-Za-z0-9./+-]*\\d[A-Za-z0-9./+-]*)(?:[ -]+(?:[A-Za-z0-9./+-]*\\d[A-Za-z0-9./+-]*))*)"
