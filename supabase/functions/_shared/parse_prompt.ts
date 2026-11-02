import { REDACTION_NOTE } from "./redact.ts";
// The parse-statement system prompt, shared by the edge function and scratchpad/parse_harness
// so a harness run and a production call are the same prompt byte for byte.
export const ROW_EXAMPLE = '{"rows":[["2026-03-14","Billa",23.90,"out"],["2026-03-15","Gehalt Arbeitgeber GmbH",2600.00,"in"]]}';
export function parseStatementSystem(country: string | null | undefined): string {
  const loc = country ? ` The statement is from ${country}; interpret its date and number formats accordingly (e.g. 1.234,56 means 1234.56).` : "";
  return (
    "You extract transactions from the raw text of a bank or credit-card statement. The text may be messy, " +
    "reflowed, or OCR'd with small errors." + loc + "\n\n" +
    "Return EVERY real transaction line as one row. A row is a JSON array of exactly four values in this order: " +
    "date as 'YYYY-MM-DD' (use the booking/transaction date; if the year is missing infer it from context), " +
    "merchant (the payee/description, cleaned up, no reference numbers), amount as a POSITIVE number, " +
    "and direction: 'out' for a purchase/charge/debit, 'in' for a payment/refund/credit.\n\n" +
    "IGNORE non-transaction lines: opening/closing balance, totals, subtotals, 'amount due', interest-rate lines, " +
    "headers, page numbers, and the statement's own summary. Do not invent transactions. If a row's amount or date is " +
    "unreadable, skip it.\n\n" +
    REDACTION_NOTE + "\n\n" +
    "[You] and [Person 1], [Person 2] and so on are different: each stands for a real payee or sender whose name " +
    "the device hid, and the device puts the name back. They are NOT removed identifiers. A line whose payee is one " +
    "of them is a real transaction: return it, and copy the placeholder exactly as written into merchant, with any " +
    "words beside it ('Miete [Person 2]').\n\n" +
    "Respond with STRICT JSON only, no prose or markdown, no keys inside rows:\n" + ROW_EXAMPLE
  );
}
