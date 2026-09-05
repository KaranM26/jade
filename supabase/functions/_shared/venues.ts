// ════════════════════════════════════════════════════════════
// Shared venue routing — which exchange a ticker is listed on.
// Extracted from "quotes" so "market" classifies the SAME way: the two functions
// disagreeing about what counts as a non-US listing is what made European stocks
// get filed as ETFs (a provider's silence about SAP.DE is about its coverage, not
// about the instrument). One table, one answer.
//
// Yahoo/Alpha-Vantage style exchange suffixes → ISO 10383 MIC. Membership of this
// table IS the "not US-listed" test, and the MIC is what Twelve Data needs (it
// takes SYMBOL:EXCHANGE). A bare symbol (AAPL, VOO) is US by convention; a suffix
// that is NOT in this table is a share class, not a venue — BRK.B must stay US
// rather than being read as an exchange called "B".
// ════════════════════════════════════════════════════════════
export const EXCHANGE_MIC: Record<string, string> = {
  DE: "XETR", F: "XFRA", BE: "XBER", DU: "XDUS", HM: "XHAM", HA: "XHAN", MU: "XMUN", SG: "XSTU",
  L: "XLON", IL: "XLON",
  PA: "XPAR", AS: "XAMS", BR: "XBRU", LS: "XLIS", MI: "XMIL", MC: "XMAD", VI: "XWBO",
  SW: "XSWX", ST: "XSTO", CO: "XCSE", OL: "XOSL", HE: "XHEL", IC: "XICE",
  TO: "XTSE", V: "XTSX", NE: "NEOE", CN: "XCNQ",
  T: "XTKS", HK: "XHKG", SS: "XSHG", SZ: "XSHE", AX: "XASX", NZ: "XNZE",
  SI: "XSES", KS: "XKRX", TW: "XTAI", NS: "XNSE", BO: "XBOM",
  SA: "BVMF", MX: "XMEX", BA: "XBUE",
};

export function micOf(symbol: string): string | null {
  const dot = symbol.lastIndexOf(".");
  if (dot < 0) return null;
  return EXCHANGE_MIC[symbol.slice(dot + 1)] ?? null;
}
export function venueOf(symbol: string): "us" | "intl" {
  return micOf(symbol) ? "intl" : "us";
}
