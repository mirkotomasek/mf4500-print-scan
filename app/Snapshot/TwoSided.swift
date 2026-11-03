// SPDX-License-Identifier: GPL-2.0-or-later
// The Two-Sided Scan window in typical states, for app/Snapshot.

import AppKit
import SwiftUI

@MainActor
enum TwoSidedSnapshots {
    /// A made-up scanned page: a letterhead and lines of text.
    static func page(_ seed: Int) -> NSImage {
        NSImage(size: NSSize(width: 210, height: 297), flipped: true) { r in
            NSColor(white: 0.985, alpha: 1).setFill()
            r.fill()
            NSColor(red: 0.20, green: 0.42, blue: 0.70, alpha: 1).setFill()
            NSRect(x: 18, y: 18, width: 34, height: 12).fill()
            NSColor(white: 0.55, alpha: 1).setFill()
            var y: CGFloat = 52
            for i in 0..<26 {
                let w = CGFloat(120 + (i * 37 + seed * 13) % 54)
                NSRect(x: 18, y: y, width: i % 7 == 6 ? 60 : w, height: 3).fill()
                y += i % 7 == 6 ? 12 : 8
            }
            return true
        }
    }

    static func render(to out: String) {
        let front = TwoSidedModel.Scan(name: "Scan 2026-11-01 at 14.36.43.pdf", pages: 30,
                                       scanned: "Today at 14:36", thumbnail: page(1))
        let back = TwoSidedModel.Scan(name: "Scan 2026-11-01 at 14.42.54.pdf", pages: 30,
                                      scanned: "Today at 14:42", thumbnail: page(2))
        var empty = TwoSidedModel()
        var half = TwoSidedModel()
        half.front = front
        half.target = .back
        var combining = TwoSidedModel()
        combining.front = front
        combining.back = back
        combining.status = .combining
        var saved = combining
        saved.status = .saved(name: "Scan 2026-11-01 at 14.36.43 two-sided.pdf", pages: 60,
                              backs: "back sides were upside down: turned right way up", unsure: false)
        var unsure = combining
        unsure.status = .saved(name: "Scan 2026-11-01 at 14.36.43 two-sided.pdf", pages: 60,
                               backs: "could not tell which way up the back sides are: kept as scanned", unsure: true)
        var mismatch = combining
        mismatch.back?.pages = 29
        mismatch.status = .failed(title: "The front pass has 30 pages, the back pass 29 pages",
                                  detail: "Each sheet needs a front and a back. Was a sheet skipped or pulled in twice?")
        empty.target = nil
        for (name, model) in [("two-sided-empty", empty), ("two-sided-half", half), ("two-sided-combining", combining),
                              ("two-sided-saved", saved), ("two-sided-unsure", unsure), ("two-sided-mismatch", mismatch)] {
            let renderer = ImageRenderer(content: TwoSidedView(model: model, animate: false, live: false)
                .frame(width: TwoSidedView.size.width, height: TwoSidedView.size.height))
            renderer.scale = 2
            guard let image = renderer.cgImage,
                  let png = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]) else {
                print("cannot render \(name)")
                continue
            }
            try? png.write(to: URL(fileURLWithPath: "\(out)/\(name).png"))
            print("\(out)/\(name).png")
        }
    }
}
