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

@Suite struct GermanDayTextTests {
    @Test func germanForms() { L10n.$override.withValue("de") {
        let today = CalendarDay(iso: "2026-10-25")!, d = { CalendarDay(iso: $0)! }
        #expect(DayText.short("2026-10-31", today: today) == "31. Okt.")
        #expect(DayText.short("2026-01-05", today: today) == "5. Jän.")     // de-AT, as the web's nameLoc
        #expect(DayText.short("2025-03-02", today: today) == "2. März 2025")
        #expect(DayText.long(d("2026-10-31")) == "31. Oktober")
        #expect(DayText.range(d("2026-10-01"), d("2026-10-31")) == "1. – 31. Okt.")
        #expect(DayText.range(d("2026-10-15"), d("2026-11-14")) == "15. Okt. – 14. Nov.")
    } }
    @Test("templates ported from the web take the web's German") func webTemplates() {
        L10n.$override.withValue("de") {
            #expect(Insights.t("ins.track.titleTight") == WebDE.strings["ins.track.titleTight"])
            #expect(!Insights.t("ins.short.body").contains("<strong>"))
        }
        #expect(Insights.t("ins.track.titleTight") == "Getting tight")   // D-founder-28 wording
    }
}

@Suite struct GermanRelativeTimeTests {
    @Test func checkedWhen() {
        let now = 1_800_000_000_000.0
        L10n.$override.withValue("de") {
            #expect(PriceTargets.when(now - 5 * 60_000, now: now).contains("vor 5 Minuten"))
            #expect(PriceTargets.when(now - 86_400_000, now: now).contains("gestern"))
        }
        #expect(PriceTargets.when(now - 5 * 60_000, now: now) == "checked 5 minutes ago")
    }
}
