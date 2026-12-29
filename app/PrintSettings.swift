// SPDX-License-Identifier: GPL-2.0-or-later
// Canon MF4500 Print & Scan: settings with no place in an AirPrint print dialog.
// Copyright (C) 2026 mirkotomasek
//
// Kept in the user defaults and written to a small file that the encoder reads at the
// start of every job (UFR2LT_SETTINGS), so a change applies from the next print.

import AppKit

enum PrintSettings {
    /// Canon's "Reduce Blurring/Smudging", in its driver's words.
    static let blurring = ["Strongly Reduce Blurring", "Moderately Reduce Blurring", "Standard",
                           "Moderately Reduce Smudging", "Strongly Reduce Smudging"]
    static let normalLines = 0, barcode = 1, whiteGap = 3

    private static let defaults = UserDefaults.standard
    static var specialMode: Int {
        get { (defaults.object(forKey: "SpecialPrintMode") as? Int).flatMap { blurring.indices.contains($0) ? $0 : nil } ?? 2 }
        set { defaults.set(newValue, forKey: "SpecialPrintMode"); save() }
    }
    static var lineMode: Int {
        get { defaults.integer(forKey: "LineMode") }
        set { defaults.set(newValue, forKey: "LineMode"); save() }
    }
    static var tonerSave: Bool {
        get { defaults.bool(forKey: "TonerSave") }
        set { defaults.set(newValue, forKey: "TonerSave"); save() }
    }
    /// Millimetres the print is moved right (x) and down (y).
    static var offset: (x: Double, y: Double) {
        get { (defaults.double(forKey: "OffsetX"), defaults.double(forKey: "OffsetY")) }
        set { defaults.set(newValue.x, forKey: "OffsetX"); defaults.set(newValue.y, forKey: "OffsetY"); save() }
    }

    static var fileURL: URL { Bridge.shared.support.appendingPathComponent("print-settings") }

    static func save() {
        let text = String(format: "special-print-mode %d\nline-mode %d\ntoner-save %d\noffset-x-mm %.2f\noffset-y-mm %.2f\n",
                          locale: Locale(identifier: "en_US_POSIX"),
                          specialMode, lineMode, tonerSave ? 1 : 0, offset.x, offset.y)
        do { try text.write(to: fileURL, atomically: true, encoding: .utf8) }
        catch { Bridge.shared.note(.error, "Could not save the print settings: \(error.localizedDescription)") }
    }

    /// Asks for the page offset.
    static func editOffset() {
        let alert = NSAlert()
        alert.messageText = "Page Alignment"
        alert.informativeText = "How far to move the print on the paper, in millimetres (up to 20). "
            + "If prints sit 3 mm too far right, enter 3 for Left."
        let left = NSTextField(string: format(-offset.x)), up = NSTextField(string: format(-offset.y))
        let grid = NSGridView(views: [[NSTextField(labelWithString: "Left:"), left, NSTextField(labelWithString: "mm (negative = right)")],
                                      [NSTextField(labelWithString: "Up:"), up, NSTextField(labelWithString: "mm (negative = down)")]])
        grid.column(at: 0).xPlacement = .trailing
        for f in [left, up] { f.widthAnchor.constraint(equalToConstant: 60).isActive = true }
        grid.frame = NSRect(origin: .zero, size: grid.fittingSize)
        alert.accessoryView = grid
        alert.addButton(withTitle: "Save")
        alert.addButton(withTitle: "Cancel")
        alert.window.initialFirstResponder = left
        NSApp.activate(ignoringOtherApps: true)
        while alert.runModal() == .alertFirstButtonReturn {
            if let l = parse(left.stringValue), let u = parse(up.stringValue), abs(l) <= 20, abs(u) <= 20 {
                offset = (x: -l, y: -u)
                return
            }
            NSSound.beep()
        }
    }

    /// Accepts a decimal comma as well as a point.
    static func parse(_ s: String) -> Double? {
        let t = s.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: ",", with: ".")
        return t.isEmpty ? 0 : Double(t).flatMap { $0.isFinite ? $0 : nil }
    }

    private static func format(_ v: Double) -> String { v == 0 ? "0" : String(format: "%g", v) }

    static func menu(_ add: (NSMenu, String, Bool, @escaping () -> Void) -> Void) -> NSMenu {
        let m = NSMenu()
        add(m, "Toner Save for All Jobs", tonerSave) { tonerSave.toggle() }
        m.addItem(.separator())
        for (i, title) in blurring.enumerated() { add(m, title, specialMode == i) { specialMode = i } }
        m.addItem(.separator())
        add(m, "Improve Barcode Printing", lineMode == barcode) { lineMode = lineMode == barcode ? normalLines : barcode }
        add(m, "Improve White Specks on Outlines", lineMode == whiteGap) { lineMode = lineMode == whiteGap ? normalLines : whiteGap }
        m.addItem(.separator())
        add(m, "Page Alignment…", offset.x != 0 || offset.y != 0) { editOffset() }
        return m
    }
}
