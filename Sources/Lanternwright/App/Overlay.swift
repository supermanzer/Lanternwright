import AppKit

/// Everything 2D that sits on top of the Metal view: crosshair, hover prompt, the journal reader, the final fade.
/// Text stays in AppKit (not Metal) so we get proper typography for free. It is drawn in `draw(_:)` rather than with
/// Core Animation layers so it can also be rendered to a PNG without a window (see `snapshot`).
@MainActor
final class OverlayView: NSView {
    // State pushed in by the app each frame.
    var captured = false
    var prompt: String?
    /// The hovered thing has already done its job: a quieter, smaller ring and a dimmer prompt.
    var promptDone = false
    var journalOpen = false
    var pages: [JournalPage] = []
    var journalTab: JournalTab = .ilse
    /// One tab on the journal's top edge (S03.2): its label and whether it holds something not yet read (a small amber diamond).
    struct TabItem: Equatable { var tab: JournalTab; var title: String; var unread: Bool }
    var tabItems: [TabItem] = [TabItem(tab: .ilse, title: "Pages", unread: false), TabItem(tab: .notebook, title: "Notebook", unread: false)]
    /// F05 S4: one square per page by world, hollow while the page is not found.
    var pageSlots: [PageSlotGroup] = []
    /// Notebook: per stone, whether its glyph has been seen / struck.
    var notebookSeen = [false, false, false]
    /// The route whose voice the pages are in (the catalogue diagram hangs on Ilse's page 10 only).
    var artRoute: PageAuthor?
    var notebookStruck = [false, false, false]
    var pageIndex = 0
    var whiteout: CGFloat = 0
    /// Text shown while the screen is white ("The light folds…").
    var whiteoutCaption: String?
    /// A line of story text near the top of the screen ("Ilse: ..."), set by the game.
    var bannerText: String?
    /// F05 S1: the text of a note being read in the world (the door note): a small sheet of paper over the game, not the journal.
    var readingText: String?
    /// S04.8: the chain map being read: brass pins on slate (`ChainMap`), no text but the names of the stands reached.
    var readingMap = false
    /// A page has appeared (or was announced) and has not been read yet: a small journal marker sits in the corner until it is collected (F02 P0).
    var pageWaiting = false
    /// Draws a stand-in scene behind the overlay (only used by the headless snapshot).
    var debugBackdrop: NSColor?

    // Feedback panel (F). The text view and buttons are real AppKit controls so editing, selection and paste just work.
    private(set) var feedbackOpen = false
    var onFeedbackSubmit: ((String) -> Void)?
    var onFeedbackCancel: (() -> Void)?
    private var feedbackText: NSTextView?
    private var feedbackViews: [NSView] = []
    // Title screen and pause menu.
    var titleOpen = false
    var titleHasSave = false
    private(set) var menuOpen = false
    var settings = Settings()
    var onBegin: (() -> Void)?
    var onResume: (() -> Void)?
    var onQuit: (() -> Void)?
    var onNewGame: (() -> Void)?
    var onSettingsChanged: ((Settings) -> Void)?
    private var menuViews: [NSView] = []
    private var newGameArmed = false
    private var titleTime: CGFloat = 0

    // Intro / controls screen (see IntroScreen.swift).
    var introOpen = false
    /// Opened from the title (so closing it starts the game) rather than from the pause menu (closing returns to the menu).
    var introFromTitle = false
    var introFade: CGFloat = 0
    var onIntroDone: ((Bool) -> Void)?
    var onShowControls: (() -> Void)?

    /// Brief confirmation shown after sending ("Thank you: saved").
    var toast: String?

    /// Lines logged in the Notebook (the door note, S03.4), drawn under the rubbings.
    var notebookNotes: [String] = []
    var onFlip: ((Int) -> Void)?
    var onClose: (() -> Void)?
    var onTab: ((JournalTab) -> Void)?
    var onNotebookTone: ((Int) -> Void)?
    /// S03.9: the contradiction shown in the Notebook (the first with evidence found): its two claims, the pieces of evidence (found or not, and which claim each is set against), and the quiet line.
    struct ClaimRow: Equatable { var page: Int; var excerpt: String; var found: Bool; var side: String? }
    struct ClaimCard: Equatable { var id: String; var hers: String; var his: String; var rows: [ClaimRow]; var status: String? }
    var claimCards: [ClaimCard] = []
    var onClaim: ((String, Int, Claim) -> Void)?

    private var ring: CGFloat = 0           // 0 = dot, 1 = ring; eased toward the target

    override var isFlipped: Bool { true }
    override var isOpaque: Bool { false }

    /// Pass mouse events through to the game, except while the journal is open.
    override func hitTest(_ point: NSPoint) -> NSView? { (feedbackOpen || menuOpen) && !introOpen ? super.hitTest(point) : ((journalOpen || titleOpen || introOpen) ? self : nil) }

    /// Ease the crosshair toward its target shape; returns true if anything needs redrawing.
    @discardableResult
    func step(dt: CGFloat) -> Bool {
        if titleOpen { titleTime += dt }
        var fading = false
        if introOpen && introFade < 1 { introFade = min(1, introFade + dt / 0.6); fading = true }
        let target: CGFloat = prompt != nil ? (promptDone ? 0.6 : 1) : 0
        let before = ring
        ring += (target - ring) * min(1, dt * 16)
        if abs(ring - target) < 0.01 { ring = target }
        return ring != before || titleOpen || fading
    }

    // MARK: Journal geometry (shared by drawing and clicking)

    /// The journal's sheet in a window of this size, and the room it leaves a page's words.
    nonisolated static func sheetSize(window w: NSSize) -> NSSize { NSSize(width: min(640, w.width * 0.86), height: min(500, w.height * 0.78)) }
    nonisolated static func pageTextSize(window w: NSSize) -> NSSize { let s = sheetSize(window: w); return NSSize(width: s.width - 112, height: s.height - 210) }
    /// How a page's words are set: by their length (S04.7: the longer Archive pages a little smaller, so that they fit).
    nonisolated static func pageSetting(_ t: String) -> (size: CGFloat, spacing: CGFloat) { (t.count > 400 ? 19 : (t.count > 330 ? 21 : 24), 9) }
    /// F14.12: how tall the words stand on a sheet this wide. Text drawn in a rectangle loses its last lines silently when it is too long for it, so the selftest measures every page.
    nonisolated static func pageHeight(_ t: String, width: CGFloat) -> CGFloat {
        let s = pageSetting(t), para = NSMutableParagraphStyle(); para.lineSpacing = s.spacing; para.lineBreakMode = .byWordWrapping
        return ceil((t as NSString).boundingRect(with: NSSize(width: width, height: 10_000), options: [.usesLineFragmentOrigin], attributes: [.font: serifFont(s.size), .paragraphStyle: para]).height)
    }
    private var panel: NSRect {
        let tall = journalTab == .notebook && !claimCards.isEmpty          // F05 S2: the Notebook's two accounts get room to breathe
        let sheet = OverlayView.sheetSize(window: bounds.size), w = sheet.width, h = tall ? min(660, bounds.height * 0.88) : sheet.height
        return NSRect(x: bounds.midX - w / 2, y: bounds.midY - h / 2, width: w, height: h)
    }
    private var leftArrow: NSRect { NSRect(x: panel.minX + 24, y: panel.maxY - 66, width: 56, height: 36) }
    private var rightArrow: NSRect { NSRect(x: panel.maxX - 80, y: panel.maxY - 66, width: 56, height: 36) }

    /// The i-th tab, left to right from the panel's corner; a tab is as wide as its label needs.
    func tabRect(_ i: Int) -> NSRect {
        func width(_ k: Int) -> CGFloat { max(72, 28 + 9.5 * CGFloat(tabItems[k].title.count)) }
        var x = panel.minX + 24
        for k in 0..<i { x += width(k) + 4 }
        return NSRect(x: x, y: panel.minY + 20, width: width(i), height: 24)
    }
    /// The three notebook cells, side by side.
    func notebookCell(_ i: Int) -> NSRect {
        let w = (panel.width - 96 - 2 * 24) / 3
        return NSRect(x: panel.minX + 48 + CGFloat(i) * (w + 24), y: panel.minY + 102, width: w, height: 150)
    }
    /// The box for `side` on a row: Hers on the left, His on the right, at the row's right end.
    func claimBox(_ i: Int, _ side: Claim) -> NSRect { let r = claimRow(i); return NSRect(x: r.maxX - (side == .hers ? 160 : 80), y: r.minY + 2, width: 74, height: 26) }
    /// A piece of evidence's row in the claims card, under the three cells.
    func claimRow(_ i: Int) -> NSRect { NSRect(x: panel.minX + 48, y: panel.minY + 400 + CGFloat(i) * 34, width: panel.width - 96, height: 30) }

    override func mouseDown(with event: NSEvent) {
        if introOpen { dismissIntro(); return }
        if titleOpen { onBegin?(); return }
        guard journalOpen else { return }
        let p = convert(event.locationInWindow, from: nil)
        for (i, item) in tabItems.enumerated() where tabRect(i).contains(p) { if item.tab != journalTab { onTab?(item.tab) }; return }
        if journalTab == .notebook {
            // A found piece of evidence has two boxes, Hers and His: a click on one sets that side (S03.10b).
            if let card = claimCards.first { for (i, row) in card.rows.enumerated() where row.found { for side in Claim.allCases where claimBox(i, side).contains(p) { onClaim?(card.id, row.page, side); return } } }
            for i in 0..<3 where notebookCell(i).contains(p) { onNotebookTone?(i); return }
            if !panel.contains(p) { onClose?() }
            return
        }
        if leftArrow.contains(p) { onFlip?(-1) }
        else if rightArrow.contains(p) { onFlip?(1) }
        else if !panel.contains(p) { onClose?() }
    }

    // MARK: Drawing

    func serif(_ size: CGFloat) -> NSFont { OverlayView.serifFont(size) }
    nonisolated static func serifFont(_ size: CGFloat) -> NSFont { NSFont(name: "Baskerville", size: size) ?? NSFont(name: "Georgia", size: size) ?? .systemFont(ofSize: size) }

    override func draw(_ dirtyRect: NSRect) {
        if let b = debugBackdrop { b.setFill(); bounds.fill() }

        if captured && !journalOpen && !feedbackOpen && !menuOpen && !introOpen && whiteout < 0.5 { drawCrosshair() }
        if titleOpen && !introOpen { drawTitle() }
        if menuOpen && !introOpen { drawMenuCard() }
        if introOpen { drawIntro() }
        if journalOpen { drawJournal() }
        if feedbackOpen { drawFeedbackCard() }
        if let toast { drawToast(toast) }
        if readingMap, !journalOpen, !feedbackOpen, !menuOpen, !titleOpen, !introOpen { drawChainMap() }
        if let readingText, !journalOpen, !feedbackOpen, !menuOpen, !titleOpen, !introOpen { drawReading(readingText) }
        if let bannerText, !journalOpen, !feedbackOpen, !menuOpen, !titleOpen, !introOpen { drawBanner(bannerText) }
        if pageWaiting, !journalOpen, !feedbackOpen, !menuOpen, !titleOpen, !introOpen, whiteout < 0.5 { drawPageMarker() }
        if whiteout > 0 { drawWhiteout() }
    }

    private func drawCrosshair() {
        let c = NSPoint(x: bounds.midX, y: bounds.midY)
        let r = 2 + 6 * ring                                     // dot radius 2 -> ring radius 8
        let rect = NSRect(x: c.x - r, y: c.y - r, width: 2 * r, height: 2 * r)
        // A dark halo keeps it visible over bright sky and dark rock alike.
        let halo = NSBezierPath(ovalIn: rect.insetBy(dx: -1, dy: -1))
        halo.lineWidth = ring > 0.5 ? 3.5 : 1
        NSColor.black.withAlphaComponent(0.45).setStroke(); NSColor.black.withAlphaComponent(0.45).setFill()
        if ring > 0.5 { halo.stroke() } else { halo.fill() }
        let path = NSBezierPath(ovalIn: rect)
        let tone = promptDone ? NSColor(calibratedRed: 0.85, green: 0.95, blue: 0.80, alpha: 0.62) : NSColor.white.withAlphaComponent(0.92)
        tone.setStroke(); tone.setFill()
        if ring > 0.5 { path.lineWidth = 1.6; path.stroke() } else { path.fill() }

        if let prompt, ring > 0.3 {
            let shadow = NSShadow(); shadow.shadowColor = NSColor.black.withAlphaComponent(0.8); shadow.shadowBlurRadius = 4; shadow.shadowOffset = NSSize(width: 0, height: 1)
            let attrs: [NSAttributedString.Key: Any] = [.font: serif(16), .foregroundColor: NSColor.white.withAlphaComponent(min(1, ring)), .shadow: shadow]
            let size = (prompt as NSString).size(withAttributes: attrs)
            (prompt as NSString).draw(at: NSPoint(x: c.x - size.width / 2, y: c.y + 20), withAttributes: attrs)
        }
    }

    private func drawJournal() {
        NSColor.black.withAlphaComponent(0.5).setFill(); bounds.fill()
        let p = panel
        // Paper with a soft shadow and a thin inner rule.
        NSGraphicsContext.saveGraphicsState()
        let shadow = NSShadow(); shadow.shadowColor = NSColor.black.withAlphaComponent(0.55); shadow.shadowBlurRadius = 30; shadow.shadowOffset = NSSize(width: 0, height: -8)
        shadow.set()
        NSColor(calibratedRed: 0.93, green: 0.89, blue: 0.77, alpha: 1).setFill()
        NSBezierPath(roundedRect: p, xRadius: 14, yRadius: 14).fill()
        NSGraphicsContext.restoreGraphicsState()
        NSColor(calibratedRed: 0.55, green: 0.42, blue: 0.25, alpha: 0.55).setStroke()
        let rule = NSBezierPath(roundedRect: p.insetBy(dx: 12, dy: 12), xRadius: 8, yRadius: 8); rule.lineWidth = 1; rule.stroke()

        let ink = NSColor(calibratedRed: 0.17, green: 0.12, blue: 0.08, alpha: 1)
        let faded = NSColor(calibratedRed: 0.17, green: 0.12, blue: 0.08, alpha: 0.55)
        func text(_ s: String, font: NSFont, color: NSColor, in rect: NSRect, align: NSTextAlignment = .left, spacing: CGFloat = 0) {
            let para = NSMutableParagraphStyle(); para.alignment = align; para.lineSpacing = spacing; para.lineBreakMode = .byWordWrapping
            (s as NSString).draw(in: rect, withAttributes: [.font: font, .foregroundColor: color, .paragraphStyle: para])
        }

        // Tabs (top-left): the active one is inked, the other faded.
        for (i, item) in tabItems.enumerated() {
            let r = tabRect(i)
            text(item.title, font: serif(16), color: item.tab == journalTab ? ink : faded, in: r, align: .center)
            if item.tab == journalTab { ink.withAlphaComponent(0.6).setFill(); NSRect(x: r.minX + 8, y: r.maxY, width: r.width - 16, height: 1.5).fill() }
            if item.unread {          // an amber diamond at the tab's corner: something here has not been read
                let d = NSBezierPath(), c = NSPoint(x: r.maxX - 6, y: r.minY + 3)
                d.move(to: NSPoint(x: c.x, y: c.y - 4)); d.line(to: NSPoint(x: c.x + 4, y: c.y)); d.line(to: NSPoint(x: c.x, y: c.y + 4)); d.line(to: NSPoint(x: c.x - 4, y: c.y)); d.close()
                NSColor(calibratedRed: 0.86, green: 0.58, blue: 0.16, alpha: 1).setFill(); d.fill()
            }
        }

        if journalTab == .notebook {
            drawNotebook(ink: ink, faded: faded, text: text)
        } else if pages.isEmpty {
            text("The journal is empty.", font: serif(26), color: ink, in: NSRect(x: p.minX + 48, y: p.minY + 70, width: p.width - 96, height: 40), align: .center)
            text("Pages you find on the island are kept here, so you can read them again.", font: serif(19), color: faded,
                 in: NSRect(x: p.minX + 60, y: p.minY + 130, width: p.width - 120, height: 120), align: .center, spacing: 6)
        } else {
            let page = pages[min(max(pageIndex, 0), pages.count - 1)]
            text(journalTab.heading, font: serif(15), color: faded, in: NSRect(x: p.minX + 48, y: p.minY + 46, width: p.width - 96, height: 22), align: .center)
            text("page \(toRoman(page.number))", font: .systemFont(ofSize: 12, weight: .medium), color: faded, in: NSRect(x: p.minX + 48, y: p.minY + 72, width: p.width - 96, height: 18), align: .center)
            let sheet = OverlayView.pageTextSize(window: bounds.size), set = OverlayView.pageSetting(page.text)
            text(page.text, font: serif(set.size), color: ink, in: NSRect(x: p.minX + 56, y: p.minY + 110, width: sheet.width, height: sheet.height), spacing: set.spacing)
            if let art = PageArt.kind(forPage: page.number, route: artRoute) { drawPageArt(art, in: art == .catalogue ? NSRect(x: p.minX + 90, y: p.minY + 296, width: p.width - 180, height: 84) : NSRect(x: p.minX + 90, y: p.minY + 258, width: p.width - 180, height: 124), ink: ink, faded: faded) }
            // Page dots + arrows.
            let dotsY = p.maxY - 50
            let totalW = CGFloat(pages.count) * 16
            for i in 0..<pages.count {
                let x = p.midX - totalW / 2 + CGFloat(i) * 16 + 4
                (i == pageIndex ? ink : faded).setFill()
                NSBezierPath(ovalIn: NSRect(x: x, y: dotsY, width: i == pageIndex ? 8 : 6, height: i == pageIndex ? 8 : 6)).fill()
            }
            text("‹", font: serif(34), color: pageIndex > 0 ? ink : faded.withAlphaComponent(0.2), in: leftArrow, align: .center)
            text("›", font: serif(34), color: pageIndex < pages.count - 1 ? ink : faded.withAlphaComponent(0.2), in: rightArrow, align: .center)
        }
        if journalTab != .notebook { drawSlots(ink: ink, faded: faded, text: text) }
        if journalTab != .notebook {
            text("← →  turn pages     J or \(PauseShortcut.label)  close", font: .systemFont(ofSize: 11), color: faded,
                 in: NSRect(x: p.minX, y: p.maxY - 26, width: p.width, height: 16), align: .center)
        }
    }

    /// F05 S4: the empty slots, a quiet row above the page dots: each world's name with a square per page (filled when found, hollow when not). No place, no author, no marker.
    private func drawSlots(ink: NSColor, faded: NSColor, text: (String, NSFont, NSColor, NSRect, NSTextAlignment, CGFloat) -> Void) {
        guard !pageSlots.isEmpty else { return }
        let p = panel, size: CGFloat = 11, gap: CGFloat = 5, between: CGFloat = 34
        let widths = pageSlots.map { max(CGFloat($0.found.count) * (size + gap) - gap, 70) }
        var x = p.midX - (widths.reduce(0, +) + between * CGFloat(pageSlots.count - 1)) / 2
        let y = p.maxY - 92
        for (g, group) in pageSlots.enumerated() {
            text(group.world, .systemFont(ofSize: 11), faded, NSRect(x: x - 10, y: y - 20, width: widths[g] + 20, height: 14), .center, 0)
            var sx = x + (widths[g] - (CGFloat(group.found.count) * (size + gap) - gap)) / 2
            for found in group.found {
                let r = NSRect(x: sx, y: y, width: size, height: size)
                if found { ink.withAlphaComponent(0.65).setFill(); NSBezierPath(roundedRect: r, xRadius: 2, yRadius: 2).fill() }
                else { faded.withAlphaComponent(0.7).setStroke(); let b = NSBezierPath(roundedRect: r.insetBy(dx: 0.5, dy: 0.5), xRadius: 2, yRadius: 2); b.lineWidth = 1; b.stroke() }
                sx += size + gap
            }
            x += widths[g] + between
        }
    }

    /// F11 B3 (#123): what an empty rubbing slot says: how to fill it.
    static let emptyRubbing = "touch the stone to take it"
    /// The notebook: one rubbing per stone, drawn once the stone has been struck (or its glyph looked at closely); struck stones can be tapped to hear them again.
    private func drawNotebook(ink: NSColor, faded: NSColor, text: (String, NSFont, NSColor, NSRect, NSTextAlignment, CGFloat) -> Void) {
        let p = panel
        text("Rubbings of the stones", serif(20), ink, NSRect(x: p.minX + 48, y: p.minY + 70, width: p.width - 96, height: 28), .center, 0)
        let names = ["the first stone", "the second stone", "the third stone"]
        for i in 0..<3 {
            let c = notebookCell(i)
            let seen = notebookSeen[i], struck = notebookStruck[i]
            // The leaf: a slightly darker square of paper with a ragged-looking edge.
            NSColor(calibratedRed: 0.88, green: 0.82, blue: 0.68, alpha: 1).setFill()
            NSBezierPath(roundedRect: c.insetBy(dx: 4, dy: 4), xRadius: 4, yRadius: 4).fill()
            faded.withAlphaComponent(0.35).setStroke()
            let edge = NSBezierPath(roundedRect: c.insetBy(dx: 4, dy: 4), xRadius: 4, yRadius: 4); edge.lineWidth = 1; edge.stroke()
            let mid = NSPoint(x: c.midX, y: c.minY + 52)
            if seen {
                drawRubbing(i, at: mid, color: ink.withAlphaComponent(0.82))
                text(names[i], serif(15), ink, NSRect(x: c.minX, y: c.minY + 100, width: c.width, height: 20), .center, 0)
                text(struck ? "tap to hear" : "not yet struck", .systemFont(ofSize: 11), faded, NSRect(x: c.minX, y: c.minY + 124, width: c.width, height: 16), .center, 0)
                if struck {          // a small sound-wave mark
                    ink.withAlphaComponent(0.5).setStroke()
                    for r in [6.0, 11.0, 16.0] as [CGFloat] {
                        let arc = NSBezierPath(); arc.appendArc(withCenter: NSPoint(x: c.midX - 52 + r * 0.2, y: c.minY + 132), radius: r, startAngle: -50, endAngle: 50)
                        arc.lineWidth = 1.2; arc.stroke()
                    }
                }
            } else {
                text("?", serif(40), faded.withAlphaComponent(0.3), NSRect(x: c.minX, y: c.minY + 36, width: c.width, height: 56), .center, 0)
                text(OverlayView.emptyRubbing, .systemFont(ofSize: 11), faded, NSRect(x: c.minX, y: c.minY + 124, width: c.width, height: 16), .center, 0)
            }
        }
        if let card = claimCards.first {
            text("Two accounts of the same night.", serif(17), ink, NSRect(x: p.minX + 56, y: p.minY + 282, width: p.width - 112, height: 24), .left, 0)
            text("Which page is whose memory?", serif(15), faded, NSRect(x: p.minX + 56, y: p.minY + 308, width: p.width - 112, height: 20), .left, 0)
            text("Hers: \u{201C}\(card.hers)\u{201D}", serif(15), ink, NSRect(x: p.minX + 56, y: p.minY + 346, width: p.width - 112, height: 20), .left, 0)
            text("His: \u{201C}\(card.his)\u{201D}", serif(15), ink, NSRect(x: p.minX + 56, y: p.minY + 368, width: p.width - 112, height: 20), .left, 0)
            for (i, row) in card.rows.enumerated() {
                let r = claimRow(i)
                text(row.found ? row.excerpt : "?", serif(14), row.found ? ink : faded.withAlphaComponent(0.4), NSRect(x: r.minX + 8, y: r.minY + 4, width: r.width - 190, height: 22), .left, 0)
                if row.found {
                    for side in Claim.allCases {
                        let b = claimBox(i, side), chosen = row.side == side.title
                        if chosen { ink.withAlphaComponent(0.12).setFill(); NSBezierPath(roundedRect: b, xRadius: 4, yRadius: 4).fill() }
                        text(side.title, serif(14), chosen ? ink : faded, NSRect(x: b.minX, y: b.minY + 3, width: b.width, height: 22), .center, 0)
                        (chosen ? ink.withAlphaComponent(0.7) : faded.withAlphaComponent(0.4)).setStroke()
                        let box = NSBezierPath(roundedRect: b, xRadius: 4, yRadius: 4); box.lineWidth = 1; box.stroke()
                    }
                }
            }
            if let status = card.status { text(status, serif(14), faded, NSRect(x: p.minX + 56, y: p.minY + 574, width: p.width - 112, height: 20), .left, 0) }
        }
        if !notebookNotes.isEmpty {
            text(notebookNotes.joined(separator: "\n"), serif(15), ink, NSRect(x: p.minX + 56, y: p.minY + (claimCards.isEmpty ? 270 : 604), width: p.width - 112, height: 30), .left, 2)
        }
        text("Tab  next tab     J or \(PauseShortcut.label)  close", .systemFont(ofSize: 11), faded, NSRect(x: p.minX, y: p.maxY - 26, width: p.width, height: 16), .center, 0)
    }

    /// P02.2: the island profile (page 3): the sea, the land's height along the climb as a soft line, and a mark at each stone's real altitude: its rubbing once the Notebook holds it, else a bare ring.
    private func drawPageArt(_ kind: PageArt.Kind, in r: NSRect, ink: NSColor, faded: NSColor) {
        switch kind {
        case .catalogue:
            // Three bay glyphs in a row, in the order to ring them, each over a small bell, joined by arrows: the shelf bays' own silhouettes, drawn plainly.
            let glyphs = PageArt.catalogue, n = glyphs.count, cell = r.width / CGFloat(n), cy = r.midY
            for (i, gl) in glyphs.enumerated() {
                let c = NSPoint(x: r.minX + cell * (CGFloat(i) + 0.5), y: r.midY), s: CGFloat = 19, hb: CGFloat = 31
                NSColor(calibratedRed: 0.88, green: 0.82, blue: 0.68, alpha: 1).setFill(); NSBezierPath(roundedRect: NSRect(x: c.x - hb - 2, y: c.y - hb - 2, width: 2 * hb + 4, height: 2 * hb + 4), xRadius: 6, yRadius: 6).fill()
                faded.withAlphaComponent(0.5).setStroke(); let frame = NSBezierPath(roundedRect: NSRect(x: c.x - hb - 2, y: c.y - hb - 2, width: 2 * hb + 4, height: 2 * hb + 4), xRadius: 6, yRadius: 6); frame.lineWidth = 1; frame.stroke()
                ink.withAlphaComponent(0.85).setStroke(); ink.withAlphaComponent(0.85).setFill()
                let path = NSBezierPath(); path.lineWidth = 3.2; path.lineCapStyle = .round; path.lineJoinStyle = .round
                switch gl {
                case .ring: path.appendOval(in: NSRect(x: c.x - s * 0.8, y: c.y - s * 0.8, width: s * 1.6, height: s * 1.6)); path.stroke()
                case .bars: for dy in [-0.9, 0, 0.9] as [CGFloat] { path.move(to: NSPoint(x: c.x - s, y: c.y + dy * s * 0.7)); path.line(to: NSPoint(x: c.x + s, y: c.y + dy * s * 0.7)) }; path.stroke()
                case .triangle: path.move(to: NSPoint(x: c.x, y: c.y - s)); path.line(to: NSPoint(x: c.x + s, y: c.y + s * 0.8)); path.line(to: NSPoint(x: c.x - s, y: c.y + s * 0.8)); path.close(); path.stroke()
                case .diamond: path.move(to: NSPoint(x: c.x, y: c.y - s)); path.line(to: NSPoint(x: c.x + s * 0.8, y: c.y)); path.line(to: NSPoint(x: c.x, y: c.y + s)); path.line(to: NSPoint(x: c.x - s * 0.8, y: c.y)); path.close(); path.stroke()
                case .cross: path.move(to: NSPoint(x: c.x - s, y: c.y)); path.line(to: NSPoint(x: c.x + s, y: c.y)); path.move(to: NSPoint(x: c.x, y: c.y - s)); path.line(to: NSPoint(x: c.x, y: c.y + s)); path.stroke()
                }
                if i < n - 1 {                      // an arrow to the next
                    let a = NSBezierPath(); a.lineWidth = 1.6; let x0 = c.x + hb + 8, x1 = c.x + cell - hb - 8
                    a.move(to: NSPoint(x: x0, y: cy)); a.line(to: NSPoint(x: x1, y: cy)); a.move(to: NSPoint(x: x1 - 7, y: cy - 5)); a.line(to: NSPoint(x: x1, y: cy)); a.line(to: NSPoint(x: x1 - 7, y: cy + 5))
                    ink.withAlphaComponent(0.6).setStroke(); a.stroke()
                }
            }
        case .islandProfile:
            let top = CGFloat(PageArt.maxAltitude) * 1.12, base = r.maxY - 8, h = r.height - 22, left = r.minX + 10, w = r.width - 20
            func pt(_ along: Float, _ alt: Float) -> NSPoint { NSPoint(x: left + CGFloat(along) * w, y: base - CGFloat(max(alt, 0)) / top * h) }
            // The sea: a faint level line under everything.
            faded.withAlphaComponent(0.5).setStroke()
            let sea = NSBezierPath(); sea.move(to: NSPoint(x: r.minX, y: base)); sea.line(to: NSPoint(x: r.maxX, y: base)); sea.lineWidth = 1; sea.stroke()
            // The hill: a smooth line through the stations (Catmull-Rom as cubic Beziers), filled faintly to the sea.
            let pts = PageArt.stations.map { pt($0.along, $0.altitude) }
            let hill = NSBezierPath(); hill.move(to: pts[0])
            for i in 0..<(pts.count - 1) {
                let p0 = pts[max(i - 1, 0)], p1 = pts[i], p2 = pts[i + 1], p3 = pts[min(i + 2, pts.count - 1)]
                hill.curve(to: p2, controlPoint1: NSPoint(x: p1.x + (p2.x - p0.x) / 6, y: p1.y + (p2.y - p0.y) / 6), controlPoint2: NSPoint(x: p2.x - (p3.x - p1.x) / 6, y: p2.y - (p3.y - p1.y) / 6))
            }
            let fill = hill.copy() as! NSBezierPath
            fill.line(to: NSPoint(x: pts.last!.x, y: base)); fill.line(to: NSPoint(x: pts[0].x, y: base)); fill.close()
            ink.withAlphaComponent(0.07).setFill(); fill.fill()
            ink.withAlphaComponent(0.7).setStroke(); hill.lineWidth = 1.6; hill.stroke()
            // The lamp at the top of the climb: a small tick, no label.
            let lamp = pts.last!; ink.withAlphaComponent(0.7).setStroke()
            let tick = NSBezierPath(); tick.move(to: lamp); tick.line(to: NSPoint(x: lamp.x, y: lamp.y - 16)); tick.lineWidth = 1.4; tick.stroke()
            // A mark per stone, at its altitude: a dotted drop to the sea, then its rubbing (small) or a ring.
            for id in StoneID.allCases {
                let m = PageArt.mark(id), c = pt(m.along, m.altitude), i = id.rawValue
                faded.setStroke(); let drop = NSBezierPath(); drop.move(to: c); drop.line(to: NSPoint(x: c.x, y: base)); drop.lineWidth = 1; drop.setLineDash([2, 3], count: 2, phase: 0); drop.stroke()
                let badge = NSRect(x: c.x - 15, y: c.y - 40, width: 30, height: 30)
                NSColor(calibratedRed: 0.88, green: 0.82, blue: 0.68, alpha: 1).setFill(); NSBezierPath(ovalIn: badge.insetBy(dx: -3, dy: -3)).fill()
                ink.withAlphaComponent(0.5).setStroke(); let ring = NSBezierPath(ovalIn: badge.insetBy(dx: -3, dy: -3)); ring.lineWidth = 1; ring.stroke()
                if i < notebookSeen.count, notebookSeen[i] {
                    NSGraphicsContext.saveGraphicsState()
                    let t = NSAffineTransform(); t.translateX(by: badge.midX, yBy: badge.midY); t.scale(by: 0.2); t.concat()
                    drawRubbing(i, at: .zero, color: ink.withAlphaComponent(0.85))
                    NSGraphicsContext.restoreGraphicsState()
                } else {
                    ("?" as NSString).draw(in: NSRect(x: badge.minX, y: badge.minY + 4, width: badge.width, height: 20), withAttributes: [.font: serif(16), .foregroundColor: faded, .paragraphStyle: { let q = NSMutableParagraphStyle(); q.alignment = .center; return q }()])
                }
            }
        }
    }

    /// A graphite-rubbing look of each glyph: the stone's carved shape, drawn with a rough stroke.
    private func drawRubbing(_ i: Int, at c: NSPoint, color: NSColor) {
        color.setFill(); color.setStroke()
        func bar(_ rect: NSRect, angle: CGFloat = 0) {
            let path = NSBezierPath(roundedRect: rect, xRadius: 2, yRadius: 2)
            var t = AffineTransform(translationByX: rect.midX, byY: rect.midY); t.rotate(byRadians: angle); t.translate(x: -rect.midX, y: -rect.midY)
            path.transform(using: t); path.fill()
        }
        switch i {
        case 0:      // waves: three offset bars
            let offsets: [CGFloat] = [-8, 8, -8]
            for (k, dx) in offsets.enumerated() { bar(NSRect(x: c.x - 36 + dx, y: c.y - 28 + CGFloat(k) * 28, width: 72, height: 9)) }
        case 1:      // wind: two diagonals
            for dx: CGFloat in [-17, 17] { bar(NSRect(x: c.x + dx - 4.5, y: c.y - 42, width: 9, height: 84), angle: 0.6) }
        default:     // stone: a square
            bar(NSRect(x: c.x - 31, y: c.y - 31, width: 62, height: 62))
        }
    }

    // MARK: Title

    private func drawTitle() {
        // A soft vignette keeps the title legible over any part of the island.
        let grad = NSGradient(colors: [NSColor.black.withAlphaComponent(0.0), NSColor.black.withAlphaComponent(0.45)])
        grad?.draw(in: bounds, relativeCenterPosition: NSPoint(x: 0, y: 0))
        let shadow = NSShadow(); shadow.shadowColor = NSColor.black.withAlphaComponent(0.7); shadow.shadowBlurRadius = 14; shadow.shadowOffset = .zero
        let title: [NSAttributedString.Key: Any] = [.font: serif(78), .foregroundColor: NSColor.white, .kern: 14, .shadow: shadow]
        let sub: [NSAttributedString.Key: Any] = [.font: serif(22), .foregroundColor: NSColor.white.withAlphaComponent(0.85), .kern: 3, .shadow: shadow]
        let pulse = 0.55 + 0.45 * sin(titleTime * 2.2)
        let hint: [NSAttributedString.Key: Any] = [.font: NSFont.systemFont(ofSize: 17, weight: .medium), .foregroundColor: NSColor.white.withAlphaComponent(pulse), .kern: 2, .shadow: shadow]
        func centred(_ s: String, _ attrs: [NSAttributedString.Key: Any], y: CGFloat) {
            let z = (s as NSString).size(withAttributes: attrs)
            (s as NSString).draw(at: NSPoint(x: bounds.midX - z.width / 2, y: y), withAttributes: attrs)
        }
        centred("LANTERNWRIGHT", title, y: bounds.midY - 150)
        centred("THE ISLE OF VARROW", sub, y: bounds.midY - 50)
        centred(titleHasSave ? "CLICK TO CONTINUE" : "CLICK TO BEGIN", hint, y: bounds.maxY - 150)
    }

    // MARK: Pause menu

    private var menuCard: NSRect {
        let w = min(520, bounds.width * 0.86), h: CGFloat = 590
        return NSRect(x: bounds.midX - w / 2, y: bounds.midY - h / 2, width: w, height: h)
    }

    func showMenu() {
        guard !menuOpen else { return }
        menuOpen = true
        newGameArmed = false
        buildMenuControls()
        needsDisplay = true
    }

    func hideMenu() {
        guard menuOpen else { return }
        menuOpen = false
        menuViews.forEach { $0.removeFromSuperview() }
        menuViews = []
        needsDisplay = true
    }

    private func buildMenuControls() {
        menuViews.forEach { $0.removeFromSuperview() }
        menuViews = []
        let c = menuCard
        func label(_ text: String, y: CGFloat) -> NSTextField {
            let l = NSTextField(labelWithString: text)
            l.textColor = NSColor.white.withAlphaComponent(0.85); l.font = .systemFont(ofSize: 14)
            l.frame = NSRect(x: c.minX + 36, y: y, width: 170, height: 20)
            return l
        }
        func slider(_ value: Float, min lo: Double, max hi: Double, y: CGFloat, action: Selector) -> NSSlider {
            let s = NSSlider(value: Double(value), minValue: lo, maxValue: hi, target: self, action: action)
            s.frame = NSRect(x: c.minX + 210, y: y, width: c.width - 246, height: 22)
            return s
        }
        let resume = NSButton(title: "Resume", target: self, action: #selector(menuResume))
        resume.frame = NSRect(x: c.minX + 36, y: c.minY + 86, width: c.width - 72, height: 36); resume.bezelStyle = .rounded; resume.keyEquivalent = "\r"
        let sens = slider(settings.lookSpeed, min: 0.5, max: 1.5, y: c.minY + 150, action: #selector(menuLookSpeed))
        let calm = slider(settings.calmCamera, min: 0, max: 1, y: c.minY + 190, action: #selector(menuCalm))
        let pace = slider(settings.pace, min: 0.7, max: 1.3, y: c.minY + 230, action: #selector(menuPace))
        let vol = slider(settings.volume, min: 0, max: 1, y: c.minY + 270, action: #selector(menuVolume))
        let scale = slider(settings.renderScale, min: 0.5, max: 1, y: c.minY + 310, action: #selector(menuScale))
        let guide = NSSegmentedControl(labels: Guidance.allCases.map(\.title), trackingMode: .selectOne, target: self, action: #selector(menuGuidance))
        guide.selectedSegment = Guidance.allCases.firstIndex(of: settings.guidance) ?? 0
        guide.frame = NSRect(x: c.minX + 210, y: c.minY + 349, width: c.width - 246, height: 24)
        let invert = NSButton(checkboxWithTitle: "Invert vertical look", target: self, action: #selector(menuInvert))
        invert.state = settings.invertY ? .on : .off
        invert.frame = NSRect(x: c.minX + 36, y: c.minY + 392, width: 260, height: 22)
        invert.attributedTitle = NSAttributedString(string: "Invert vertical look", attributes: [.foregroundColor: NSColor.white.withAlphaComponent(0.85), .font: NSFont.systemFont(ofSize: 14)])
        let newGame = NSButton(title: "New game…", target: self, action: #selector(menuNewGame))
        newGame.frame = NSRect(x: c.minX + 36, y: c.maxY - 62, width: 150, height: 32); newGame.bezelStyle = .rounded; newGame.identifier = NSUserInterfaceItemIdentifier("newgame")
        let slip = NSButton(checkboxWithTitle: "Slide on very steep slopes (try it)", target: self, action: #selector(menuSlip))
        slip.state = settings.slipOnSteep ? .on : .off
        slip.frame = NSRect(x: c.minX + 36, y: c.minY + 418, width: 330, height: 22)
        slip.attributedTitle = NSAttributedString(string: "Slide on very steep slopes (try it)", attributes: [.foregroundColor: NSColor.white.withAlphaComponent(0.85), .font: NSFont.systemFont(ofSize: 14)])
        let taa = NSButton(checkboxWithTitle: "Smooth fine detail (anti-aliasing)", target: self, action: #selector(menuTAA))
        taa.state = settings.taa ? .on : .off
        taa.frame = NSRect(x: c.minX + 36, y: c.minY + 444, width: 330, height: 22)
        taa.attributedTitle = NSAttributedString(string: "Smooth fine detail (anti-aliasing)", attributes: [.foregroundColor: NSColor.white.withAlphaComponent(0.85), .font: NSFont.systemFont(ofSize: 14)])
        let mfx = NSButton(checkboxWithTitle: "Sharper upscaling (MetalFX), when resolution is below 100 %", target: self, action: #selector(menuMetalFX))
        mfx.state = settings.metalFX ? .on : .off
        mfx.isEnabled = Renderer.metalFXSupported          // greyed out where the device has no temporal scaler
        mfx.frame = NSRect(x: c.minX + 36, y: c.minY + 466, width: c.width - 72, height: 20)
        mfx.attributedTitle = NSAttributedString(string: "Sharper upscaling (MetalFX), when resolution is below 100 %", attributes: [.foregroundColor: NSColor.white.withAlphaComponent(Renderer.metalFXSupported ? 0.85 : 0.35), .font: NSFont.systemFont(ofSize: 14)])
        let controls = NSButton(title: "Controls…", target: self, action: #selector(menuControls))
        controls.frame = NSRect(x: c.minX + 36, y: c.minY + 494, width: c.width - 72, height: 30); controls.bezelStyle = .rounded
        let quit = NSButton(title: "Quit", target: self, action: #selector(menuQuit))
        quit.frame = NSRect(x: c.maxX - 36 - 110, y: c.maxY - 62, width: 110, height: 32); quit.bezelStyle = .rounded
        menuViews = [resume, label("Look speed", y: c.minY + 152), sens, label("Camera calm", y: c.minY + 192), calm,
                     label("Walking pace", y: c.minY + 232), pace, label("Volume", y: c.minY + 272), vol, label("Render resolution", y: c.minY + 312), scale, label("Guidance", y: c.minY + 352), guide, invert, slip, taa, mfx, controls, newGame, quit]
        for v in menuViews { v.appearance = NSAppearance(named: .darkAqua); addSubview(v) }
    }

    @objc private func menuResume() { onResume?() }
    @objc private func menuQuit() { onQuit?() }
    @objc private func menuControls() { onShowControls?() }
    @objc private func menuTAA(_ b: NSButton) { settings.taa = b.state == .on; onSettingsChanged?(settings) }
    @objc private func menuSlip(_ b: NSButton) { settings.slipOnSteep = b.state == .on; onSettingsChanged?(settings) }
    @objc private func menuLookSpeed(_ s: NSSlider) { settings.lookSpeed = Float(s.doubleValue); onSettingsChanged?(settings) }
    @objc private func menuGuidance(_ s: NSSegmentedControl) { settings.guidance = Guidance.allCases[max(0, min(s.selectedSegment, Guidance.allCases.count - 1))]; onSettingsChanged?(settings) }
    @objc private func menuPace(_ s: NSSlider) { settings.pace = Float(s.doubleValue); onSettingsChanged?(settings) }
    @objc private func menuCalm(_ s: NSSlider) { settings.calmCamera = Float(s.doubleValue); onSettingsChanged?(settings) }
    @objc private func menuVolume(_ s: NSSlider) { settings.volume = Float(s.doubleValue); onSettingsChanged?(settings) }
    @objc private func menuMetalFX(_ b: NSButton) { settings.metalFX = b.state == .on; onSettingsChanged?(settings) }
    @objc private func menuScale(_ s: NSSlider) { settings.renderScale = Float(s.doubleValue); onSettingsChanged?(settings) }
    @objc private func menuInvert(_ b: NSButton) { settings.invertY = b.state == .on; onSettingsChanged?(settings) }
    @objc private func menuNewGame(_ b: NSButton) {
        if newGameArmed { onNewGame?() } else { newGameArmed = true; b.title = "Erase save and restart?"; b.frame.size.width = 210 }
    }

    private func drawMenuCard() {
        NSColor.black.withAlphaComponent(0.5).setFill(); bounds.fill()
        let c = menuCard
        NSGraphicsContext.saveGraphicsState()
        let shadow = NSShadow(); shadow.shadowColor = NSColor.black.withAlphaComponent(0.6); shadow.shadowBlurRadius = 30; shadow.shadowOffset = NSSize(width: 0, height: -8)
        shadow.set()
        NSColor(calibratedRed: 0.13, green: 0.17, blue: 0.22, alpha: 1).setFill()
        NSBezierPath(roundedRect: c, xRadius: 14, yRadius: 14).fill()
        NSGraphicsContext.restoreGraphicsState()
        let title: [NSAttributedString.Key: Any] = [.font: serif(30), .foregroundColor: NSColor.white]
        let hint: [NSAttributedString.Key: Any] = [.font: NSFont.systemFont(ofSize: 12), .foregroundColor: NSColor.white.withAlphaComponent(0.55)]
        ("Paused" as NSString).draw(at: NSPoint(x: c.minX + 36, y: c.minY + 28), withAttributes: title)
        (Controls.pauseHint as NSString).draw(at: NSPoint(x: c.minX + 36, y: c.minY + 62), withAttributes: hint)
    }

    // MARK: Feedback panel

    private var feedbackCard: NSRect {
        let w = min(660, bounds.width * 0.88), h: CGFloat = 330
        return NSRect(x: bounds.midX - w / 2, y: bounds.midY - h / 2, width: w, height: h)
    }

    func showFeedback() {
        guard !feedbackOpen else { return }
        feedbackOpen = true
        let c = feedbackCard
        let scroll = NSScrollView(frame: NSRect(x: c.minX + 28, y: c.minY + 92, width: c.width - 56, height: 150))
        scroll.hasVerticalScroller = true; scroll.borderType = .noBorder; scroll.drawsBackground = true
        scroll.backgroundColor = NSColor(calibratedWhite: 0.97, alpha: 1)
        scroll.appearance = NSAppearance(named: .aqua)      // light field regardless of the system theme
        let tv = NSTextView(frame: NSRect(x: 0, y: 0, width: scroll.contentSize.width, height: scroll.contentSize.height))
        tv.isRichText = false; tv.font = .systemFont(ofSize: 16); tv.textContainerInset = NSSize(width: 8, height: 8)
        tv.isVerticallyResizable = true; tv.autoresizingMask = [.width]
        tv.drawsBackground = true; tv.backgroundColor = NSColor(calibratedWhite: 0.97, alpha: 1)
        tv.textColor = NSColor(calibratedWhite: 0.1, alpha: 1); tv.insertionPointColor = .black
        tv.appearance = NSAppearance(named: .aqua)
        tv.textContainer?.widthTracksTextView = true
        scroll.documentView = tv
        feedbackText = tv
        let send = NSButton(title: "Send", target: self, action: #selector(sendFeedback))
        send.frame = NSRect(x: c.maxX - 28 - 90, y: c.minY + 262, width: 90, height: 32)
        send.bezelStyle = .rounded; send.keyEquivalent = "\r"; send.keyEquivalentModifierMask = .command
        let cancel = NSButton(title: "Cancel", target: self, action: #selector(cancelFeedback))
        cancel.frame = NSRect(x: c.maxX - 28 - 90 - 100, y: c.minY + 262, width: 90, height: 32)
        cancel.bezelStyle = .rounded; cancel.keyEquivalent = "."; cancel.keyEquivalentModifierMask = .command      // ⌘. is the Mac "Cancel"; Esc stays with macOS
        feedbackViews = [scroll, send, cancel]
        feedbackViews.forEach(addSubview)
        window?.makeFirstResponder(tv)
        needsDisplay = true
    }

    func hideFeedback() {
        guard feedbackOpen else { return }
        feedbackOpen = false
        feedbackViews.forEach { $0.removeFromSuperview() }
        feedbackViews = []; feedbackText = nil
        needsDisplay = true
    }

    /// Text typed so far (used by tests and by Send).
    var feedbackString: String { feedbackText?.string ?? "" }
    func setFeedbackString(_ s: String) { feedbackText?.string = s }

    @objc private func sendFeedback() {
        let t = feedbackString.trimmingCharacters(in: .whitespacesAndNewlines)
        if t.isEmpty { onFeedbackCancel?() } else { onFeedbackSubmit?(t) }
    }
    @objc private func cancelFeedback() { onFeedbackCancel?() }

    private func drawFeedbackCard() {
        NSColor.black.withAlphaComponent(0.55).setFill(); bounds.fill()
        let c = feedbackCard
        NSGraphicsContext.saveGraphicsState()
        let shadow = NSShadow(); shadow.shadowColor = NSColor.black.withAlphaComponent(0.6); shadow.shadowBlurRadius = 30; shadow.shadowOffset = NSSize(width: 0, height: -8)
        shadow.set()
        NSColor(calibratedRed: 0.13, green: 0.17, blue: 0.22, alpha: 1).setFill()
        NSBezierPath(roundedRect: c, xRadius: 14, yRadius: 14).fill()
        NSGraphicsContext.restoreGraphicsState()
        let title: [NSAttributedString.Key: Any] = [.font: serif(24), .foregroundColor: NSColor.white]
        let hint: [NSAttributedString.Key: Any] = [.font: NSFont.systemFont(ofSize: 13), .foregroundColor: NSColor.white.withAlphaComponent(0.65)]
        ("Tell me how it feels" as NSString).draw(at: NSPoint(x: c.minX + 28, y: c.minY + 24), withAttributes: title)
        ("What felt wrong, or right? A screenshot of this moment is saved with it." as NSString).draw(at: NSPoint(x: c.minX + 28, y: c.minY + 58), withAttributes: hint)
        ("⌘↩ send     ⌘. cancel" as NSString).draw(at: NSPoint(x: c.minX + 28, y: c.maxY - 34), withAttributes: hint)
    }

    /// The chain (F12.14): a slate card with a named brass pin for each stand reached, an empty ring for the one further on, and `ChainMap.strokes` between and past them.
    private func drawChainMap() {
        let w = min(600, bounds.width * 0.7), h = w * 0.58
        let r = NSRect(x: bounds.midX - w / 2, y: bounds.midY - h / 2, width: w, height: h)
        let shadow = NSShadow(); shadow.shadowColor = NSColor.black.withAlphaComponent(0.55); shadow.shadowBlurRadius = 18; shadow.shadowOffset = NSSize(width: 0, height: -4)
        NSGraphicsContext.saveGraphicsState(); shadow.set()
        NSColor(calibratedRed: 0.15, green: 0.18, blue: 0.19, alpha: 1).setFill(); NSBezierPath(roundedRect: r, xRadius: 8, yRadius: 8).fill()
        NSGraphicsContext.restoreGraphicsState()
        NSColor(calibratedRed: 0.7, green: 0.55, blue: 0.25, alpha: 0.35).setStroke()
        let frame = NSBezierPath(roundedRect: r.insetBy(dx: 10, dy: 10), xRadius: 5, yRadius: 5); frame.lineWidth = 1; frame.stroke()
        func onCard(_ p: (x: Double, y: Double)) -> NSPoint { NSPoint(x: r.minX + 36 + CGFloat(p.x) * (r.width - 72), y: r.minY + 36 + CGFloat(p.y) * (r.height - 72)) }
        let brass = NSColor(calibratedRed: 0.78, green: 0.62, blue: 0.28, alpha: 1)
        brass.withAlphaComponent(0.7).setStroke()
        let line = NSBezierPath(); line.lineWidth = 2
        for s in ChainMap.strokes { line.move(to: onCard(s.a)); line.line(to: onCard(s.b)) }
        line.stroke()
        for (i, pin) in ChainMap.pins.enumerated() {
            let p = onCard(pin), dot = NSRect(x: p.x - 7, y: p.y - 7, width: 14, height: 14)
            if i < ChainMap.reached { brass.setFill(); NSBezierPath(ovalIn: dot).fill() }
            else {                                          // the slate shows through: the links stop short of it
                brass.setStroke(); let ring = NSBezierPath(ovalIn: dot.insetBy(dx: -2, dy: -2)); ring.lineWidth = 2; ring.stroke()
            }
            if let name = ChainMap.names[i] { (name as NSString).draw(at: NSPoint(x: p.x - 8, y: i == 1 ? p.y - 34 : p.y + 14), withAttributes: [.font: serif(16), .foregroundColor: brass]) }
        }
    }

    /// F12.11: the drawing in Maren's ledger: the dome cut open, the chain on its wall, the lamp standing in its column under it, and beside the last pin (an empty ring) the ten marks with a line at the ring's height.
    /// Heights come from the machine itself (`Vessels.lamp.target`), so the drawing cannot disagree with it. (The overlay's y runs down.)
    private func drawDomeSketch(in r: NSRect, ink: NSColor) {
        ink.withAlphaComponent(0.75).setStroke()
        let base = r.maxY, unit = r.height * 0.52          // a full column's height
        func y(_ level: Double) -> CGFloat { base - 14 - unit * CGFloat(level) }
        let shell = NSBezierPath(); shell.lineWidth = 1.6
        let left = r.minX + 20, right = r.maxX - 60, spring = y(1.15)
        shell.move(to: NSPoint(x: left, y: base)); shell.line(to: NSPoint(x: left, y: spring))
        shell.curve(to: NSPoint(x: right, y: spring), controlPoint1: NSPoint(x: left + 40, y: r.minY - 18), controlPoint2: NSPoint(x: right - 40, y: r.minY - 18))
        shell.line(to: NSPoint(x: right, y: base)); shell.line(to: NSPoint(x: left, y: base)); shell.stroke()
        let target = Double(Vessels.lamp.target), last = ChainMap.pins.count - 1
        func onWall(_ p: (x: Double, y: Double)) -> NSPoint { NSPoint(x: left + 26 + CGFloat(p.x) * (right - left - 52), y: y(target + (ChainMap.pins[last].y - p.y) * 1.3)) }
        let pts = ChainMap.pins.map(onWall)
        let line = NSBezierPath(); line.lineWidth = 1; for s in ChainMap.strokes { line.move(to: onWall(s.a)); line.line(to: onWall(s.b)) }; line.stroke()
        ink.setFill()
        for p in pts.dropLast() { NSBezierPath(ovalIn: NSRect(x: p.x - 3.5, y: p.y - 3.5, width: 7, height: 7)).fill() }
        let red = NSColor(calibratedRed: 0.62, green: 0.10, blue: 0.06, alpha: 1)
        red.setStroke()
        let ring = NSBezierPath(ovalIn: NSRect(x: pts[last].x - 6, y: pts[last].y - 6, width: 12, height: 12)); ring.lineWidth = 2; ring.stroke()
        // The lamp's column, the lamp level with the ring.
        ink.withAlphaComponent(0.75).setStroke()
        let mid = (pts[0].x + pts[1].x) / 2, tube = NSBezierPath(rect: NSRect(x: mid - 8, y: y(1), width: 16, height: base - y(1))); tube.lineWidth = 1.2; tube.stroke()
        let level = NSBezierPath(); level.lineWidth = 1; level.setLineDash([4, 3], count: 2, phase: 0)
        level.move(to: NSPoint(x: mid - 8, y: y(target))); level.line(to: NSPoint(x: right + 46, y: y(target))); red.setStroke(); level.stroke()
        red.setFill(); NSBezierPath(ovalIn: NSRect(x: mid - 5, y: y(target) - 5, width: 10, height: 10)).fill()
        // The ten marks, long at both ends and the half, as on every column.
        ink.withAlphaComponent(0.75).setStroke()
        let ticks = NSBezierPath(); ticks.lineWidth = 1.4
        ticks.move(to: NSPoint(x: right + 22, y: y(0))); ticks.line(to: NSPoint(x: right + 22, y: y(1)))
        for t in 0...10 { ticks.move(to: NSPoint(x: right + 22, y: y(Double(t) / 10))); ticks.line(to: NSPoint(x: right + (t % 5 == 0 ? 40 : 33), y: y(Double(t) / 10))) }
        ticks.stroke()
    }

    /// A small sheet of paper, centred, with the note's words and a quiet line saying how to put it away.
    private func drawReading(_ text: String) {
        let width = min(460, bounds.width * 0.6)
        let para = NSMutableParagraphStyle(); para.alignment = .center; para.lineSpacing = 6
        let ink = NSColor(calibratedRed: 0.20, green: 0.15, blue: 0.09, alpha: 1)
        let attrs: [NSAttributedString.Key: Any] = [.font: serif(24), .foregroundColor: ink, .paragraphStyle: para]
        let size = (text as NSString).boundingRect(with: NSSize(width: width - 80, height: 600), options: [.usesLineFragmentOrigin], attributes: attrs).size
        let sketch: CGFloat = text == Story.ledgerHalf ? 190 : 0          // F12.11: Maren's drawing under her words
        let r = NSRect(x: bounds.midX - width / 2, y: bounds.midY - (size.height + 110 + sketch) / 2, width: width, height: size.height + 110 + sketch)
        let shadow = NSShadow(); shadow.shadowColor = NSColor.black.withAlphaComponent(0.5); shadow.shadowBlurRadius = 18; shadow.shadowOffset = NSSize(width: 0, height: -4)
        NSGraphicsContext.saveGraphicsState(); shadow.set()
        NSColor(calibratedRed: 0.91, green: 0.86, blue: 0.73, alpha: 1).setFill()
        NSBezierPath(roundedRect: r, xRadius: 6, yRadius: 6).fill()
        NSGraphicsContext.restoreGraphicsState()
        ink.withAlphaComponent(0.25).setStroke()
        let edge = NSBezierPath(roundedRect: r.insetBy(dx: 8, dy: 8), xRadius: 4, yRadius: 4); edge.lineWidth = 1; edge.stroke()
        (text as NSString).draw(in: NSRect(x: r.minX + 40, y: r.minY + 34, width: width - 80, height: size.height + 4), withAttributes: attrs)
        if sketch > 0 { drawDomeSketch(in: NSRect(x: r.minX + 50, y: r.minY + 34 + size.height + 14, width: width - 100, height: sketch - 24), ink: ink) }
        let hint = "click to put it back" as NSString
        hint.draw(in: NSRect(x: r.minX, y: r.maxY - 38, width: width, height: 20), withAttributes: [.font: serif(13), .foregroundColor: ink.withAlphaComponent(0.55), .paragraphStyle: para])
    }

    private func drawBanner(_ text: String) {
        let width = min(860, bounds.width * 0.82)
        let para = NSMutableParagraphStyle(); para.alignment = .center; para.lineSpacing = 4
        let shadow = NSShadow(); shadow.shadowColor = NSColor.black.withAlphaComponent(0.7); shadow.shadowBlurRadius = 6; shadow.shadowOffset = .zero
        let attrs: [NSAttributedString.Key: Any] = [.font: serif(22), .foregroundColor: NSColor.white, .paragraphStyle: para, .shadow: shadow]
        let size = (text as NSString).boundingRect(with: NSSize(width: width - 48, height: 400), options: [.usesLineFragmentOrigin], attributes: attrs).size
        let r = NSRect(x: bounds.midX - width / 2, y: 54, width: width, height: size.height + 36)
        NSColor.black.withAlphaComponent(0.55).setFill()
        NSBezierPath(roundedRect: r, xRadius: 12, yRadius: 12).fill()
        (text as NSString).draw(in: NSRect(x: r.minX + 24, y: r.minY + 18, width: width - 48, height: size.height + 4), withAttributes: attrs)
    }

    /// The journal marker: a small key cap "J", an amber diamond and "a page is waiting", in the bottom-right corner.
    private func drawPageMarker() {
        let label = "a page is waiting"
        let attrs: [NSAttributedString.Key: Any] = [.font: serif(15), .foregroundColor: NSColor(calibratedRed: 1.0, green: 0.88, blue: 0.6, alpha: 0.95)]
        let size = (label as NSString).size(withAttributes: attrs)
        let w = size.width + 78, h: CGFloat = 34
        let r = NSRect(x: bounds.maxX - w - 22, y: 22, width: w, height: h)
        NSColor.black.withAlphaComponent(0.5).setFill()
        NSBezierPath(roundedRect: r, xRadius: 10, yRadius: 10).fill()
        let key = NSRect(x: r.minX + 9, y: r.minY + 7, width: 20, height: 20)
        NSColor.white.withAlphaComponent(0.85).setStroke()
        let kp = NSBezierPath(roundedRect: key, xRadius: 4, yRadius: 4); kp.lineWidth = 1.2; kp.stroke()
        ("J" as NSString).draw(at: NSPoint(x: key.minX + 5.5, y: key.minY + 2), withAttributes: [.font: NSFont.systemFont(ofSize: 12, weight: .semibold), .foregroundColor: NSColor.white.withAlphaComponent(0.9)])
        let d = NSBezierPath(); let c = NSPoint(x: r.minX + 46, y: r.midY)
        d.move(to: NSPoint(x: c.x, y: c.y + 6)); d.line(to: NSPoint(x: c.x + 5, y: c.y)); d.line(to: NSPoint(x: c.x, y: c.y - 6)); d.line(to: NSPoint(x: c.x - 5, y: c.y)); d.close()
        NSColor(calibratedRed: 1.0, green: 0.78, blue: 0.35, alpha: 1).setFill(); d.fill()
        (label as NSString).draw(at: NSPoint(x: r.minX + 58, y: r.midY - size.height / 2), withAttributes: attrs)
    }

    private func drawToast(_ text: String) {
        let attrs: [NSAttributedString.Key: Any] = [.font: serif(17), .foregroundColor: NSColor.white]
        let size = (text as NSString).size(withAttributes: attrs)
        let r = NSRect(x: bounds.midX - size.width / 2 - 18, y: bounds.maxY - 90, width: size.width + 36, height: size.height + 18)
        NSColor.black.withAlphaComponent(0.6).setFill()
        NSBezierPath(roundedRect: r, xRadius: 10, yRadius: 10).fill()
        (text as NSString).draw(at: NSPoint(x: r.minX + 18, y: r.minY + 9), withAttributes: attrs)
    }

    private func drawWhiteout() {
        NSColor.white.withAlphaComponent(min(1, whiteout)).setFill(); bounds.fill()
        if whiteout > 0.9, let caption = whiteoutCaption {
            let ink = NSColor(calibratedWhite: 0.3, alpha: min(1, (whiteout - 0.9) * 10))
            let attrs: [NSAttributedString.Key: Any] = [.font: serif(40), .foregroundColor: ink, .kern: 2]
            let z = (caption as NSString).size(withAttributes: attrs)
            (caption as NSString).draw(at: NSPoint(x: bounds.midX - z.width / 2, y: bounds.midY - z.height / 2), withAttributes: attrs)
        }
    }

    private func toRoman(_ n: Int) -> String { OverlayView.roman(n) }
    /// The page heading's numeral (pages 1 to 15 now, S04.7; anything else clamps to the ends).
    nonisolated static func roman(_ n: Int) -> String { ["", "I", "II", "III", "IV", "V", "VI", "VII", "VIII", "IX", "X", "XI", "XII", "XIII", "XIV", "XV", "XVI", "XVII", "XVIII", "XIX", "XX"][min(max(n, 0), 20)] }

    // MARK: Headless snapshot

    /// Render this view to a PNG (no window needed).
    func snapshot(to path: String) throws {
        guard let rep = bitmapImageRepForCachingDisplay(in: bounds) else { throw NSError(domain: "overlay", code: 1) }
        cacheDisplay(in: bounds, to: rep)
        guard let png = rep.representation(using: .png, properties: [:]) else { throw NSError(domain: "overlay", code: 2) }
        try FileManager.default.createDirectory(atPath: (path as NSString).deletingLastPathComponent.isEmpty ? "." : (path as NSString).deletingLastPathComponent, withIntermediateDirectories: true)
        try png.write(to: URL(fileURLWithPath: path))
    }
}

/// `--dump-overlay base`: writes base-crosshair.png, -journal.png, -journal-empty.png, -end.png and -feedback.png.
@MainActor
enum OverlayDump {
    static func write(base: String) throws {
        _ = NSApplication.shared
        let backdrop = NSColor(calibratedRed: 0.22, green: 0.30, blue: 0.40, alpha: 1)
        func make() -> OverlayView {
            let v = OverlayView(frame: NSRect(x: 0, y: 0, width: 1600, height: 900))
            v.debugBackdrop = backdrop
            v.pageSlots = [PageSlotGroup(world: "Varrow", found: [true, true, true, true, false]), PageSlotGroup(world: "Glass Wood", found: [false, false, false, false])]      // F05 S4 sample: pages 1-4 found
            return v
        }
        var v = make(); v.captured = true; v.prompt = "Touch the stone"; v.step(dt: 1)
        try v.snapshot(to: base + "-crosshair.png")
        let tabs = { (ilse: Bool, oren: Bool, notebook: Bool) in [OverlayView.TabItem(tab: .ilse, title: "Ilse", unread: ilse), OverlayView.TabItem(tab: .oren, title: "Oren", unread: oren), OverlayView.TabItem(tab: .notebook, title: "Notebook", unread: notebook)] }
        v = make(); v.journalOpen = true; v.pages = JournalContent.pages.filter { $0.number <= 4 }; v.pageIndex = 2; v.tabItems = tabs(false, true, false)       // S03.2: Oren's tab has a page not read yet
        try v.snapshot(to: base + "-journal.png")
        v = make(); v.journalOpen = true; v.pages = JournalContent.pages.filter { $0.number <= 4 }; v.pageIndex = 0; v.tabItems = tabs(false, false, false)      // P02.2: page 1 and its profile, no rubbing yet
        try v.snapshot(to: base + "-profile0.png")
        v.notebookSeen = [true, false, true]
        try v.snapshot(to: base + "-profile2.png")
        v.notebookSeen = [true, true, true]
        try v.snapshot(to: base + "-profile3.png")
        v = make(); v.journalOpen = true; v.artRoute = .ilse; v.pages = [JournalPage(number: 10, text: StoryPages.archivePage(10)!.ilse)]; v.pageIndex = 0; v.tabItems = tabs(true, false, false)       // S05.3: page 10 and the catalogue diagram
        try v.snapshot(to: base + "-catalogue.png")
        v = make(); v.journalOpen = true; v.journalTab = .oren; v.pages = JournalContent.pages.filter { $0.number >= 5 }; v.pageIndex = 0; v.tabItems = tabs(true, false, true)
        try v.snapshot(to: base + "-journal-oren.png")
        v = make(); v.journalOpen = true
        try v.snapshot(to: base + "-journal-empty.png")
        v = make(); v.journalOpen = true; v.pages = [JournalPage(number: 11, text: StoryPages.archivePage(11)!.ilse)]; v.pageIndex = 0; v.tabItems = tabs(true, false, false)       // S04.7: the longest Archive page
        try v.snapshot(to: base + "-archive-page.png")
        // F14.12: the pages that gained lines, in the smallest window, with every world's slots under them.
        for (n, who) in [(7, PageAuthor.oren), (12, .ilse), (12, .oren), (14, .ilse), (14, .oren)] {
            v = make(); v.frame = NSRect(x: 0, y: 0, width: 1000, height: 720); v.journalOpen = true; v.artRoute = who; v.pages = [JournalPage(number: n, text: StoryPages.text(n, route: who)!)]; v.pageIndex = 0; v.tabItems = tabs(false, false, false); v.journalTab = JournalTab.holding(who)
            v.pageSlots = [("Varrow", 5), ("Glass Wood", 4), ("Tide Archive", 6), ("The Two Lamps", 5)].map { PageSlotGroup(world: $0.0, found: Array(repeating: true, count: $0.1)) }
            try v.snapshot(to: base + "-page\(n)-\(who.rawValue).png")
        }
        // F13.5: the longest closing page and the one two hands wrote, with every world's slots under them.
        for e in LampEnding.allCases {
            v = make(); v.journalOpen = true; v.pages = [JournalPage(number: 20, text: StoryPages.closing(e).text)]; v.pageIndex = 0; v.tabItems = tabs(false, false, false); v.journalTab = JournalTab.holding(StoryPages.closing(e).author)
            v.pageSlots = [("Varrow", 5), ("Glass Wood", 4), ("Tide Archive", 6), ("The Two Lamps", 5)].map { PageSlotGroup(world: $0.0, found: Array(repeating: true, count: $0.1)) }
            try v.snapshot(to: base + "-closing-\(e.rawValue).png")
        }
        v = make(); v.journalOpen = true; v.journalTab = .notebook; v.notebookSeen = [true, true, false]; v.notebookStruck = [true, false, false]
        try v.snapshot(to: base + "-notebook.png")
        v = make(); v.journalOpen = true; v.journalTab = .notebook; v.notebookSeen = [true, true, true]; v.notebookStruck = [true, true, true]; v.notebookNotes = [Story.doorNote]
        v.claimCards = Contradictions.all.map { c in OverlayView.ClaimCard(id: c.id, hers: c.hers, his: c.his, rows: c.evidence.enumerated().map { OverlayView.ClaimRow(page: $1.page, excerpt: $1.excerpt, found: true, side: $0 == 0 ? "His" : ($0 == 1 ? "Hers" : "His")) }, status: nil) }
        try v.snapshot(to: base + "-notebook-note.png")
        let big = OverlayView(frame: NSRect(x: 0, y: 0, width: 2560, height: 1440)); big.debugBackdrop = backdrop      // F05 S2: judged at 2560 x 1440 as well
        big.journalOpen = true; big.journalTab = .notebook; big.notebookSeen = v.notebookSeen; big.notebookStruck = v.notebookStruck; big.notebookNotes = v.notebookNotes; big.claimCards = v.claimCards
        try big.snapshot(to: base + "-notebook-note-2560.png")
        v = make(); v.whiteout = 1; v.whiteoutCaption = "The light folds…"
        try v.snapshot(to: base + "-end.png")
        v = make(); v.titleOpen = true; v.titleHasSave = true
        try v.snapshot(to: base + "-title.png")
        v = make(); v.showMenu()
        try v.snapshot(to: base + "-menu.png")
        v = make(); v.showIntro(fromTitle: true); v.introFade = 1
        try v.snapshot(to: base + "-intro.png")
        v = make(); v.showIntro(fromTitle: false); v.introFade = 1
        v.frame = NSRect(x: 0, y: 0, width: 800, height: 520)
        try v.snapshot(to: base + "-intro-small.png")
        v = make(); v.readingMap = true
        try v.snapshot(to: base + "-chainmap.png")
        v = make(); v.readingText = Story.doorNote
        try v.snapshot(to: base + "-reading.png")
        v = make(); v.readingText = Story.ledgerHalf
        try v.snapshot(to: base + "-ledger.png")
        v = make(); v.bannerText = "Oren: \"She would not follow, so I went ahead, and I have waited here since.\""
        try v.snapshot(to: base + "-banner.png")
        v = make(); v.captured = true; v.pageWaiting = true; v.step(dt: 1)
        try v.snapshot(to: base + "-page-marker.png")
        v = make(); v.showFeedback(); v.setFeedbackString("The surf sounds much better, but the dock feels a bit narrow.")
        try v.snapshot(to: base + "-feedback.png")
    }
}
