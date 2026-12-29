// SPDX-License-Identifier: GPL-2.0-or-later
// Modified 2026-12-29 by mirkotomasek for the Canon MF4500 series.
// Canon MF4500 Print & Scan: the Two-Sided Scan window's views, on the panel's
// dark stage (Style.swift): how to scan a stack in two feeder passes on top, a
// drop zone for each pass below, then what became of them. Views take a
// TwoSidedModel, so they render without files (app/Snapshot).

import AppKit
import SwiftUI
import UniformTypeIdentifiers

struct TwoSidedModel: Equatable {
    enum Pass: Equatable { case front, back }

    struct Scan: Equatable {
        var name: String
        var pages: Int
        var scanned: String                      // "1 Nov 2026 at 14:36"
        var thumbnail: NSImage?                  // its first page
    }

    enum Status: Equatable {
        case waiting
        case combining
        case saved(name: String, pages: Int, backs: String, unsure: Bool)
        case failed(title: String, detail: String, canSaveAs: Bool = false)
    }

    var front: Scan?
    var back: Scan?
    var status = Status.waiting
    var target: Pass?                            // a drag is over this pass (snapshots)

    subscript(pass: Pass) -> Scan? { pass == .front ? front : back }
}

struct TwoSidedActions {
    var drop: (TwoSidedModel.Pass?, [URL]) -> Void = { _, _ in }
    var choose: (TwoSidedModel.Pass?) -> Void = { _ in }
    var remove: (TwoSidedModel.Pass) -> Void = { _ in }
    var swap: () -> Void = {}
    var turnBacks: () -> Void = {}
    var open: () -> Void = {}
    var showInFinder: () -> Void = {}
    var saveAs: () -> Void = {}
}

struct TwoSidedView: View {
    var model: TwoSidedModel
    var actions = TwoSidedActions()
    var animate = true
    var live = true                              // takes drops (ImageRenderer cannot draw drop targets)

    static let size = CGSize(width: 800, height: 620)

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HowTo()
                .padding(.horizontal, 40)
                .padding(.top, 50)
            HStack(spacing: 16) {
                PassZone(pass: .front, scan: model.front, targeted: model.target == .front, live: live, actions: actions)
                PassZone(pass: .back, scan: model.back, targeted: model.target == .back, live: live, actions: actions)
            }
            .overlay {
                if model.front != nil && model.back != nil && model.status != .combining {
                    SwapButton(action: actions.swap)
                }
            }
            .padding(.horizontal, 28)
            .padding(.top, 26)
            StatusLine(model: model, actions: actions, animate: animate)
                .frame(height: 76)
                .padding(.horizontal, 40)
        }
        .frame(width: Self.size.width, height: Self.size.height)
        .background {
            LinearGradient(colors: [Palette.top, Palette.bottom], startPoint: .topLeading, endPoint: .bottomTrailing)
        }
        // dropped anywhere else: both scans, or the pass still empty
        .dropTarget(live, isTargeted: nil) { actions.drop(nil, $0) }
        .environment(\.colorScheme, .dark)
    }
}

extension View {
    /// Takes dropped files when `live`.
    @ViewBuilder
    func dropTarget(_ live: Bool, isTargeted: Binding<Bool>?, perform: @escaping ([URL]) -> Void) -> some View {
        if live {
            onDrop(of: [.fileURL], isTargeted: isTargeted) { droppedFiles($0, then: perform) }
        } else {
            self
        }
    }
}

/// The files of a drop, in the order given, on the main queue.
func droppedFiles(_ providers: [NSItemProvider], then done: @escaping ([URL]) -> Void) -> Bool {
    guard !providers.isEmpty else { return false }
    var urls = [URL?](repeating: nil, count: providers.count)
    let group = DispatchGroup()
    for (i, provider) in providers.enumerated() {
        group.enter()
        _ = provider.loadObject(ofClass: URL.self) { url, _ in
            DispatchQueue.main.async {
                urls[i] = url
                group.leave()
            }
        }
    }
    group.notify(queue: .main) { done(urls.compactMap { $0 }) }
    return true
}

// MARK: - How to

struct HowTo: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 9) {
                Text("FEEDER").foregroundStyle(Palette.label)
                Text("TWO-SIDED SCAN").foregroundStyle(Palette.primary)
            }
            .font(.system(size: 11, weight: .semibold))
            .tracking(2.6)

            Text("Both sides of a stack, in two passes")
                .font(.system(size: 22, weight: .semibold))
                .foregroundStyle(Palette.primary)
                .padding(.top, 14)

            VStack(alignment: .leading, spacing: 9) {
                Step(number: 1, text: "Put the stack in the feeder face up and scan it: **SCAN → Computer** on the printer.")
                Step(number: 2, text: "Turn the whole stack over, keeping its order, put it back in the feeder and scan it again.")
                Step(number: 3, text: "Drop the two PDFs below. They are combined page by page, and the result opens in Preview.")
            }
            .padding(.top, 16)
        }
    }
}

struct Step: View {
    var number: Int
    var text: LocalizedStringKey

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 11) {
            Text("\(number)")
                .font(.system(size: 11, weight: .bold))
                .foregroundStyle(Palette.primary.opacity(0.9))
                .frame(width: 20, height: 20)
                .background(Circle().fill(Color.white.opacity(0.08)))
                .alignmentGuide(.firstTextBaseline) { $0[VerticalAlignment.center] + 4.5 }
            Text(text)
                .font(.system(size: 13.5))
                .foregroundStyle(Palette.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

// MARK: - Passes

/// One feeder pass: a drop zone (or click to choose), then the scan dropped on it,
/// as a stack of pages on the lit stage.
struct PassZone: View {
    var pass: TwoSidedModel.Pass
    var scan: TwoSidedModel.Scan?
    var targeted: Bool                           // a drag is over it (snapshots)
    var live: Bool
    var actions: TwoSidedActions
    @State private var dragOver = false
    @State private var hover = false

    private var front: Bool { pass == .front }

    var body: some View {
        let lit = targeted || dragOver
        let shape = RoundedRectangle(cornerRadius: 18, style: .continuous)
        let light = lit ? Palette.teal : Color(red: 0.62, green: 0.66, blue: 0.74)
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                Text(front ? "FRONT PASS" : "BACK PASS")
                    .font(.system(size: 10.5, weight: .semibold))
                    .tracking(2.2)
                    .foregroundStyle(Palette.primary.opacity(0.9))
                Text(front ? "pages 1, 3, 5 …" : "pages 2, 4, 6 …")
                    .font(.system(size: 11.5))
                    .foregroundStyle(Palette.label)
                Spacer(minLength: 8)
                if scan != nil {
                    RemoveButton { actions.remove(pass) }
                }
            }
            .frame(height: 22)

            Spacer(minLength: 0)
            if let scan {
                SheetStack(thumbnail: scan.thumbnail)
                    .frame(height: 168)
                VStack(spacing: 3) {
                    Text(scan.name)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(Palette.primary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                    Text("\(Duplex.pages(scan.pages)) · \(scan.scanned)")
                        .font(.system(size: 12))
                        .foregroundStyle(Palette.secondary)
                        .lineLimit(1)
                }
                .padding(.top, 16)
            } else {
                VStack(spacing: 0) {
                    GhostStack(lit: lit)
                        .frame(height: 112)
                    Text(front ? "Drop the first scan" : "Drop the second scan")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(Palette.primary)
                        .padding(.top, 18)
                    Text(front ? "The stack face up" : "The stack turned over")
                        .font(.system(size: 12.5))
                        .foregroundStyle(Palette.secondary)
                        .padding(.top, 4)
                    Text("or click to choose a PDF")
                        .font(.system(size: 11.5))
                        .foregroundStyle(Palette.label)
                        .padding(.top, 10)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 20)
        .padding(.top, 16)
        .padding(.bottom, 18)
        .frame(maxWidth: .infinity)
        .frame(height: 300)
        .background {
            ZStack {
                shape.fill(lit ? Palette.teal.opacity(0.07) : Palette.card.opacity(hover ? 1.5 : 1))
                RadialGradient(colors: [light.opacity(lit ? 0.22 : scan == nil ? 0.06 : 0.14), .clear],
                               center: UnitPoint(x: 0.5, y: 0.45), startRadius: 0, endRadius: 190)
                    .clipShape(shape)
            }
        }
        .overlay {
            if lit {
                shape.strokeBorder(Palette.teal.opacity(0.85), lineWidth: 1.5)
                    .shadow(color: Palette.teal.opacity(0.5), radius: 8)
            } else if scan == nil {
                shape.strokeBorder(Color.white.opacity(hover ? 0.22 : 0.14),
                                   style: StrokeStyle(lineWidth: 1.2, dash: [6, 5]))
            } else {
                shape.strokeBorder(Palette.cardLine)
            }
        }
        .contentShape(shape)
        .onTapGesture { actions.choose(pass) }
        .onHover { hover = $0 }
        .dropTarget(live, isTargeted: $dragOver) { actions.drop(pass, $0) }
        .animation(.easeOut(duration: 0.18), value: lit)
        .animation(.easeOut(duration: 0.25), value: scan)
    }
}

/// The first page of a scan on top of two more sheets, standing on the stage.
struct SheetStack: View {
    var thumbnail: NSImage?

    var body: some View {
        let size = sheetSize
        ZStack {
            ForEach([2, 1], id: \.self) { i in
                RoundedRectangle(cornerRadius: 2)
                    .fill(Color(white: 0.80 + 0.06 * Double(2 - i)))
                    .frame(width: size.width, height: size.height)
                    .offset(x: CGFloat(i) * 6, y: CGFloat(i) * -6)
                    .shadow(color: .black.opacity(0.3), radius: 3, y: 2)
            }
            Group {
                if let thumbnail {
                    Image(nsImage: thumbnail).resizable().interpolation(.high)
                } else {
                    Color.white
                }
            }
            .frame(width: size.width, height: size.height)
            .background(Color.white)
            .clipShape(RoundedRectangle(cornerRadius: 2))
            .shadow(color: .black.opacity(0.55), radius: 12, y: 8)
        }
        .offset(x: -6, y: 6)
    }

    /// The page's shape, 160 points high at most and 140 wide.
    private var sheetSize: CGSize {
        let image = thumbnail?.size ?? CGSize(width: 210, height: 297)
        let scale = min(160 / max(image.height, 1), 140 / max(image.width, 1))
        return CGSize(width: image.width * scale, height: image.height * scale)
    }
}

/// An empty pass: the outline of a stack, and an arrow into it.
struct GhostStack: View {
    var lit: Bool

    var body: some View {
        let line = lit ? Palette.teal : Color.white.opacity(0.28)
        ZStack {
            ForEach([2, 1, 0], id: \.self) { i in
                RoundedRectangle(cornerRadius: 3)
                    .fill(Color(red: 0.11, green: 0.115, blue: 0.13))
                    .overlay(RoundedRectangle(cornerRadius: 3).strokeBorder(line.opacity(1 - 0.3 * Double(i)), lineWidth: 1.2))
                    .frame(width: 66, height: 90)
                    .offset(x: CGFloat(i) * 5, y: CGFloat(i) * -5)
            }
            Image(systemName: "arrow.down")
                .font(.system(size: 22, weight: .semibold))
                .foregroundStyle(lit ? Palette.teal : Palette.primary.opacity(0.75))
                .offset(y: lit ? 3 : 0)
        }
        .offset(x: -5, y: 5)
    }
}

struct RemoveButton: View {
    var action: () -> Void
    @State private var hover = false

    var body: some View {
        Button(action: action) {
            Image(systemName: "xmark")
                .font(.system(size: 9, weight: .bold))
                .foregroundStyle(Palette.primary.opacity(hover ? 1 : 0.7))
                .frame(width: 22, height: 22)
                .background(Circle().fill(Color.white.opacity(hover ? 0.16 : 0.08)))
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .onHover { hover = $0 }
        .help("Remove this scan")
    }
}

/// Between the passes: the scans the other way round.
struct SwapButton: View {
    var action: () -> Void
    @State private var hover = false

    var body: some View {
        Button(action: action) {
            Image(systemName: "arrow.left.arrow.right")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(Palette.primary)
                .frame(width: 34, height: 34)
                .background(Circle().fill(Color(red: 0.15, green: 0.155, blue: 0.175)))
                .overlay(Circle().strokeBorder(Color.white.opacity(hover ? 0.25 : 0.12)))
                .shadow(color: .black.opacity(0.4), radius: 6, y: 3)
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .onHover { hover = $0 }
        .help("Swap the front and back passes")
    }
}

// MARK: - Status

struct StatusLine: View {
    var model: TwoSidedModel
    var actions: TwoSidedActions
    var animate: Bool

    var body: some View {
        HStack(spacing: 12) {
            // as the panel's status: the dot beside the title, the detail under it
            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 10) {
                    StatusDot(color: color, glow: model.status == .combining)
                    Text(title)
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(Palette.primary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
                if model.status == .combining {
                    ActivityBar(progress: nil, color: Palette.teal, animate: animate)
                        .frame(width: 240, height: 4)
                        .padding(.leading, 18)
                        .padding(.top, 4)
                } else if !detail.isEmpty {
                    Text(detail)
                        .font(.system(size: 12.5))
                        .foregroundStyle(Palette.secondary)
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.leading, 18)
                }
            }
            Spacer(minLength: 0)
            switch model.status {
            case .saved:
                HStack(spacing: 8) {
                    PillButton(title: "Turn Back Sides", action: actions.turnBacks)
                    PillButton(title: "Show in Finder", action: actions.showInFinder)
                    PillButton(title: "Open", action: actions.open)
                }
            case .failed(_, _, true):
                PillButton(title: "Save As…", action: actions.saveAs)
            default:
                EmptyView()
            }
        }
        .frame(maxHeight: .infinity)
    }

    private var color: Color {
        switch model.status {
        case .waiting: return model.front == nil && model.back == nil ? Palette.gray : Palette.blue
        case .combining: return Palette.teal
        case .saved(_, _, _, let unsure): return unsure ? Palette.amber : Palette.green
        case .failed: return Palette.red
        }
    }

    private var title: String {
        switch model.status {
        case .waiting:
            switch (model.front, model.back) {
            case (nil, nil): return "Waiting for the two scans"
            case (_, nil): return "Now the back pass"
            default: return "Now the front pass"
            }
        case .combining: return "Combining…"
        case .saved(let name, _, _, _): return "Saved “\(name)”"
        case .failed(let title, _, _): return title
        }
    }

    private var detail: String {
        switch model.status {
        case .waiting:
            switch (model.front, model.back) {
            case (nil, nil): return "Drop them one at a time, or both together"
            case (_, nil): return "Drop the second scan: the stack turned over"
            default: return "Drop the first scan: the stack face up"
            }
        case .combining: return ""
        case .saved(_, let pages, let backs, _): return "\(Duplex.pages(pages)) · \(backs)"
        case .failed(_, let detail, _): return detail
        }
    }
}
