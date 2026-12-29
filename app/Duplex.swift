// SPDX-License-Identifier: GPL-2.0-or-later
// Modified 2026-12-29 by mirkotomasek for the Canon MF4500 series.
// Canon MF4500 Print & Scan: two one-sided feeder scans of a stack of two-sided
// sheets → one PDF. What the Two-Sided Scan window (TwoSided.swift) shares with
// the helper that does the merge, duplexmerge (tools/duplexmerge.swift).
//
// The MF4700's feeder scans one side of each sheet. For both sides, scan the
// stack, turn it over, put it back in the feeder and scan it again: the second
// scan has the back sides, last sheet first. The pages go in reading order
// (front 1, back 1, front 2, back 2, ...) into a new PDF next to the first scan.

import Foundation
import PDFKit

enum Duplex {
    /// What to do with the back sides (duplexmerge --rotate): what their text says,
    /// keep them, turn them 180°.
    enum Rotation: String { case auto, keep = "0", turn = "180" }

    enum Failure: LocalizedError {
        case unreadable(URL), locked(URL), empty(URL)
        case pageCounts(fronts: Int, backs: Int)
        case cannotWrite(URL, String)

        var errorDescription: String? {
            switch self {
            case .unreadable(let url): return "“\(url.lastPathComponent)” is not a PDF"
            case .locked(let url): return "“\(url.lastPathComponent)” is password protected"
            case .empty(let url): return "“\(url.lastPathComponent)” has no pages"
            case .pageCounts(let fronts, let backs):
                return "The front pass has \(Duplex.pages(fronts)), the back pass \(Duplex.pages(backs))"
            case .cannotWrite(let url, let why): return "Cannot save “\(url.lastPathComponent)”: \(why)"
            }
        }

        var recoverySuggestion: String? {
            guard case .pageCounts = self else { return nil }
            return "Each sheet needs a front and a back. Was a sheet skipped or pulled in twice?"
        }
    }

    static func pages(_ n: Int) -> String { n == 1 ? "1 page" : "\(n) pages" }

    static func created(_ url: URL) -> Date {
        (try? url.resourceValues(forKeys: [.creationDateKey]).creationDate) ?? .distantPast
    }

    /// Two scans as (front pass, back pass): the fronts are scanned first.
    static func inScanOrder(_ a: URL, _ b: URL) -> (fronts: URL, backs: URL) {
        created(a) <= created(b) ? (a, b) : (b, a)
    }

    static func load(_ url: URL) throws -> PDFDocument {
        guard let doc = PDFDocument(url: url) else { throw Failure.unreadable(url) }
        guard !doc.isLocked else { throw Failure.locked(url) }
        guard doc.pageCount > 0 else { throw Failure.empty(url) }
        return doc
    }

    /// "<fronts> two-sided.pdf" next to the fronts, else "... two-sided 2.pdf", ...:
    /// nothing is overwritten.
    static func output(for fronts: URL) -> URL {
        let folder = fronts.deletingLastPathComponent()
        let stem = fronts.deletingPathExtension().lastPathComponent + " two-sided"
        var url = folder.appendingPathComponent("\(stem).pdf"), n = 2
        while FileManager.default.fileExists(atPath: url.path) {
            url = folder.appendingPathComponent("\(stem) \(n).pdf")
            n += 1
        }
        return url
    }
}
