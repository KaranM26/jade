import Testing
@testable import JadeCore

@Suite struct DayTextTests {
    let today = CalendarDay(iso: "2026-10-25")!
    @Test func short() {
        #expect(DayText.short("2026-10-31", today: today) == "31 Oct")
        #expect(DayText.short("2026-09-05", today: today) == "5 Sept")          // the web's en-AT "Sept"
        #expect(DayText.short("2025-10-31", today: today) == "31 Oct 2025")
        #expect(DayText.short("2026-10-31T09:12:00Z", today: today) == "31 Oct")
        #expect(DayText.short("", today: today) == "–")
        #expect(DayText.short("31/10/2026", today: today) == "–")
    }
    @Test func range() {
        let d = { CalendarDay(iso: $0)! }
        #expect(DayText.range(d("2026-10-01"), d("2026-10-31")) == "1 – 31 Oct")
        #expect(DayText.range(d("2026-10-15"), d("2026-11-14")) == "15 Oct – 14 Nov")
        #expect(DayText.range(d("2026-12-15"), d("2027-01-14")) == "15 Dec 2026 – 14 Jan 2027")
    }
    @Test func matchesInsightsFmtDate() {
        for iso in ["2026-01-01", "2026-06-30", "2026-12-31"] { #expect(DayText.short(iso, today: today) == Insights.fmtDate(iso)) }
    }
}
