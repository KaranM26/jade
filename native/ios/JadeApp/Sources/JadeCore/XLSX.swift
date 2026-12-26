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
    public enum Failure: Error { case notXLSX, unsupported(String), tooLarge }

    /// D9 (pilot fixes group 2): a damaged or hostile file is refused, never a crash. Every read of the zip is
    /// bounds-checked, and these caps keep a small file from unpacking into gigabytes. A bank statement is far
    /// below all of them.
    public static let maxFile = 20 << 20, maxPart = 64 << 20, maxTotal = 128 << 20
    public static let maxEntries = 10_000, maxRows = 100_000, maxColumns = 1_000, maxCells = 1_000_000

    public static func rows(_ data: Data) throws -> [[String]] {
        guard data.count <= maxFile else { throw Failure.tooLarge }
        let zip = try entries(data)
        var unpacked = 0
        func file(_ name: String) throws -> Data? {
            guard let e = zip[name] else { return nil }
            guard e.size <= maxPart, unpacked + e.size <= maxTotal else { throw Failure.tooLarge }
            unpacked += e.size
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
        let parser = SheetParser(strings: strings, dateStyles: dateStyles)
        let rows = parser.parse(sheet)
        if parser.overLimit { throw Failure.tooLarge }
        return rows
            .filter { $0.contains { !$0.trimmingCharacters(in: .whitespaces).isEmpty } }
    }

    // MARK: zip

    struct Entry {
        let method: UInt16, compressed: Int, size: Int, localOffset: Int
        func read(_ d: Data) throws -> Data {
            guard try d.le32(localOffset) == 0x04034b50 else { throw Failure.notXLSX }
            let start = localOffset + 30 + Int(try d.le16(localOffset + 26)) + Int(try d.le16(localOffset + 28))
            let raw = try d.slice(start, compressed)
            switch method {
            case 0: return raw
            case 8:
                if size == 0 { return Data() }
                guard compressed > 0 else { throw Failure.notXLSX }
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
                .first(where: { (try? d.le32($0)) == 0x06054b50 }) else { throw Failure.notXLSX }
        var p = Int(try d.le32(eocd + 16)), out: [String: Entry] = [:]
        let count = Int(try d.le16(eocd + 10))
        guard count <= maxEntries else { throw Failure.tooLarge }
        for _ in 0..<count {
            guard try d.le32(p) == 0x02014b50 else { throw Failure.notXLSX }
            let nameLen = Int(try d.le16(p + 28)), extra = Int(try d.le16(p + 30)), comment = Int(try d.le16(p + 32))
            let name = String(decoding: try d.slice(p + 46, nameLen), as: UTF8.self)
            out[name] = Entry(method: try d.le16(p + 10), compressed: Int(try d.le32(p + 20)), size: Int(try d.le32(p + 24)), localOffset: Int(try d.le32(p + 42)))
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
        // a serial outside year 1900-9999 is not a date (and Int() of a huge one would trap)
        guard serial.isFinite, (0...2_958_465).contains(serial) else { return String(serial) }
        return CalendarDay(serial: CalendarDay(year: 1899, month: 12, day: 30).serial + Int(serial.rounded(.down))).iso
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
        /// A sheet past maxRows / maxColumns: parsing stops and the file is refused.
        var overLimit = false, cells = 0
        init(strings: [String], dateStyles: Set<Int>) { self.strings = strings; self.dateStyles = dateStyles }

        func parse(_ xml: Data) -> [[String]] { let p = XMLParser(data: xml); p.delegate = self; p.parse(); return rows }

        /// "AB12" → 27 (zero-based column), so a skipped cell leaves a gap, not a shift.
        /// Nil for anything that is not A-Z letters within Excel's 16,384 columns (a long or non-Latin
        /// reference would overflow or go negative).
        static func column(_ ref: String) -> Int? {
            let letters = ref.prefix { $0.isLetter }.uppercased().unicodeScalars
            guard !letters.isEmpty, letters.count <= 3, letters.allSatisfy({ (65...90).contains($0.value) }) else { return nil }
            return letters.reduce(0) { $0 * 26 + Int($1.value) - 64 } - 1
        }

        func parser(_ p: XMLParser, didStartElement e: String, namespaceURI: String?, qualifiedName: String?, attributes a: [String: String]) {
            switch e {
            case "row": row = []
            case "c": col = a["r"].flatMap(Self.column) ?? row.count
                cells += 1
                if col >= XLSX.maxColumns || cells > XLSX.maxCells { overLimit = true; p.abortParsing(); return }
                type = a["t"] ?? "n"; style = Int(a["s"] ?? "0") ?? 0; text = ""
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
                if type == "s", let i = Int(text), strings.indices.contains(i) { v = strings[i] }
                else if type == "n", dateStyles.contains(style), let n = Double(text) { v = XLSX.date(serial: n) }
                else if type == "b" { v = text == "1" ? "TRUE" : "FALSE" }
                while row.count < col { row.append("") }
                if col < row.count { row[col] = v } else { row.append(v) }
            case "row":
                rows.append(row)
                if rows.count > XLSX.maxRows { overLimit = true; p.abortParsing() }
            default: break
            }
        }
    }
}

extension Data {
    /// Little-endian reads and slices that throw instead of trapping when a damaged file points past its end.
    func le16(_ i: Int) throws -> UInt16 {
        guard i >= 0, i <= count - 2 else { throw XLSX.Failure.notXLSX }
        return UInt16(self[startIndex + i]) | UInt16(self[startIndex + i + 1]) << 8
    }
    func le32(_ i: Int) throws -> UInt32 { UInt32(try le16(i)) | UInt32(try le16(i + 2)) << 16 }
    func slice(_ from: Int, _ length: Int) throws -> Data {
        guard from >= 0, length >= 0, from <= count - length else { throw XLSX.Failure.notXLSX }
        return subdata(in: startIndex + from ..< startIndex + from + length)
    }
}
