// SPDX-License-Identifier: GPL-2.0-or-later
// duplexmerge: two one-sided feeder scans of a stack of two-sided sheets → one PDF,
// "<first scan> two-sided.pdf" next to the first scan (see app/Duplex.swift). On
// the command line, and as the helper of the app's Two-Sided Scan window, which
// runs it for each merge so that Vision's text recognition (some 250 MB) never
// stays in the app.
//
//   duplexmerge [-o out.pdf] [--rotate auto|0|180] [--trash] [scan1.pdf scan2.pdf]
//   duplexmerge --warm-up     load the text recognition, so that the next run is quick
//
// Of the two scans, the earlier one (by creation date) is the fronts; with
// --as-given the first named. Without files: the two newest scans the app saved
// on the Desktop. The pages are copied, not re-encoded; the scans are left as they
// are, or with --trash moved to the Trash.
//
// A stack turned over top to bottom, rather than like a book page, gives back
// sides that are upside down. Their text (Vision) says so, and they are turned
// right way up (the pages' rotation, lossless); --rotate 0 or 180 turns them that
// much instead.
//
// --report prints one line for the app: "COMBINED <pages> <turned 0|1> <unsure 0|1>".
// Exit codes: 0 written, 1 other errors, 3 the scans have different page counts,
// 4 the PDF could not be written.

import Foundation
import PDFKit
import Vision

extension Duplex {
    struct Combined {
        let pages: Int
        let turned: Bool                         // the back sides were turned 180°
        let unsure: Bool                         // auto, and their text did not say which way up: kept
    }

    /// Writes the fronts and the backs, interleaved, to `target` (replacing it).
    static func combine(fronts: URL, backs: URL, rotation: Rotation = .auto, to target: URL) throws -> Combined {
        let doc = try load(fronts), backDoc = try load(backs)
        let n = doc.pageCount
        guard backDoc.pageCount == n else { throw Failure.pageCounts(fronts: n, backs: backDoc.pageCount) }
        var turn = rotation == .turn, unsure = false
        if rotation == .auto {
            let flipped = upsideDown(backDoc)
            turn = flipped == true
            unsure = flipped == nil
        }
        // front 1, back 1, front 2, back 2, ...: the backs were scanned last sheet first
        for i in 0..<n {
            guard let back = backDoc.page(at: n - 1 - i)?.copy() as? PDFPage else { throw Failure.unreadable(backs) }
            if turn { back.rotation = (back.rotation + 180) % 360 }
            doc.insert(back, at: 2 * i + 1)
        }
        try write(doc, pages: 2 * n, to: target)
        return Combined(pages: 2 * n, turned: turn, unsure: unsure)
    }

    /// Written next to the target, then moved: an interrupted save leaves no half PDF.
    static func write(_ doc: PDFDocument, pages: Int, to target: URL) throws {
        let fm = FileManager.default
        let draft = target.deletingLastPathComponent().appendingPathComponent(".\(target.lastPathComponent).partial")
        try? fm.removeItem(at: draft)
        guard doc.write(to: draft), PDFDocument(url: draft)?.pageCount == pages else {
            try? fm.removeItem(at: draft)
            let folder = target.deletingLastPathComponent()
            throw Failure.cannotWrite(target, fm.isWritableFile(atPath: folder.path)
                                      ? "the PDF could not be written" : "no permission to write in “\(folder.lastPathComponent)”")
        }
        do {
            if fm.fileExists(atPath: target.path) { _ = try fm.replaceItemAt(target, withItemAt: draft) }
            else { try fm.moveItem(at: draft, to: target) }
        } catch {
            try? fm.removeItem(at: draft)
            throw Failure.cannotWrite(target, error.localizedDescription)
        }
    }

    // MARK: - Which way up

    /// Whether the pages are upside down, from the text of up to 5 of them spread
    /// through the scan; nil if there is too little text, or it reads both ways.
    static func upsideDown(_ doc: PDFDocument) -> Bool? {
        var upright = 0, flipped = 0
        let n = doc.pageCount, k = min(n, 5)
        for i in 0..<k {
            guard let page = doc.page(at: i * n / k) else { continue }
            let d = readingDirection(page)
            upright += d.upright
            flipped += d.upsideDown
        }
        if upright + flipped < 40 { return nil }
        if flipped > 3 * upright { return true }
        if upright > 3 * flipped { return false }
        return nil
    }

    /// Characters of the page's text in lines that read left to right, and right to
    /// left. Vision reads text whichever way up it is and gives each line's corners
    /// in reading order, so a line that reads right to left is upside down. (Only
    /// the accurate level does: the fast one says left to right for everything.)
    static func readingDirection(_ page: PDFPage) -> (upright: Int, upsideDown: Int) {
        guard let image = render(page, dpi: 150) else { return (0, 0) }
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.usesLanguageCorrection = false
        try? VNImageRequestHandler(cgImage: image).perform([request])
        var upright = 0, upsideDown = 0
        for line in request.results ?? [] {
            guard let text = line.topCandidates(1).first, text.string.count >= 4, text.confidence > 0.3,
                  let box = try? text.boundingBox(for: text.string.startIndex..<text.string.endIndex)
            else { continue }
            let dx = (box.topRight.x - box.topLeft.x) * CGFloat(image.width)
            let dy = (box.topRight.y - box.topLeft.y) * CGFloat(image.height)
            guard abs(dx) > abs(dy) else { continue }    // reads up or down: a landscape page
            if dx > 0 { upright += text.string.count } else { upsideDown += text.string.count }
        }
        return (upright, upsideDown)
    }

    /// The page as it shows (rotation included), in gray, at most 3000 pixels a side.
    static func render(_ page: PDFPage, dpi: CGFloat) -> CGImage? {
        let box = page.bounds(for: .mediaBox)
        let size = page.rotation % 180 == 0 ? box.size : CGSize(width: box.height, height: box.width)
        let scale = min(dpi / 72, 3000 / max(size.width, size.height, 1))
        let w = Int(size.width * scale), h = Int(size.height * scale)
        guard w > 0, h > 0,
              let c = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0,
                                space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue)
        else { return nil }
        c.setFillColor(gray: 1, alpha: 1)
        c.fill(CGRect(x: 0, y: 0, width: w, height: h))
        c.scaleBy(x: scale, y: scale)
        page.draw(with: .mediaBox, to: c)
        return c.makeImage()
    }

    /// Vision loads its text recognition the first time it is used, which takes
    /// 10–25 seconds after a few minutes unused; macOS then keeps it ready for other
    /// processes for a while. Read a line of text to get it loaded.
    static func warmUp() {
        let text = NSAttributedString(string: "Two-sided scan, front and back",
                                      attributes: [.font: NSFont.systemFont(ofSize: 28)])
        let image = NSImage(size: NSSize(width: 520, height: 80), flipped: false) { rect in
            NSColor.white.setFill()
            rect.fill()
            text.draw(at: NSPoint(x: 12, y: 24))
            return true
        }
        if let page = PDFPage(image: image) { _ = readingDirection(page) }
    }
}

@main
enum DuplexMerge {
    static let usage = """
        usage: duplexmerge [-o out.pdf] [--rotate auto|0|180] [--as-given] [--trash] [--report] [scan1.pdf scan2.pdf]
               duplexmerge --warm-up
        """

    static func fail(_ message: String, status: Int32 = 1) -> Never {
        FileHandle.standardError.write(Data("duplexmerge: \(message)\n".utf8))
        exit(status)
    }

    /// The app's scans on the Desktop ("Scan 2026-11-01 at 14.36.43.pdf", or "... 2.pdf"
    /// for a second one in the same second), oldest first.
    static func desktopScans() -> [URL] {
        let desktop = FileManager.default.urls(for: .desktopDirectory, in: .userDomainMask)[0]
        let all = (try? FileManager.default.contentsOfDirectory(at: desktop, includingPropertiesForKeys: [.creationDateKey])) ?? []
        return all.filter {
            $0.lastPathComponent.range(of: #"^Scan \d{4}-\d\d-\d\d at \d\d\.\d\d\.\d\d( \d+)?\.pdf$"#,
                                       options: .regularExpression) != nil
        }.sorted { Duplex.created($0) < Duplex.created($1) }
    }

    static func main() {
        var output: URL?, rotation = Duplex.Rotation.auto, asGiven = false, trash = false, report = false
        var files: [URL] = []
        var args = CommandLine.arguments.dropFirst()
        while let a = args.popFirst() {
            switch a {
            case "-o":
                guard let v = args.popFirst() else { fail(usage) }
                output = URL(fileURLWithPath: v)
            case "--rotate":
                guard let v = args.popFirst().flatMap(Duplex.Rotation.init(rawValue:)) else { fail(usage) }
                rotation = v
            case "--as-given": asGiven = true
            case "--trash": trash = true
            case "--report": report = true
            case "--warm-up": Duplex.warmUp(); exit(0)
            case "-h", "--help": print(usage); exit(0)
            default:
                if a.hasPrefix("-") { fail(usage) }
                files.append(URL(fileURLWithPath: a))
            }
        }
        if files.isEmpty {
            files = Array(desktopScans().suffix(2))
            guard files.count == 2 else { fail("there are not two scans on the Desktop; name the two PDFs") }
        }
        guard files.count == 2 else { fail(usage) }
        for url in files where !FileManager.default.fileExists(atPath: url.path) { fail("no such file: \(url.path)") }

        let (fronts, backs) = asGiven ? (files[0], files[1]) : Duplex.inScanOrder(files[0], files[1])
        let target = output ?? Duplex.output(for: fronts)
        guard target.standardizedFileURL != fronts.standardizedFileURL,
              target.standardizedFileURL != backs.standardizedFileURL else { fail("the output would replace a scan") }
        let combined: Duplex.Combined
        do {
            combined = try Duplex.combine(fronts: fronts, backs: backs, rotation: rotation, to: target)
        } catch let error as Duplex.Failure {
            switch error {
            case .pageCounts(let f, let b):
                fail("\(fronts.lastPathComponent) has \(Duplex.pages(f)), \(backs.lastPathComponent) \(b): "
                     + "each sheet needs a front and a back. Was a sheet skipped or pulled in twice?", status: 3)
            case .cannotWrite: fail(error.localizedDescription, status: 4)
            default: fail(error.localizedDescription)
            }
        } catch {
            fail(error.localizedDescription)
        }

        if report {
            print("COMBINED \(combined.pages) \(combined.turned ? 1 : 0) \(combined.unsure ? 1 : 0)")
        } else {
            let backsNote = combined.turned ? (rotation == .auto ? ", upside down: turned right way up" : ", turned right way up")
                : combined.unsure ? ", not turned: too little text to tell which way up (--rotate 180 turns them)" : ""
            print("\(target.path): \(combined.pages) pages")
            print("  fronts: \(fronts.lastPathComponent)")
            print("  backs:  \(backs.lastPathComponent) (last sheet first\(backsNote))")
        }
        if trash {
            for url in [fronts, backs] {
                do { try FileManager.default.trashItem(at: url, resultingItemURL: nil) }
                catch { fail("cannot move \(url.lastPathComponent) to the Trash: \(error.localizedDescription)") }
            }
            if !report { print("  both scans moved to the Trash") }
        }
    }
}
