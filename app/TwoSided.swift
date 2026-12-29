// SPDX-License-Identifier: GPL-2.0-or-later
// Modified 2026-12-29 by mirkotomasek for the Canon MF4500 series.
// Canon MF4500 Print & Scan: the Two-Sided Scan window (menu-bar icon → Two-Sided
// Scan…). Drop the two feeder passes of a stack of two-sided sheets (the fronts,
// then the stack turned over) and get one PDF in page order, saved next to the
// first scan and opened in Preview.

import AppKit
import os
import SwiftUI
import UniformTypeIdentifiers

typealias Pass = TwoSidedModel.Pass

/// The two scans and what became of them. As soon as both passes are in, the
/// bundled duplexmerge combines them into "<front pass> two-sided.pdf": a process
/// of its own, so that Vision's text recognition (which says whether the backs are
/// upside down) never stays in the app. Turning the backs or swapping the passes
/// combines them again into the same file.
final class Combiner: ObservableObject {
    static let shared = Combiner()

    @Published private(set) var model = TwoSidedModel()
    private var front: URL?, back: URL?
    private var placed: Set<Pass> = []          // dropped on that pass, or chosen for it: stays there
    private var rotation = Duplex.Rotation.auto
    private var output: URL?                     // the combined PDF of these two scans
    private var forgetWhenDone = false           // the window closed during a combination
    private var warmedUp = Date.distantPast
    private let latest = OSAllocatedUnfairLock(initialState: 0)  // the newest combination
    private let queue = DispatchQueue(label: "two-sided", qos: .userInitiated)
    private let helper = Bundle.main.url(forAuxiliaryExecutable: "duplexmerge")?.path ?? ""

    var busy: Bool { model.status == .combining }

    /// Files dropped on a pass, or (pass nil) on the window: two are both passes, the
    /// earlier scan the fronts; one goes to the pass still empty, or starts a new
    /// pair. Two scans neither placed on a pass (chosen together, or one after the
    /// other on the window) go in scan order too.
    func drop(_ urls: [URL], on pass: Pass?) {
        switch urls.count {
        case 0:
            return
        case 1:
            guard let scan = scan(urls[0]) else { return }
            if let pass {
                set(pass, urls[0], scan)
                placed.insert(pass)
            } else if (front == nil) != (back == nil) {
                set(front == nil ? .front : .back, urls[0], scan)
                if placed.isEmpty, let f = front, let b = back, Duplex.inScanOrder(f, b).fronts != f { exchange() }
            } else {
                set(.back, nil, nil)                                   // a new pair
                set(.front, urls[0], scan)
            }
        case 2:
            let (f, b) = Duplex.inScanOrder(urls[0], urls[1])
            guard let fs = scan(f), let bs = scan(b) else { return }
            set(.front, f, fs)
            set(.back, b, bs)
        default:
            model.status = .failed(title: "Drop one or two PDFs", detail: "The front pass and the back pass of one stack")
            return
        }
        combineIfReady()
    }

    func remove(_ pass: Pass) {
        set(pass, nil, nil)
        combineIfReady()
    }

    func swapPasses() {
        guard front != nil, back != nil, !busy else { return }
        exchange()
        placed = [.front, .back]
        rotation = .auto
        combineIfReady()
    }

    func turnBacks() {
        guard !busy else { return }
        rotation = rotation == .turn ? .keep : .turn
        combineIfReady()
    }

    func open() { if let output { openInPreview(output) } }

    func showInFinder() { if let output { NSWorkspace.shared.activateFileViewerSelecting([output]) } }

    /// The PDF could not be saved next to the scans: save it where the user says.
    func saveAs() {
        guard let front else { return }
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.pdf]
        panel.nameFieldStringValue = Duplex.output(for: front).lastPathComponent
        guard panel.runModal() == .OK, let url = panel.url else { return }
        output = url
        combineIfReady()
    }

    /// Choose the scans in an open panel: one for `pass`, or two for both.
    func choose(_ pass: Pass?) {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.pdf]
        panel.allowsMultipleSelection = true
        panel.message = pass == .front ? "Choose the first scan: the stack face up"
            : pass == .back ? "Choose the second scan: the stack turned over"
            : "Choose the two scans, or one of them"
        if front == nil && back == nil { panel.directoryURL = ScanController.scanFolder() }
        guard panel.runModal() == .OK else { return }
        drop(panel.urls, on: panel.urls.count == 1 ? pass : nil)
    }

    /// The window opened: have the text recognition loaded by the time both scans
    /// are in (macOS keeps it a few minutes).
    func opened() {
        forgetWhenDone = false
        guard Date().timeIntervalSince(warmedUp) > 180, !helper.isEmpty else { return }
        warmedUp = Date()
        queue.async { [helper] in _ = Bridge.run(helper, ["--warm-up"], timeout: 60) }
    }

    /// The window closed: the next one starts empty.
    func forget() {
        if busy { forgetWhenDone = true; return }
        latest.withLock { $0 += 1 }
        (front, back, output, placed, rotation) = (nil, nil, nil, [], .auto)
        model = TwoSidedModel()
    }

    // MARK: -

    private func exchange() {
        (front, back) = (back, front)
        (model.front, model.back) = (model.back, model.front)
    }

    private func set(_ pass: Pass, _ url: URL?, _ scan: TwoSidedModel.Scan?) {
        if pass == .front { front = url; model.front = scan } else { back = url; model.back = scan }
        placed.remove(pass)
        output = nil
        rotation = .auto
    }

    /// What the window shows of a scan, or nil (and why) if it is no PDF.
    private func scan(_ url: URL) -> TwoSidedModel.Scan? {
        do {
            let doc = try Duplex.load(url)
            let when = DateFormatter()
            when.doesRelativeDateFormatting = true
            when.dateStyle = .medium
            when.timeStyle = .short
            return .init(name: url.lastPathComponent, pages: doc.pageCount,
                         scanned: when.string(from: Duplex.created(url)),
                         thumbnail: doc.page(at: 0)?.thumbnail(of: NSSize(width: 280, height: 320), for: .mediaBox))
        } catch {
            model.status = .failed(title: error.localizedDescription,
                                   detail: "Drop the PDFs the printer's scans were saved as")
            return nil
        }
    }

    private func combineIfReady() {
        let run = latest.withLock { $0 += 1; return $0 }         // any combination still running is stale
        guard let front, let back, let f = model.front, let b = model.back else {
            model.status = .waiting
            return
        }
        guard f.pages == b.pages else {
            let error = Duplex.Failure.pageCounts(fronts: f.pages, backs: b.pages)
            model.status = .failed(title: error.localizedDescription, detail: error.recoverySuggestion ?? "")
            return
        }
        let rotation = self.rotation, replacing = output
        model.status = .combining
        queue.async { [self] in
            guard run == latest.withLock({ $0 }) else { return }  // already superseded
            let target = replacing ?? Duplex.output(for: front)
            let result = Bridge.run(helper, ["--report", "--as-given", "--rotate", rotation.rawValue,
                                             "-o", target.path, front.path, back.path], timeout: 300)
            DispatchQueue.main.async { [self] in
                guard run == latest.withLock({ $0 }) else {
                    // superseded while running: a new file nobody has seen goes again
                    if replacing == nil, result.status == 0 { try? FileManager.default.removeItem(at: target) }
                    return
                }
                finished(result, target: target, asked: rotation)
            }
        }
    }

    /// duplexmerge's "COMBINED <pages> <turned> <unsure>", or its exit status and message.
    private func finished(_ result: Bridge.RunResult, target: URL, asked: Duplex.Rotation) {
        let lines = result.output.split(separator: "\n")
        let report = lines.last { $0.hasPrefix("COMBINED ") }?.split(separator: " ").compactMap { Int($0) } ?? []
        let message = lines.filter { !$0.hasPrefix("COMBINED ") }
            .map { $0.replacingOccurrences(of: "duplexmerge: ", with: "") }.joined(separator: " ")
        if result.status == 0, report.count == 3 {
            let (pages, turned, unsure) = (report[0], report[1] == 1, report[2] == 1)
            output = target
            rotation = turned ? .turn : .keep
            let backs = unsure ? "could not tell which way up the back sides are: kept as scanned"
                : !turned ? "back sides as scanned"
                : asked == .auto ? "back sides were upside down: turned right way up"
                : "back sides turned over"
            model.status = .saved(name: target.lastPathComponent, pages: pages, backs: backs, unsure: unsure)
            Bridge.shared.note(.info, "Two-sided scan saved: \(target.path) (\(Duplex.pages(pages)); \(backs))")
            openInPreview(target)
        } else {
            switch result.status {
            case 3: model.status = .failed(title: "The scans have different page counts", detail: message)
            case 4: model.status = .failed(title: "Could not save the combined PDF", detail: message, canSaveAs: true)
            default: model.status = .failed(title: "Could not combine the scans",
                                            detail: message.isEmpty ? "duplexmerge exited with \(result.status)" : message)
            }
            Bridge.shared.note(.info, "Two-sided scan failed (\(result.status)): \(message)")
        }
        if forgetWhenDone {
            forgetWhenDone = false
            forget()
        }
    }

    private func openInPreview(_ url: URL) {
        #if !SOAK
        guard let preview = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.Preview") else {
            NSWorkspace.shared.open(url)
            return
        }
        NSWorkspace.shared.open([url], withApplicationAt: preview, configuration: NSWorkspace.OpenConfiguration())
        #endif
    }
}

// MARK: - Window

struct LiveTwoSided: View {
    @ObservedObject var combiner = Combiner.shared

    var body: some View {
        TwoSidedView(model: combiner.model, actions: TwoSidedActions(
            drop: { combiner.drop($1, on: $0) },
            choose: { combiner.choose($0) },
            remove: { combiner.remove($0) },
            swap: { combiner.swapPasses() },
            turnBacks: { combiner.turnBacks() },
            open: { combiner.open() },
            showInFinder: { combiner.showInFinder() },
            saveAs: { combiner.saveAs() }
        ))
        .ignoresSafeArea()
    }
}

/// The Two-Sided Scan window, as the panel: exactly the view's size, content under
/// a transparent title bar, draggable by its background; the app is in the Dock
/// while it is open. Closed, its views go and the scans are forgotten.
final class TwoSidedWindow: NSObject, NSWindowDelegate {
    static let shared = TwoSidedWindow()
    private var window: NSWindow?

    var isOpen: Bool { window?.isVisible == true || window?.isMiniaturized == true }

    func show() {
        if window == nil {
            let w = NSWindow(contentRect: NSRect(origin: .zero, size: TwoSidedView.size),
                             styleMask: [.titled, .closable, .miniaturizable, .fullSizeContentView],
                             backing: .buffered, defer: false)
            w.title = "Two-Sided Scan"
            w.titlebarAppearsTransparent = true
            w.titleVisibility = .hidden
            w.isMovableByWindowBackground = true
            w.appearance = NSAppearance(named: .darkAqua)
            w.backgroundColor = NSColor(red: 0.06, green: 0.06, blue: 0.07, alpha: 1)
            w.isReleasedWhenClosed = false
            w.collectionBehavior = [.fullScreenNone]
            w.delegate = self
            w.contentView = Self.content()
            let restored = w.setFrameUsingName("TwoSided")
            fit(w)
            if !restored { w.center() }
            w.setFrameAutosaveName("TwoSided")
            window = w
        }
        if window?.contentView == nil { window?.contentView = Self.content() }
        Combiner.shared.opened()
        #if SOAK
        window?.alphaValue = 0                            // rendered, but invisible and never in the way
        window?.ignoresMouseEvents = true
        window?.orderFrontRegardless()
        #else
        NSApp.setActivationPolicy(.regular)               // in the Dock
        NSApp.activate(ignoringOtherApps: true)
        if window?.isMiniaturized == true { window?.deminiaturize(nil) }
        window?.makeKeyAndOrderFront(nil)
        DispatchQueue.main.async { [weak self] in
            NSApp.activate(ignoringOtherApps: true)        // again, once the Dock knows the app
            self?.window?.makeKeyAndOrderFront(nil)
            if let w = self?.window { self?.fit(w) }
        }
        #endif
    }

    #if SOAK
    func close() { window?.close() }
    #endif

    private static func content() -> NSView {
        let host = NSHostingView(rootView: LiveTwoSided())
        host.sizingOptions = []
        return host
    }

    /// Out of the Dock unless the panel is open too.
    func windowWillClose(_ notification: Notification) {
        if !PanelWindow.shared.isOpen { NSApp.setActivationPolicy(.accessory) }
        window?.contentView = nil
        Combiner.shared.forget()
    }

    /// The frame, title bar included, is the view's size; the top-left corner stays.
    private func fit(_ w: NSWindow) {
        guard w.frame.size != TwoSidedView.size else { return }
        var frame = w.frame
        frame.origin.y += frame.height - TwoSidedView.size.height
        frame.size = TwoSidedView.size
        w.setFrame(frame, display: true)
    }
}
