import SwiftUI
import PDFKit
import Vision
import JadeCore

/// Text out of a PDF or an image, entirely on the phone: PDFKit for a PDF's own text,
/// Vision OCR for scans and photos. Shared by statement import (B4) and receipts (B5);
/// nothing here touches the network.
enum OnDeviceText {
    /// `extractFileText`: a PDF's own text, or OCR when it has almost none (a scan);
    /// an image is OCR'd. Nothing here touches the network.
    static func text(from url: URL) async throws -> String {
        if url.pathExtension.lowercased() == "pdf" {
            guard let pdf = PDFDocument(url: url) else { throw CloudError.server(String(localized: "That PDF could not be opened.")) }
            let text = pdf.string ?? ""
            if text.filter({ !$0.isWhitespace }).count >= 80 { return text }
            var out = ""
            for i in 0..<min(pdf.pageCount, 10) {
                guard let page = pdf.page(at: i), let img = cgImage(page) else { continue }
                out += try ocr(img) + "\n"
            }
            return out
        }
        guard let src = CGImageSourceCreateWithURL(url as CFURL, nil), let img = CGImageSourceCreateImageAtIndex(src, 0, nil) else {
            throw CloudError.server(String(localized: "That image could not be opened."))
        }
        return try ocr(img)
    }

    static func cgImage(_ page: PDFPage) -> CGImage? {
        let box = page.bounds(for: .mediaBox)
        let size = CGSize(width: box.width * 2, height: box.height * 2)
        #if canImport(UIKit)
        return page.thumbnail(of: size, for: .mediaBox).cgImage
        #else
        return page.thumbnail(of: size, for: .mediaBox).cgImage(forProposedRect: nil, context: nil, hints: nil)
        #endif
    }

    /// Vision text recognition, rebuilt into lines top to bottom so a statement row stays one line.
    static func ocr(_ image: CGImage) throws -> String {
        let req = VNRecognizeTextRequest()
        req.recognitionLevel = .accurate
        req.recognitionLanguages = ["de-DE", "en-US"]
        try VNImageRequestHandler(cgImage: image).perform([req])
        let obs = (req.results ?? []).sorted { $0.boundingBox.midY > $1.boundingBox.midY }
        var lines: [[VNRecognizedTextObservation]] = []
        for o in obs {
            if let last = lines.last?.first, abs(last.boundingBox.midY - o.boundingBox.midY) < o.boundingBox.height / 2 {
                lines[lines.count - 1].append(o)
            } else { lines.append([o]) }
        }
        return lines.map { $0.sorted { $0.boundingBox.minX < $1.boundingBox.minX }
            .compactMap { $0.topCandidates(1).first?.string }.joined(separator: "  ") }.joined(separator: "\n")
    }
}
