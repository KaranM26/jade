import Foundation

/// What a person typed into a number field, read the same way on both platforms (Android: Typed.kt).
/// Amounts go through `StatementImport.amount`, so 2.600, 1.200,50 and €2.600 mean what they say.
public enum Typed {
    /// An amount that is never below zero (income, costs, prices, repayments): a typed minus gives 0.
    public static func amount(_ s: String) -> Double { max(0, StatementImport.amount(s) ?? 0) }
    /// The one field where a minus is real: a bank balance adjustment.
    public static func signed(_ s: String) -> Double { StatementImport.amount(s) ?? 0 }
    /// Whole days from a digits-only field; nil when empty or too long to be a number (no trap).
    public static func days(_ s: String) -> Int? { Int(String(s.filter { $0.isASCII && $0.isNumber })) }
    /// Text to put back in a field: rounded to cents, so it reads back the same (1.125 would read as 1125).
    public static func prefill(_ x: Double) -> String { JSNumber.string((x * 100).rounded() / 100) }
}
