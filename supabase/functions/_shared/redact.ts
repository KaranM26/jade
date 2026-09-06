// ════════════════════════════════════════════════════════════
// JADE — server-side redaction BACKSTOP
//
// The authoritative scrub is `redactPII()` in web/app.html and runs ON THE
// DEVICE, before the text is ever sent. That placement is the privacy claim:
// anything a server strips, a server has already received.
//
// This module exists for the second and third clients — the native app, and any
// future one — which will call parse-statement before they have ported the
// device-side scrubber. It is deliberately NARROWER than the client's: only the
// three identifier classes that are unambiguous in any statement anywhere, so
// there is little for the two copies to drift on. It is not a place to add
// rules; new rules belong on the device, where they do some good.
//
// Nothing here can undo an unscrubbed send. It only shortens the reach: what
// leaves Jade's own edge function for Anthropic carries no IBAN, card number or
// email address even when the caller forgot.
// ════════════════════════════════════════════════════════════
export function redactBackstop(text: string): { text: string; removed: number } {
  let s = String(text ?? "");
  let removed = 0;
  const bump = () => { removed++; };
  // email addresses
  s = s.replace(/[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}/g, () => { bump(); return "[EMAIL]"; });
  // IBANs, spaced or not — two letters then two digits keeps this off amounts and
  // dates; the optional short tail catches the lengths that do not divide by four
  s = s.replace(/\b[A-Z]{2}\d{2}(?:\s?[A-Z0-9]{3,4}){2,8}(?:\s?[A-Z0-9]{1,2})?\b/g, () => { bump(); return "[IBAN]"; });
  // card numbers, plain or masked (four groups of four)
  s = s.replace(/\b[\dXx*]{4}[ -]?[\dXx*]{4}[ -]?[\dXx*]{4}[ -]?[\dXx*]{4}\b/g, (m) => {
    if (!/\d/.test(m)) return m; bump(); return "[CARD]";
  });
  return { text: s, removed };
}

// One paragraph, shared by every prompt that reads redacted text. Without it a
// model helpfully "repairs" the placeholders back into merchant names, and
// "[IBAN]" starts appearing in someone's transaction list as a payee.
export const REDACTION_NOTE =
  "Some values in this text have been replaced on the user's device with square-bracket placeholders " +
  "such as [IBAN], [CARD], [ACCOUNT HOLDER], [EMAIL], [PHONE], [ID] and [REDACTED]. These are removed " +
  "account identifiers, not data. Never treat a placeholder as a merchant, payee, item or amount, never " +
  "reproduce one in your output, and never try to reconstruct what it stood for. A line whose only " +
  "remaining content is a placeholder is not a transaction; skip it.";
