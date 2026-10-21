import Foundation
import Compression

/// Reads the first sheet of an .xlsx into rows of strings — what SheetJS's
/// `sheet_to_json(ws, {header:1, raw:false})` gives the web's `handleImportFile`.
/// No dependency: an .xlsx is a zip of XML, and Compression inflates zip's raw deflate.
///
/// shortcut: number formats are honoured for DATES only (an Excel date is a number with a
/// date format, and the importer needs it as a date); other numbers come through raw
/// ("-64.2", not "-64,20"), which `StatementImport.amount` reads the same. Upgrade if a
/// format ever matters beyond dates.
public enum XLSX {
    public enum Failure: Error { case notXLSX, unsupported(String) }

    public static func rows(_ data: Data) throws -> [[String]] {
        let zip = try entries(data)
        func file(_ name: String) throws -> Data? {
            guard let e = zip[name] else { return nil }
            return try e.read(data)
        }
        // the first sheet in WORKBOOK order (SheetNames[0]), via its relationship
        var sheetPath = "xl/worksheets/sheet1.xml"
        if let wb = try file("xl/workbook.xml"), let rels = try file("xl/_rels/workbook.xml.rels"),
           let rid = Scan(wb, "sheet").first?["r:id"],
           let target = Scan(rels, "Relationship").first(where: { $0["Id"] == rid })?["Target"] {
            sheetPath = target.hasPrefix("/") ? String(target.dropFirst()) : "xl/" + target
        }
        guard let sheet = try file(sheetPath) else { throw Failure.notXLSX }
        let strings = try file("xl/sharedStrings.xml").map(SharedStrings.parse) ?? []
        let dateStyles = try file("xl/styles.xml").map(Self.dateStyles) ?? []
        return SheetParser(strings: strings, dateStyles: dateStyles).parse(sheet)
            .filter { $0.contains { !$0.trimmingCharacters(in: .whitespaces).isEmpty } }
    }

    // MARK: zip

    struct Entry {
        let method: UInt16, compressed: Int, size: Int, localOffset: Int
        func read(_ d: Data) throws -> Data {
            guard d.u32(localOffset) == 0x04034b50 else { throw Failure.notXLSX }
            let start = localOffset + 30 + Int(d.u16(localOffset + 26)) + Int(d.u16(localOffset + 28))
            let raw = d.subdata(in: d.startIndex + start ..< d.startIndex + start + compressed)
            switch method {
            case 0: return raw
            case 8:
                var out = Data(count: size)
                let n = out.withUnsafeMutableBytes { dst in raw.withUnsafeBytes { src in
                    compression_decode_buffer(dst.bindMemory(to: UInt8.self).baseAddress!, size,
                                              src.bindMemory(to: UInt8.self).baseAddress!, compressed, nil, COMPRESSION_ZLIB) } }
                guard n == size else { throw Failure.unsupported("a compressed part did not unpack") }
                return out
            default: throw Failure.unsupported("zip method \(method)")
            }
        }
    }

    /// The central directory, found from the end-of-central-directory record.
    static func entries(_ d: Data) throws -> [String: Entry] {
        guard d.count > 22, let eocd = stride(from: d.count - 22, through: max(0, d.count - 65_557), by: -1)
                .first(where: { d.u32($0) == 0x06054b50 }) else { throw Failure.notXLSX }
        var p = Int(d.u32(eocd + 16)), out: [String: Entry] = [:]
        for _ in 0..<Int(d.u16(eocd + 10)) {
            guard d.u32(p) == 0x02014b50 else { throw Failure.notXLSX }
            let nameLen = Int(d.u16(p + 28)), extra = Int(d.u16(p + 30)), comment = Int(d.u16(p + 32))
            let name = String(decoding: d.subdata(in: d.startIndex + p + 46 ..< d.startIndex + p + 46 + nameLen), as: UTF8.self)
            out[name] = Entry(method: d.u16(p + 10), compressed: Int(d.u32(p + 20)), size: Int(d.u32(p + 24)), localOffset: Int(d.u32(p + 42)))
            p += 46 + nameLen + extra + comment
        }
        return out
    }

    // MARK: styles → which cell styles are dates

    /// Indexes into `cellXfs` whose number format is a date: the built-in date ids
    /// (14–22, 45–47) or a custom format with day/month/year codes outside quotes.
    static func dateStyles(_ xml: Data) -> Set<Int> {
        var custom: [Int: String] = [:]
        for f in Scan(xml, "numFmt") { if let id = f["numFmtId"].flatMap(Int.init), let code = f["formatCode"] { custom[id] = code } }
        func isDate(_ id: Int) -> Bool {
            if (14...22).contains(id) || (45...47).contains(id) { return true }
            guard let code = custom[id] else { return false }
            let bare = code.replacingOccurrences(of: #""[^"]*"|\[[^\]]*\]"#, with: "", options: .regularExpression).lowercased()
            return bare.contains("d") || bare.contains("y")
        }
        let xfs = Scan(xml, "xf", inside: "cellXfs")
        return Set(xfs.indices.filter { isDate(Int(xfs[$0]["numFmtId"] ?? "0") ?? 0) })
    }

    /// Excel's day 0 is 1899-12-30 (the 1900 leap-year bug is baked into that choice).
    static func date(serial: Double) -> String {
        CalendarDay(serial: CalendarDay(year: 1899, month: 12, day: 30).serial + Int(serial.rounded(.down))).iso
    }

    // MARK: XML

    /// Every <tag ...> element's attributes, optionally only inside a parent element.
    static func Scan(_ xml: Data, _ tag: String, inside parent: String? = nil) -> [[String: String]] {
        final class D: NSObject, XMLParserDelegate {
            let tag: String, parent: String?; var inParent: Bool; var found: [[String: String]] = []
            init(_ t: String, _ p: String?) { tag = t; parent = p; inParent = p == nil }
            func parser(_ p: XMLParser, didStartElement e: String, namespaceURI: String?, qualifiedName: String?, attributes a: [String: String]) {
                if e == parent { inParent = true } else if e == tag && inParent { found.append(a) }
            }
            func parser(_ p: XMLParser, didEndElement e: String, namespaceURI: String?, qualifiedName: String?) { if e == parent { inParent = false } }
        }
        let d = D(tag, parent); let p = XMLParser(data: xml); p.delegate = d; p.parse()
        return d.found
    }

    enum SharedStrings {
        /// Each <si>: its <t> texts concatenated (rich text is split into runs).
        static func parse(_ xml: Data) -> [String] {
            final class D: NSObject, XMLParserDelegate {
                var out: [String] = [], cur = "", inT = false
                func parser(_ p: XMLParser, didStartElement e: String, namespaceURI: String?, qualifiedName: String?, attributes: [String: String]) {
                    if e == "si" { cur = "" } else if e == "t" { inT = true }
                }
                func parser(_ p: XMLParser, foundCharacters s: String) { if inT { cur += s } }
                func parser(_ p: XMLParser, didEndElement e: String, namespaceURI: String?, qualifiedName: String?) {
                    if e == "t" { inT = false } else if e == "si" { out.append(cur) }
                }
            }
            let d = D(); let p = XMLParser(data: xml); p.delegate = d; p.parse(); return d.out
        }
    }

    final class SheetParser: NSObject, XMLParserDelegate {
        let strings: [String], dateStyles: Set<Int>
        var rows: [[String]] = [], row: [String] = [], col = 0, type = "", style = 0, text = "", inValue = false
        init(strings: [String], dateStyles: Set<Int>) { self.strings = strings; self.dateStyles = dateStyles }

        func parse(_ xml: Data) -> [[String]] { let p = XMLParser(data: xml); p.delegate = self; p.parse(); return rows }

        /// "AB12" → 27 (zero-based column), so a skipped cell leaves a gap, not a shift.
        static func column(_ ref: String) -> Int { ref.prefix { $0.isLetter }.uppercased().unicodeScalars.reduce(0) { $0 * 26 + Int($1.value) - 64 } - 1 }

        func parser(_ p: XMLParser, didStartElement e: String, namespaceURI: String?, qualifiedName: String?, attributes a: [String: String]) {
            switch e {
            case "row": row = []
            case "c": col = a["r"].map(Self.column) ?? row.count; type = a["t"] ?? "n"; style = Int(a["s"] ?? "0") ?? 0; text = ""
            case "v", "t": inValue = true
            default: break
            }
        }
        func parser(_ p: XMLParser, foundCharacters s: String) { if inValue { text += s } }
        func parser(_ p: XMLParser, didEndElement e: String, namespaceURI: String?, qualifiedName: String?) {
            switch e {
            case "v", "t": inValue = false
            case "c":
                var v = text
                if type == "s", let i = Int(text), i < strings.count { v = strings[i] }
                else if type == "n", dateStyles.contains(style), let n = Double(text) { v = XLSX.date(serial: n) }
                else if type == "b" { v = text == "1" ? "TRUE" : "FALSE" }
                while row.count < col { row.append("") }
                if col < row.count { row[col] = v } else { row.append(v) }
            case "row": rows.append(row)
            default: break
            }
        }
    }
}

extension Data {
    func u16(_ i: Int) -> UInt16 { UInt16(self[startIndex + i]) | UInt16(self[startIndex + i + 1]) << 8 }
    func u32(_ i: Int) -> UInt32 { UInt32(u16(i)) | UInt32(u16(i + 2)) << 16 }
}
