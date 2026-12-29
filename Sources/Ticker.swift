// The menu bar item: the creature and counters, which briefly give way to a
// session's name.

import AppKit

final class Ticker: NSView {
    struct News {
        let session: String
        let title: String
        let color: NSColor
        var more = 0
    }

    var onWidth: (CGFloat) -> Void = { _ in }
    var news: News?
    private var waiting = 0
    private var finished = 0
    private var working = 0
    var gaze: CGFloat = 1
    /// 0 shows the creature, 1 the name.
    var progress: CGFloat = 0
    private var timer: Timer?
    private var hideTimer: Timer?
    private let font = NSFont.menuBarFont(ofSize: 13)
    private let digitFont = NSFont.monospacedDigitSystemFont(ofSize: 11, weight: .bold)
    private var maxName: CGFloat = 190

    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    func setCounts(waiting: Int, finished: Int, working: Int) {
        guard (waiting, finished, working) != (self.waiting, self.finished, self.working) else { return }
        (self.waiting, self.finished, self.working) = (waiting, finished, working)
        layoutWidth()
    }

    /// Looks the other way while sessions work.
    func glance() {
        guard waiting == 0, working > 0, !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion else { return }
        gaze = -gaze
        needsDisplay = true
    }

    private var mood: Mood {
        if waiting > 0 || (Prefs.look == .eyes && finished > 0) { return .awake }
        if working > 0 { return .looking(gaze) }
        return finished > 0 ? .looking(0) : .asleep
    }

    /// Left eye: waiting for you. Right eye: finished.
    private var eyes: [NSColor?] {
        guard Prefs.look == .eyes else { return [nil, nil] }
        return [waiting > 0 ? .systemOrange : nil, finished > 0 ? .systemBlue : nil]
    }

    func show(_ item: News) {
        var item = item
        if let news, progress > 0 { item.more += news.more + 1 }
        let old = news
        news = item
        let space = room() - moreText().size().width
        // Too little room for a readable name: the counters say enough.
        guard space > 50 else { return news = old }
        maxName = min(190, space)
        animate(to: 1)
        scheduleHide(Prefs.nameSeconds + 0.35)
    }

    /// macOS hides an item that reaches the camera notch, so stop short of it.
    private func room() -> CGFloat {
        guard let window, let screen = window.screen, let right = screen.auxiliaryTopRightArea else { return .infinity }
        // Measured on macOS 27.2: the item's window adds 16 pt, and it vanishes
        // once it comes within about 38 pt of the notch.
        return window.frame.maxX - right.minX - 54
    }

    private func scheduleHide(_ delay: Double) {
        hideTimer?.invalidate()
        let t = Timer(timeInterval: delay, repeats: false) { [weak self] _ in
            guard let self else { return }
            // It stays while the pointer is on it. An item that shrinks away from
            // under the pointer gets no exit event, so ask where the pointer is.
            if self.window?.frame.contains(NSEvent.mouseLocation) == true { return self.scheduleHide(0.6) }
            self.animate(to: 0)
        }
        RunLoop.main.add(t, forMode: .common)
        hideTimer = t
    }

    private func animate(to target: CGFloat) {
        timer?.invalidate()
        let from = progress
        let start = CACurrentMediaTime()
        let length = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion ? 0 : 0.35
        let t = Timer(timeInterval: 1 / 60, repeats: true) { [weak self] t in
            guard let self else { return t.invalidate() }
            let x = length == 0 ? 1 : min(1, (CACurrentMediaTime() - start) / length)
            self.progress = from + (target - from) * CGFloat(1 - pow(1 - x, 3))
            if x >= 1 {
                t.invalidate()
                if target == 0 { self.news = nil }
            }
            self.layoutWidth()
        }
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    func layoutWidth() {
        let counts = Prefs.look == .squares ? squaresWidth : countsText().size().width
        let a = Logo.size.width + (counts > 0 ? 6 + counts : 0)
        let b = news == nil ? a : min(nameText().size().width, maxName) + moreText().size().width
        // No padding here: macOS puts 8 pt on each side, as for every icon.
        onWidth((a + (b - a) * progress).rounded(.up))
        needsDisplay = true
    }

    override func draw(_ dirtyRect: NSRect) {
        let h = bounds.height
        NSBezierPath(rect: NSRect(x: 0, y: 0, width: bounds.width + 2, height: h)).addClip()
        if progress < 0.99, let c = NSGraphicsContext.current?.cgContext {
            c.saveGState()
            c.setAlpha(1 - progress)
            Logo.draw(mood, at: NSPoint(x: 0, y: ((h - Logo.size.height) / 2).rounded() + progress * h), eyes: eyes)
            c.restoreGState()
        }
        if Prefs.look == .squares {
            drawSquares(x: Logo.size.width + 6, shift: progress * h, alpha: 1 - progress)
        } else {
            draw(countsText(), x: Logo.size.width + 6, shift: progress * h, alpha: 1 - progress)
        }
        guard news != nil else { return }
        let name = nameText()
        let w = min(ceil(name.size().width), maxName)
        draw(name, x: 0, shift: (progress - 1) * h, alpha: progress, width: w)
        draw(moreText(), x: w, shift: (progress - 1) * h, alpha: progress)
    }

    private func draw(_ text: NSAttributedString, x: CGFloat, shift: CGFloat, alpha: CGFloat, width: CGFloat? = nil) {
        guard text.length > 0, alpha > 0.01, let c = NSGraphicsContext.current?.cgContext else { return }
        let s = text.size()
        c.saveGState()
        c.setAlpha(alpha)
        text.draw(
            with: NSRect(x: x, y: (bounds.height - s.height) / 2 + shift, width: width ?? ceil(s.width) + 1, height: s.height),
            options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine])
        c.restoreGState()
    }

    private var counts: [(Int, NSColor)] {
        [(waiting, .systemOrange), (finished, .systemBlue)].filter { $0.0 > 0 }
    }

    private func digits(_ n: Int) -> NSAttributedString {
        NSAttributedString(string: "\(n)", attributes: [.font: digitFont, .foregroundColor: NSColor.black])
    }

    private func squareWidth(_ n: Int) -> CGFloat { max(Logo.size.height, ceil(digits(n).size().width) + 7) }

    private var squaresWidth: CGFloat {
        counts.reduce(0) { $0 + squareWidth($1.0) } + CGFloat(max(0, counts.count - 1)) * 3
    }

    /// As tall as the creature, with the number cut out like its eyes.
    private func drawSquares(x: CGFloat, shift: CGFloat, alpha: CGFloat) {
        guard alpha > 0.01, let c = NSGraphicsContext.current?.cgContext else { return }
        let side = Logo.size.height
        let y = ((bounds.height - side) / 2).rounded() + shift
        var x = x
        for (n, color) in counts {
            let w = squareWidth(n), number = digits(n)
            c.saveGState()
            c.setAlpha(alpha)
            c.beginTransparencyLayer(auxiliaryInfo: nil)
            color.setFill()
            NSBezierPath(roundedRect: NSRect(x: x, y: y, width: w, height: side), xRadius: 4, yRadius: 4).fill()
            c.setBlendMode(.clear)
            let baseline = y + (side - digitFont.capHeight) / 2
            number.draw(at: NSPoint(x: x + (w - number.size().width) / 2, y: baseline + digitFont.descender))
            c.endTransparencyLayer()
            c.restoreGState()
            x += w + 3
        }
    }

    private func countsText() -> NSAttributedString {
        let out = NSMutableAttributedString()
        if Prefs.look == .eyes { return out }
        for (n, color) in counts {
            if out.length > 0 { out.append(text("  ")) }
            out.append(dot(color))
            out.append(text("\(n)"))
        }
        return out
    }

    private func nameText() -> NSAttributedString {
        guard let news else { return NSAttributedString() }
        let out = NSMutableAttributedString(attributedString: dot(news.color))
        out.append(text(news.title))
        let style = NSMutableParagraphStyle()
        style.lineBreakMode = .byTruncatingTail
        out.addAttribute(.paragraphStyle, value: style, range: NSRange(location: 0, length: out.length))
        return out
    }

    private func moreText() -> NSAttributedString {
        guard let news, news.more > 0 else { return NSAttributedString() }
        return text("  +\(news.more)", .secondaryLabelColor)
    }

    private func text(_ s: String, _ color: NSColor = .labelColor) -> NSAttributedString {
        NSAttributedString(string: s, attributes: [.font: font, .foregroundColor: color])
    }

    private func dot(_ color: NSColor) -> NSAttributedString {
        NSAttributedString(
            string: "● ",
            attributes: [.font: NSFont.systemFont(ofSize: 9), .foregroundColor: color, .baselineOffset: 1.5])
    }
}
