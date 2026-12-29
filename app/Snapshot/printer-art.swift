// SPDX-License-Identifier: GPL-2.0-or-later
// Draws the app's printer picture: a generic multifunction printer seen from the front,
// made of plain shapes. It is not based on any manufacturer's artwork.
// Usage: swift app/Snapshot/printer-art.swift app/Resources   (then make-icon.sh)
import AppKit

func render(_ px: Int, to path: String) {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: px, pixelsHigh: px, bitsPerSample: 8, samplesPerPixel: 4,
                               hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    let t = NSAffineTransform(); t.scale(by: CGFloat(px) / 1024); t.concat()

    func c(_ hex: Int, _ a: CGFloat = 1) -> NSColor {
        NSColor(srgbRed: CGFloat(hex >> 16 & 255) / 255, green: CGFloat(hex >> 8 & 255) / 255, blue: CGFloat(hex & 255) / 255, alpha: a)
    }
    func box(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ r: CGFloat, _ top: Int, _ bottom: Int) {
        let p = NSBezierPath(roundedRect: NSRect(x: x, y: y, width: w, height: h), xRadius: r, yRadius: r)
        NSGradient(starting: c(top), ending: c(bottom))!.draw(in: p, angle: -90)
        c(0xffffff, 0.10).setStroke(); p.lineWidth = 3; p.stroke()
    }
    box(250, 800, 524, 70, 26, 0x8792a6, 0x5d687c)       // document feeder
    box(310, 846, 404, 26, 13, 0xf4f6fa, 0xd5dae4)       // sheet in the feeder
    box(150, 700, 724, 112, 34, 0x78839a, 0x4e586b)      // scanner lid
    box(120, 180, 784, 540, 48, 0x434c5e, 0x232935)      // body
    box(170, 570, 684, 112, 24, 0x2b313e, 0x1b202a)      // control panel
    box(204, 594, 190, 64, 12, 0x9fd8ff, 0x4d9fe0)       // display
    for i in 0..<4 { box(440 + CGFloat(i) * 62, 608, 36, 36, 18, 0x6a7488, 0x4c5567) }
    box(748, 600, 52, 52, 26, 0x5fe39a, 0x2fae68)        // start button
    box(210, 400, 604, 120, 20, 0x0c0f15, 0x161b24)      // output slot
    box(290, 414, 444, 84, 8, 0xffffff, 0xdfe4ed)        // printed page
    for (i, w) in [300, 360, 220].enumerated() { box(326, 470 - CGFloat(i) * 20, CGFloat(w), 7, 3, 0x9aa5b8, 0x9aa5b8) }
    box(170, 214, 684, 140, 24, 0x394152, 0x272d3a)      // paper drawer
    box(432, 268, 160, 26, 13, 0x12161e, 0x1b202a)       // its handle
    box(200, 150, 90, 34, 12, 0x232935, 0x171b23)        // feet
    box(734, 150, 90, 34, 12, 0x232935, 0x171b23)
    try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: path))
}

let dir = CommandLine.arguments[1]
render(1024, to: dir + "/printer-large.png")
render(512, to: dir + "/printer.png")
