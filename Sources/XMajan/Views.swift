import AppKit

// MARK: - Przycisk w kształcie pastylki

final class PillButton: NSView {
    var onClick: (() -> Void)?
    var title: String {
        didSet {
            setAccessibilityLabel(title)
            needsDisplay = true
        }
    }
    private let light: Bool
    private var hovered = false {
        didSet { needsDisplay = true }
    }

    init(title: String, light: Bool) {
        self.title = title
        self.light = light
        super.init(frame: .zero)
        setAccessibilityElement(true)
        setAccessibilityRole(.button)
        setAccessibilityLabel(title)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) nie jest używany")
    }

    private var textAttributes: [NSAttributedString.Key: Any] {
        let dark = NSColor(calibratedRed: 0.07, green: 0.26, blue: 0.31, alpha: 1)
        return [
            .font: NSFont.systemFont(ofSize: 13, weight: .semibold),
            .foregroundColor: light ? dark : NSColor.white
        ]
    }

    /// Szerokość, w której mieści się napis.
    var neededWidth: CGFloat {
        let size = NSAttributedString(string: title, attributes: textAttributes).size()
        return (size.width + 30).rounded(.up)
    }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { return true }

    override func accessibilityPerformPress() -> Bool {
        onClick?()
        return true
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        for area in trackingAreas { removeTrackingArea(area) }
        let options: NSTrackingArea.Options = [.mouseEnteredAndExited, .activeInKeyWindow, .inVisibleRect]
        addTrackingArea(NSTrackingArea(rect: bounds, options: options, owner: self, userInfo: nil))
    }

    override func mouseEntered(with event: NSEvent) { hovered = true }

    override func mouseExited(with event: NSEvent) { hovered = false }

    override func viewDidHide() {
        super.viewDidHide()
        hovered = false
    }

    override func mouseDown(with event: NSEvent) {
        // Klikniecie obsluguje mouseUp; tu tylko nie przepuszczamy go dalej.
    }

    override func mouseUp(with event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        if bounds.contains(point) { onClick?() }
    }

    override func draw(_ dirtyRect: NSRect) {
        let radius = max(1, (bounds.height - 2) / 2)
        let path = NSBezierPath(roundedRect: bounds.insetBy(dx: 1, dy: 1), xRadius: radius, yRadius: radius)
        if light {
            NSColor(calibratedWhite: 1, alpha: hovered ? 0.96 : 0.80).setFill()
            path.fill()
            NSColor(calibratedWhite: 1, alpha: 0.95).setStroke()
        } else {
            NSColor(calibratedWhite: 1, alpha: hovered ? 0.30 : 0.14).setFill()
            path.fill()
            NSColor(calibratedWhite: 1, alpha: hovered ? 0.65 : 0.34).setStroke()
        }
        path.lineWidth = 1
        path.stroke()
        let text = NSAttributedString(string: title, attributes: textAttributes)
        let size = text.size()
        text.draw(at: NSPoint(x: (bounds.width - size.width) / 2, y: (bounds.height - size.height) / 2))
    }
}

// MARK: - Pasek stanu

final class StatusBar: NSView {
    var onMenu: (() -> Void)?
    var items: [String] = [] {
        didSet { if items != oldValue { needsDisplay = true } }
    }
    private let menuButton = PillButton(title: "", light: false)

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        menuButton.onClick = { [weak self] in self?.onMenu?() }
        addSubview(menuButton)
        refreshTexts()
    }

    /// Napisy w bieżącym języku.
    func refreshTexts() {
        menuButton.title = tr("‹ Menu główne", "‹ Main Menu")
        menuButton.toolTip = tr("Wróć do wyboru planszy (Esc)", "Back to board selection (Esc)")
        placeButton()
        needsDisplay = true
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) nie jest używany")
    }

    override func setFrameSize(_ newSize: NSSize) {
        super.setFrameSize(newSize)
        placeButton()
        needsDisplay = true
    }

    private func placeButton() {
        menuButton.frame = NSRect(x: 8, y: 5, width: menuButton.neededWidth, height: max(10, bounds.height - 10))
    }

    override func draw(_ dirtyRect: NSRect) {
        let top = NSColor(calibratedRed: 0.15, green: 0.18, blue: 0.20, alpha: 1)
        let bottom = NSColor(calibratedRed: 0.07, green: 0.09, blue: 0.11, alpha: 1)
        NSGradient(starting: bottom, ending: top)?.draw(in: bounds, angle: 90)
        NSColor(calibratedRed: 0.26, green: 0.29, blue: 0.31, alpha: 1).setFill()
        NSBezierPath(rect: NSRect(x: 0, y: bounds.height - 1, width: bounds.width, height: 1)).fill()
        if items.isEmpty { return }

        let attributes: [NSAttributedString.Key: Any] = [
            .font: NSFont.monospacedDigitSystemFont(ofSize: 13, weight: .medium),
            .foregroundColor: NSColor(calibratedRed: 0.95, green: 0.93, blue: 0.86, alpha: 1)
        ]
        let texts = items.map { NSAttributedString(string: $0, attributes: attributes) }
        var textWidth: CGFloat = 0
        for text in texts { textWidth += text.size().width }
        let left = menuButton.frame.maxX + 8
        let gap = max(8, (bounds.width - left - textWidth) / CGFloat(texts.count))
        var x = left
        for text in texts {
            let size = text.size()
            NSColor(calibratedWhite: 1, alpha: 0.13).setFill()
            NSBezierPath(rect: NSRect(x: x, y: 8, width: 1, height: bounds.height - 16)).fill()
            text.draw(at: NSPoint(x: x + gap / 2, y: (bounds.height - size.height) / 2))
            x += size.width + gap
        }
    }
}

// MARK: - Dymek z poradą

final class TipView: NSView {
    private var message = ""
    private let textAttributes: [NSAttributedString.Key: Any] = [
        .font: NSFont.systemFont(ofSize: 14, weight: .medium),
        .foregroundColor: NSColor.white
    ]

    /// Nie przechwytuje kliknięć.
    override func hitTest(_ point: NSPoint) -> NSView? { return nil }

    func show(_ text: String) {
        guard let parent = superview else { return }
        message = text
        let size = NSAttributedString(string: text, attributes: textAttributes).size()
        let w = (size.width + 36).rounded(.up)
        let h = (size.height + 18).rounded(.up)
        frame = NSRect(x: ((parent.bounds.width - w) / 2).rounded(), y: 52, width: w, height: h)
        isHidden = false
        needsDisplay = true
        NSObject.cancelPreviousPerformRequests(withTarget: self)
        perform(#selector(hideTip), with: nil, afterDelay: 2.4)
    }

    @objc func hideTip() {
        isHidden = true
    }

    override func draw(_ dirtyRect: NSRect) {
        let path = NSBezierPath(roundedRect: bounds.insetBy(dx: 1, dy: 1), xRadius: 10, yRadius: 10)
        NSColor(calibratedWhite: 0, alpha: 0.78).setFill()
        path.fill()
        NSColor(calibratedRed: 0.91, green: 0.75, blue: 0.41, alpha: 0.7).setStroke()
        path.stroke()
        let text = NSAttributedString(string: message, attributes: textAttributes)
        let size = text.size()
        text.draw(at: NSPoint(x: (bounds.width - size.width) / 2, y: (bounds.height - size.height) / 2))
    }
}

// MARK: - Okrągły przycisk z zębatką

final class GearButton: NSView {
    var onClick: (() -> Void)?
    private var hoverArea: NSTrackingArea?
    private var hovered = false {
        didSet { needsDisplay = true }
    }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        setAccessibilityElement(true)
        setAccessibilityRole(.button)
        refreshTexts()
    }

    /// Napisy w bieżącym języku.
    func refreshTexts() {
        toolTip = tr("Ustawienia", "Settings")
        setAccessibilityLabel(tr("Ustawienia", "Settings"))
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) nie jest używany")
    }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { return true }

    override func accessibilityPerformPress() -> Bool {
        onClick?()
        return true
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let old = hoverArea { removeTrackingArea(old) }
        let options: NSTrackingArea.Options = [.mouseEnteredAndExited, .activeInKeyWindow, .inVisibleRect]
        let area = NSTrackingArea(rect: bounds, options: options, owner: self, userInfo: nil)
        addTrackingArea(area)
        hoverArea = area
    }

    override func mouseEntered(with event: NSEvent) { hovered = true }

    override func mouseExited(with event: NSEvent) { hovered = false }

    override func viewDidHide() {
        super.viewDidHide()
        hovered = false
    }

    override func mouseDown(with event: NSEvent) {
        // Kliknięcie obsługuje mouseUp; tu tylko nie przepuszczamy go dalej.
    }

    override func mouseUp(with event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        if bounds.contains(point) {
            hovered = false
            onClick?()
        }
    }

    override func draw(_ dirtyRect: NSRect) {
        let circle = NSBezierPath(ovalIn: bounds.insetBy(dx: 2, dy: 2))
        NSColor(calibratedWhite: 1, alpha: hovered ? 0.97 : 0.84).setFill()
        circle.fill()
        NSColor(calibratedWhite: 1, alpha: 0.95).setStroke()
        circle.lineWidth = 1
        circle.stroke()

        if hovered {
            NSColor(calibratedRed: 0.91, green: 0.34, blue: 0.45, alpha: 1).setFill()
        } else {
            NSColor(calibratedRed: 0.07, green: 0.26, blue: 0.31, alpha: 1).setFill()
        }
        let center = NSPoint(x: bounds.midX, y: bounds.midY)
        let turn: CGFloat = hovered ? CGFloat.pi / 8 : 0
        gear(center: center, radius: bounds.width * 0.31, turn: turn).fill()
    }

    /// Zębatka: osiem zębów i otwór w środku.
    private func gear(center: NSPoint, radius: CGFloat, turn: CGFloat) -> NSBezierPath {
        let path = NSBezierPath()
        let teeth = 8
        let root = radius * 0.76
        let step = 2 * CGFloat.pi / CGFloat(teeth)
        for i in 0..<teeth {
            let a = turn + CGFloat(i) * step
            let angles: [CGFloat] = [a - step * 0.27, a - step * 0.17, a + step * 0.17, a + step * 0.27, a + step * 0.5]
            let radii: [CGFloat] = [root, radius, radius, root, root]
            for k in 0..<angles.count {
                let x = center.x + radii[k] * cos(angles[k])
                let y = center.y + radii[k] * sin(angles[k])
                if path.isEmpty {
                    path.move(to: NSPoint(x: x, y: y))
                } else {
                    path.line(to: NSPoint(x: x, y: y))
                }
            }
        }
        path.close()
        let hole = radius * 0.36
        path.appendOval(in: NSRect(x: center.x - hole, y: center.y - hole, width: hole * 2, height: hole * 2))
        path.windingRule = .evenOdd
        return path
    }
}

// MARK: - Menu wyboru planszy

final class BoardCard: NSView {
    let board: BoardDef
    var onClick: (() -> Void)?
    var onHover: (() -> Void)?
    var isSelected = false {
        didSet { if isSelected != oldValue { needsDisplay = true } }
    }
    private let thumbnail: NSImage?
    private let glass: NSImage?

    init(board: BoardDef, glass: NSImage?) {
        self.board = board
        self.glass = glass
        thumbnail = Assets.nsImage("plansza_\(board.id).png")
        super.init(frame: .zero)
        setAccessibilityElement(true)
        setAccessibilityRole(.button)
        refreshTexts()
    }

    /// Napisy w bieżącym języku.
    func refreshTexts() {
        setAccessibilityLabel(tr("Plansza \(board.title)", "\(board.title) board"))
        needsDisplay = true
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) nie jest używany")
    }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { return true }

    override func accessibilityPerformPress() -> Bool {
        onClick?()
        return true
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        for area in trackingAreas { removeTrackingArea(area) }
        let options: NSTrackingArea.Options = [.mouseEnteredAndExited, .activeInKeyWindow, .inVisibleRect]
        addTrackingArea(NSTrackingArea(rect: bounds, options: options, owner: self, userInfo: nil))
    }

    override func mouseEntered(with event: NSEvent) { onHover?() }

    override func mouseDown(with event: NSEvent) { onHover?() }

    override func mouseUp(with event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        if bounds.contains(point) { onClick?() }
    }

    override func draw(_ dirtyRect: NSRect) {
        let path = NSBezierPath(roundedRect: bounds.insetBy(dx: 2, dy: 2), xRadius: 20, yRadius: 20)

        // Matowe szkło: rozmyty fragment tła i biała mgiełka.
        NSGraphicsContext.saveGraphicsState()
        path.addClip()
        if let image = glass, let parent = superview {
            let art = MenuView.artRect(in: parent.bounds)
            let target = art.offsetBy(dx: -frame.minX, dy: -frame.minY)
            image.draw(in: target, from: .zero, operation: .sourceOver, fraction: 1)
        }
        NSColor(calibratedWhite: 1, alpha: isSelected ? 0.62 : 0.36).setFill()
        path.fill()
        NSGraphicsContext.restoreGraphicsState()

        if isSelected {
            NSColor(calibratedRed: 0.91, green: 0.34, blue: 0.45, alpha: 1).setStroke()
            path.lineWidth = 3.5
        } else {
            NSColor(calibratedWhite: 1, alpha: 0.8).setStroke()
            path.lineWidth = 1.5
        }
        path.stroke()

        if let image = thumbnail, image.size.width > 0, image.size.height > 0 {
            let area = NSRect(x: 16, y: 42, width: bounds.width - 32, height: bounds.height - 56)
            let scale = min(area.width / image.size.width, area.height / image.size.height)
            let w = image.size.width * scale
            let h = image.size.height * scale
            let target = NSRect(x: area.midX - w / 2, y: area.midY - h / 2, width: w, height: h)
            NSGraphicsContext.current?.imageInterpolation = .high
            image.draw(in: target, from: .zero, operation: .sourceOver, fraction: 1)
        }
        let attributes: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 17, weight: .semibold),
            .foregroundColor: NSColor(calibratedRed: 0.07, green: 0.26, blue: 0.31, alpha: 1)
        ]
        let text = NSAttributedString(string: board.title, attributes: attributes)
        let size = text.size()
        text.draw(at: NSPoint(x: (bounds.width - size.width) / 2, y: 25 - size.height / 2))
    }
}

final class MenuView: NSView {
    var onChoose: ((BoardDef) -> Void)?
    var onResume: (() -> Void)?
    var onSettings: (() -> Void)?
    /// Plansza przerwanej gry; nil chowa przycisk powrotu.
    var resumeBoard: BoardDef? {
        didSet { refreshResumeButton() }
    }
    private var cards: [BoardCard] = []
    private var selectedIndex = 0
    private let background: NSImage?
    private let resumeButton = PillButton(title: "", light: true)
    private let gearButton = GearButton(frame: NSRect(x: 0, y: 0, width: 48, height: 48))

    // Wymiary obrazu menu i położenie środka słońca, na którym stoi tytuł.
    private static let artWidth: CGFloat = 2560
    private static let artHeight: CGFloat = 1600
    private static let sunTop: CGFloat = 250

    /// Prostokąt, w którym obraz wypełnia widok z zachowaniem proporcji.
    static func artRect(in area: NSRect) -> NSRect {
        let scale = max(area.width / artWidth, area.height / artHeight)
        let w = artWidth * scale
        let h = artHeight * scale
        return NSRect(x: (area.width - w) / 2, y: (area.height - h) / 2, width: w, height: h)
    }

    init(frame frameRect: NSRect, boards: [BoardDef]) {
        background = Assets.nsImage("menu.jpg")
        super.init(frame: frameRect)
        let glass = Assets.nsImage("menu_szklo.jpg")
        for (n, board) in boards.enumerated() {
            let card = BoardCard(board: board, glass: glass)
            card.onHover = { [weak self] in self?.select(n) }
            card.onClick = { [weak self] in self?.onChoose?(board) }
            addSubview(card)
            cards.append(card)
        }
        resumeButton.isHidden = true
        resumeButton.onClick = { [weak self] in self?.onResume?() }
        addSubview(resumeButton)
        gearButton.onClick = { [weak self] in self?.onSettings?() }
        addSubview(gearButton)
        select(0)
        arrange()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) nie jest używany")
    }

    override var acceptsFirstResponder: Bool { return true }

    /// Napisy w bieżącym języku.
    func refreshTexts() {
        for card in cards { card.refreshTexts() }
        gearButton.refreshTexts()
        refreshResumeButton()
        needsDisplay = true
    }

    private func refreshResumeButton() {
        if let board = resumeBoard {
            resumeButton.title = tr("‹ Wróć do gry: \(board.title)", "‹ Back to Game: \(board.title)")
        }
        resumeButton.isHidden = resumeBoard == nil
        arrange()
    }

    override func setFrameSize(_ newSize: NSSize) {
        super.setFrameSize(newSize)
        arrange()
    }

    private func select(_ index: Int) {
        selectedIndex = index
        for (n, card) in cards.enumerated() { card.isSelected = (n == index) }
    }

    /// Środek słońca, liczony od dołu widoku.
    private var sunCenter: CGFloat {
        let art = MenuView.artRect(in: bounds)
        return art.maxY - art.height * MenuView.sunTop / MenuView.artHeight
    }

    private var titleSize: CGFloat {
        return min(64, max(36, bounds.height * 0.066))
    }

    private func arrange() {
        needsDisplay = true
        resumeButton.frame = NSRect(x: 20, y: bounds.height - 52, width: resumeButton.neededWidth, height: 32)
        gearButton.frame = NSRect(x: bounds.width - 66, y: 14, width: 48, height: 48)

        let columns = 3
        let rows = max(1, (cards.count + columns - 1) / columns)
        let side: CGFloat = 44
        let gap: CGFloat = 22
        let bottom: CGFloat = 74
        let top = sunCenter - titleSize * 0.62 - 26
        let gridW = min(bounds.width - 2 * side, 1240)
        let gridH = min(top - bottom, 820)
        let w = (gridW - gap * CGFloat(columns - 1)) / CGFloat(columns)
        let h = (gridH - gap * CGFloat(rows - 1)) / CGFloat(rows)
        if w < 20 || h < 20 { return }
        let left = (bounds.width - gridW) / 2
        let first = top - (top - bottom - gridH) / 2
        for (n, card) in cards.enumerated() {
            let column = CGFloat(n % columns)
            let row = CGFloat(n / columns)
            let x = left + column * (w + gap)
            let y = first - h - row * (h + gap)
            card.frame = NSRect(x: x.rounded(), y: y.rounded(), width: w.rounded(), height: h.rounded())
            card.needsDisplay = true
        }
    }

    override func draw(_ dirtyRect: NSRect) {
        NSColor(calibratedRed: 0.55, green: 0.75, blue: 0.78, alpha: 1).setFill()
        NSBezierPath(rect: bounds).fill()
        NSGraphicsContext.current?.imageInterpolation = .high
        if let image = background {
            image.draw(in: MenuView.artRect(in: bounds), from: .zero, operation: .sourceOver, fraction: 1)
        }

        // Cienie pod kartami plansz.
        for card in cards {
            NSGraphicsContext.saveGraphicsState()
            let shadow = NSShadow()
            shadow.shadowColor = NSColor(calibratedRed: 0.04, green: 0.15, blue: 0.21, alpha: 0.38)
            shadow.shadowBlurRadius = 16
            shadow.shadowOffset = NSSize(width: 0, height: -5)
            shadow.set()
            NSColor.white.setFill()
            NSBezierPath(roundedRect: card.frame.insetBy(dx: 3, dy: 3), xRadius: 20, yRadius: 20).fill()
            NSGraphicsContext.restoreGraphicsState()
        }

        let size = titleSize
        let base = NSFont.systemFont(ofSize: size, weight: .bold)
        var titleFont = base
        if let descriptor = base.fontDescriptor.withDesign(.serif), let serif = NSFont(descriptor: descriptor, size: size) {
            titleFont = serif
        }
        drawCentered("XMajan", font: titleFont, centerY: sunCenter + size * 0.30)
        drawCentered(tr("Wybierz planszę", "Choose a board"), font: NSFont.systemFont(ofSize: 17, weight: .medium), centerY: sunCenter - size * 0.62)
    }

    private func drawCentered(_ string: String, font: NSFont, centerY: CGFloat) {
        let attributes: [NSAttributedString.Key: Any] = [
            .font: font,
            .foregroundColor: NSColor(calibratedRed: 0.07, green: 0.26, blue: 0.31, alpha: 1)
        ]
        let text = NSAttributedString(string: string, attributes: attributes)
        let s = text.size()
        text.draw(at: NSPoint(x: (bounds.width - s.width) / 2, y: centerY - s.height / 2))
    }

    override func keyDown(with event: NSEvent) {
        var next = selectedIndex
        switch event.keyCode {
        case 123: next -= 1
        case 124: next += 1
        case 125: next += 3
        case 126: next -= 3
        case 36, 49, 76:
            if selectedIndex < cards.count { onChoose?(cards[selectedIndex].board) }
            return
        case 53:
            if resumeBoard != nil {
                onResume?()
            } else {
                super.keyDown(with: event)
            }
            return
        default:
            super.keyDown(with: event)
            return
        }
        if next >= 0 && next < cards.count { select(next) }
    }
}
