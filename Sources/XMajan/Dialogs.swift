import AppKit

// MARK: - Wspólna podstawa okien dialogowych

@MainActor
class Dialog: NSObject, NSWindowDelegate {
    let window: NSWindow
    let content: NSView
    let width: CGFloat
    let height: CGFloat

    init(title: String, width: CGFloat, height: CGFloat) {
        let rect = NSRect(x: 0, y: 0, width: width, height: height)
        let w = NSWindow(contentRect: rect, styleMask: [.titled, .closable], backing: .buffered, defer: false)
        let v = NSView(frame: rect)
        w.contentView = v
        w.title = title
        w.isReleasedWhenClosed = false
        window = w
        content = v
        self.width = width
        self.height = height
        super.init()
        w.delegate = self
    }

    /// Przyciski w prawym dolnym rogu.
    func addButtons(ok: String, cancel: String?) {
        let okButton = NSButton(title: ok, target: self, action: #selector(acceptPressed(_:)))
        okButton.bezelStyle = .rounded
        okButton.keyEquivalent = "\r"
        okButton.frame = NSRect(x: width - 120, y: 14, width: 104, height: 32)
        content.addSubview(okButton)
        if let title = cancel {
            let cancelButton = NSButton(title: title, target: self, action: #selector(cancelPressed(_:)))
            cancelButton.bezelStyle = .rounded
            cancelButton.keyEquivalent = "\u{1b}"
            cancelButton.frame = NSRect(x: width - 228, y: 14, width: 104, height: 32)
            content.addSubview(cancelButton)
        }
    }

    func addLabel(_ text: String, x: CGFloat, y: CGFloat, width w: CGFloat, height h: CGFloat, bold: Bool = false) -> NSTextField {
        let label = NSTextField(wrappingLabelWithString: text)
        label.isSelectable = false
        label.font = bold ? NSFont.boldSystemFont(ofSize: 13) : NSFont.systemFont(ofSize: 13)
        label.frame = NSRect(x: x, y: y, width: w, height: h)
        content.addSubview(label)
        return label
    }

    @objc func acceptPressed(_ sender: Any?) {
        NSApp.stopModal(withCode: .OK)
    }

    @objc func cancelPressed(_ sender: Any?) {
        NSApp.stopModal(withCode: .cancel)
    }

    func windowWillClose(_ notification: Notification) {
        if NSApp.modalWindow === window { NSApp.stopModal(withCode: .cancel) }
    }

    /// Zwraca true po zatwierdzeniu przyciskiem OK.
    func run() -> Bool {
        window.center()
        let response = NSApp.runModal(for: window)
        window.orderOut(nil)
        return response == .OK
    }
}

// MARK: - Opcje

/// Opcje gry w kolejności, w jakiej pokazują je okna Opcje i Ustawienia.
private var optionTitles: [String] {
    return [
        tr("Odtwarzaj dźwięki", "Play sounds"),
        tr("Pokazuj porady", "Show tips"),
        tr("Wyświetlaj animacje", "Show animations"),
        tr("Zawsze zapisuj grę przy wyjściu", "Always save game on exit"),
        tr("Zawsze kontynuuj zapisaną grę", "Always continue saved game")
    ]
}

private extension Settings {
    /// Wartości opcji w tej samej kolejności co `optionTitles`.
    var optionValues: [Bool] {
        get { return [sounds, tips, animations, alwaysSave, alwaysContinue] }
        set {
            sounds = newValue[0]
            tips = newValue[1]
            animations = newValue[2]
            alwaysSave = newValue[3]
            alwaysContinue = newValue[4]
        }
    }
}

@MainActor
final class OptionsDialog: Dialog {
    private var boxes: [NSButton] = []

    init(settings: Settings) {
        super.init(title: tr("Opcje", "Options"), width: 430, height: 260)
        let values = settings.optionValues
        var y = height - 48
        for (n, title) in optionTitles.enumerated() {
            let box = NSButton(checkboxWithTitle: title, target: nil, action: nil)
            box.state = values[n] ? .on : .off
            box.frame = NSRect(x: 24, y: y, width: width - 48, height: 22)
            content.addSubview(box)
            boxes.append(box)
            y -= 32
        }
        addButtons(ok: "OK", cancel: tr("Anuluj", "Cancel"))
    }

    func apply(to settings: inout Settings) {
        settings.optionValues = boxes.map { $0.state == .on }
    }
}

// MARK: - Statystyki

@MainActor
final class StatisticsDialog: Dialog {
    private let store: Store
    private let boards: [BoardDef]
    private let popup: NSPopUpButton
    private var scoresLabel: NSTextField?
    private var statsLabel: NSTextField?

    init(store: Store, boards: [BoardDef], selectedID: String?) {
        self.store = store
        self.boards = boards
        popup = NSPopUpButton(frame: NSRect(x: 92, y: 286, width: 220, height: 28), pullsDown: false)
        super.init(title: tr("Statystyka", "Statistics"), width: 560, height: 336)

        _ = addLabel(tr("Plansza:", "Board:"), x: 24, y: 290, width: 66, height: 20, bold: true)
        for board in boards { popup.addItem(withTitle: board.title) }
        if let id = selectedID, let index = boards.firstIndex(where: { $0.id == id }) {
            popup.selectItem(at: index)
        }
        popup.target = self
        popup.action = #selector(boardChanged(_:))
        content.addSubview(popup)

        _ = addLabel(tr("Najlepsze wyniki", "Best scores"), x: 24, y: 246, width: 240, height: 20, bold: true)
        scoresLabel = addLabel("", x: 24, y: 52, width: 270, height: 190)
        _ = addLabel(tr("Rozgrywki", "Games"), x: 310, y: 246, width: 220, height: 20, bold: true)
        statsLabel = addLabel("", x: 310, y: 52, width: 234, height: 190)

        let reset = NSButton(title: tr("Wyzeruj", "Reset"), target: self, action: #selector(resetPressed(_:)))
        reset.bezelStyle = .rounded
        reset.frame = NSRect(x: 16, y: 14, width: 104, height: 32)
        content.addSubview(reset)
        addButtons(ok: tr("Zamknij", "Close"), cancel: nil)
        refresh()
    }

    @objc private func boardChanged(_ sender: Any?) {
        refresh()
    }

    @objc private func resetPressed(_ sender: Any?) {
        let alert = NSAlert()
        alert.messageText = tr("Wyzerować całą statystykę?", "Reset all statistics?")
        alert.informativeText = tr("Wyniki ze wszystkich plansz zostaną usunięte. Tego nie można cofnąć.", "Results for all boards will be deleted. This can't be undone.")
        alert.addButton(withTitle: tr("Wyzeruj", "Reset"))
        let cancel = alert.addButton(withTitle: tr("Anuluj", "Cancel"))
        cancel.keyEquivalent = "\u{1b}"
        if alert.runModal() == .alertFirstButtonReturn {
            store.stats = [:]
            refresh()
        }
    }

    private func refresh() {
        let index = popup.indexOfSelectedItem
        guard index >= 0 && index < boards.count else { return }
        let s = store.stats[boards[index].id] ?? BoardStats()

        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: tr("pl_PL", "en_GB"))
        formatter.dateStyle = .short
        formatter.timeStyle = .none
        var lines: [String] = []
        for (n, entry) in s.best.enumerated() {
            let day = formatter.string(from: entry.date)
            let points = tr("pkt", "pts")
            lines.append("\(n + 1).  \(entry.score) \(points)   \(formatTime(entry.seconds))   \(day)")
        }
        scoresLabel?.stringValue = lines.isEmpty ? tr("Brak wygranych na tej planszy.", "No wins on this board yet.") : lines.joined(separator: "\n\n")

        var streak = tr("brak", "none")
        if s.currentStreak > 0 { streak = tr("\(s.currentStreak) wygr.", "\(s.currentStreak) won") }
        if s.currentStreak < 0 { streak = tr("\(-s.currentStreak) przegr.", "\(-s.currentStreak) lost") }
        let info: [String] = [
            tr("Rozegrane: \(s.played)", "Played: \(s.played)"),
            tr("Wygrane: \(s.won)", "Won: \(s.won)"),
            tr("Procent wygranych: \(s.percentage)%", "Win rate: \(s.percentage)%"),
            tr("Najdłuższa seria wygranych: \(s.longestWins)", "Longest winning streak: \(s.longestWins)"),
            tr("Najdłuższa seria przegranych: \(s.longestLosses)", "Longest losing streak: \(s.longestLosses)"),
            tr("Bieżąca seria: \(streak)", "Current streak: \(streak)")
        ]
        statsLabel?.stringValue = info.joined(separator: "\n\n")
    }
}

// MARK: - Wygląd i Ustawienia

@MainActor
final class AppearanceDialog: Dialog {
    var onStatistics: (() -> Void)?
    var onHelp: (() -> Void)?
    private var tileButtons: [NSButton] = []
    private var backgroundButtons: [NSButton] = []
    private var optionBoxes: [NSButton] = []
    private let randomTilesBox: NSButton
    private let randomBackgroundBox: NSButton
    private let languagePopup = NSPopUpButton(frame: NSRect(x: 622, y: 134, width: 200, height: 28), pullsDown: false)

    /// `everything` dokłada pod wyglądem pozostałe opcje gry (okno pod zębatką w menu głównym).
    init(settings: Settings, everything: Bool) {
        randomTilesBox = NSButton(checkboxWithTitle: tr("Losuj zestaw kamieni w każdej grze", "Random tile set in every game"), target: nil, action: nil)
        randomBackgroundBox = NSButton(checkboxWithTitle: tr("Losuj tło w każdej grze", "Random background in every game"), target: nil, action: nil)
        let up: CGFloat = everything ? 132 : 0
        super.init(title: everything ? tr("Ustawienia", "Settings") : tr("Zmień wygląd", "Change Appearance"), width: 900, height: 446 + up)
        let inner = width - 48
        let tileGap: CGFloat = 12
        let tileCount = CGFloat(Assets.tileSets.count)
        let tileWidth = ((inner - tileGap * (tileCount - 1)) / tileCount).rounded(.down)
        let backGap: CGFloat = 6
        let backCount = CGFloat(Assets.backgrounds.count)
        let backWidth = ((inner - backGap * (backCount - 1)) / backCount).rounded(.down)

        _ = addLabel(tr("Kamienie", "Tiles"), x: 24, y: 414 + up, width: 300, height: 20, bold: true)
        for (n, option) in Assets.tileSets.enumerated() {
            let x = 24 + CGFloat(n) * (tileWidth + tileGap)
            let button = NSButton(frame: NSRect(x: x, y: 278 + up, width: tileWidth, height: 130))
            let images = Assets.tiles(option.id)
            if images.count > 22 {
                button.image = NSImage(cgImage: images[22], size: NSSize(width: 62, height: 80))
            }
            configure(button, option.name, selected: option.id == settings.tileSet)
            button.action = #selector(tilePressed(_:))
            tileButtons.append(button)
        }
        randomTilesBox.state = settings.randomTiles ? .on : .off
        randomTilesBox.frame = NSRect(x: 24, y: 248 + up, width: 400, height: 22)
        content.addSubview(randomTilesBox)

        _ = addLabel(tr("Tło planszy", "Board background"), x: 24, y: 212 + up, width: 300, height: 20, bold: true)
        for (n, option) in Assets.backgrounds.enumerated() {
            let x = 24 + CGFloat(n) * (backWidth + backGap)
            let button = NSButton(frame: NSRect(x: x, y: 102 + up, width: backWidth, height: 104))
            if let image = Assets.nsImage("mini_\(option.id).jpg") {
                image.size = NSSize(width: 104, height: 65)
                button.image = image
            }
            configure(button, option.name, selected: option.id == settings.background)
            button.action = #selector(backgroundPressed(_:))
            backgroundButtons.append(button)
        }
        randomBackgroundBox.state = settings.randomBackground ? .on : .off
        randomBackgroundBox.frame = NSRect(x: 24, y: 70 + up, width: 400, height: 22)
        content.addSubview(randomBackgroundBox)

        if everything { addGameOptions(settings) }
        addButtons(ok: "OK", cancel: tr("Anuluj", "Cancel"))
    }

    /// Opcje gry w dwóch kolumnach, wybór języka oraz wejście do statystyki i instrukcji.
    private func addGameOptions(_ settings: Settings) {
        _ = addLabel(tr("Gra", "Game"), x: 24, y: 168, width: 300, height: 20, bold: true)
        let values = settings.optionValues
        for (n, title) in optionTitles.enumerated() {
            let box = NSButton(checkboxWithTitle: title, target: nil, action: nil)
            box.state = values[n] ? .on : .off
            let column = CGFloat(n / 3)
            let row = CGFloat(n % 3)
            box.frame = NSRect(x: 24 + column * 300, y: 138 - row * 28, width: 290, height: 22)
            content.addSubview(box)
            optionBoxes.append(box)
        }
        // Podpis w obu językach, żeby dało się wrócić z tego, którego się nie zna.
        _ = addLabel("Język / Language", x: 624, y: 168, width: 240, height: 20, bold: true)
        for language in Language.allCases { languagePopup.addItem(withTitle: language.ownName) }
        languagePopup.selectItem(withTitle: Language.current.ownName)
        content.addSubview(languagePopup)

        addSideButton(tr("Statystyka…", "Statistics…"), x: 16, action: #selector(statisticsPressed(_:)))
        addSideButton(tr("Jak grać…", "How to Play…"), x: 142, action: #selector(helpPressed(_:)))
    }

    private func addSideButton(_ title: String, x: CGFloat, action: Selector) {
        let button = NSButton(title: title, target: self, action: action)
        button.bezelStyle = .rounded
        button.frame = NSRect(x: x, y: 14, width: 120, height: 32)
        content.addSubview(button)
    }

    @objc private func statisticsPressed(_ sender: Any?) {
        onStatistics?()
    }

    @objc private func helpPressed(_ sender: Any?) {
        onHelp?()
    }

    private func configure(_ button: NSButton, _ title: String, selected: Bool) {
        button.title = title
        button.imagePosition = .imageAbove
        button.imageScaling = .scaleProportionallyDown
        button.bezelStyle = .regularSquare
        button.setButtonType(.pushOnPushOff)
        button.state = selected ? .on : .off
        button.target = self
        content.addSubview(button)
    }

    @objc private func tilePressed(_ sender: NSButton) {
        for button in tileButtons { button.state = button === sender ? .on : .off }
        randomTilesBox.state = .off
    }

    @objc private func backgroundPressed(_ sender: NSButton) {
        for button in backgroundButtons { button.state = button === sender ? .on : .off }
        randomBackgroundBox.state = .off
    }

    func apply(to settings: inout Settings) {
        if let n = tileButtons.firstIndex(where: { $0.state == .on }) {
            settings.tileSet = Assets.tileSets[n].id
        }
        if let n = backgroundButtons.firstIndex(where: { $0.state == .on }) {
            settings.background = Assets.backgrounds[n].id
        }
        settings.randomTiles = randomTilesBox.state == .on
        settings.randomBackground = randomBackgroundBox.state == .on
        if !optionBoxes.isEmpty {
            settings.optionValues = optionBoxes.map { $0.state == .on }
            let index = languagePopup.indexOfSelectedItem
            if index >= 0 { settings.language = Language.allCases[index].rawValue }
        }
    }
}

// MARK: - Pomoc

@MainActor
final class HelpDialog: Dialog {
    init(width: CGFloat, tileSet: String) {
        super.init(title: tr("Pomoc", "Help"), width: width, height: 640)
        let scroll = NSTextView.scrollableTextView()
        scroll.frame = NSRect(x: 0, y: 60, width: width, height: height - 60)
        scroll.autoresizingMask = [.width, .height]
        if let textView = scroll.documentView as? NSTextView {
            textView.isEditable = false
            textView.textContainerInset = NSSize(width: 18, height: 16)
            textView.textStorage?.setAttributedString(HelpDialog.text(tileSet))
        }
        content.addSubview(scroll)
        addButtons(ok: tr("Zamknij", "Close"), cancel: nil)
    }

    private static let heading: [NSAttributedString.Key: Any] = [
        .font: NSFont.boldSystemFont(ofSize: 15),
        .foregroundColor: NSColor.labelColor
    ]
    private static let strong: [NSAttributedString.Key: Any] = [
        .font: NSFont.boldSystemFont(ofSize: 13),
        .foregroundColor: NSColor.labelColor
    ]
    private static let body: [NSAttributedString.Key: Any] = [
        .font: NSFont.systemFont(ofSize: 13),
        .foregroundColor: NSColor.labelColor
    ]

    private static func section(_ title: String, _ content: String) -> NSAttributedString {
        let result = NSMutableAttributedString()
        result.append(NSAttributedString(string: title + "\n", attributes: heading))
        result.append(NSAttributedString(string: content + "\n\n", attributes: body))
        return result
    }

    /// Grupa kamieni, które pasują do siebie mimo różnych obrazków: nazwy, obrazki i zasada.
    private static func group(_ title: String, _ faces: [Int], _ rule: String, _ tileSet: String) -> NSAttributedString {
        let result = NSMutableAttributedString()
        result.append(NSAttributedString(string: title + "\n", attributes: strong))
        let images = Assets.tiles(tileSet)
        let size = NSSize(width: 54, height: 70)
        for face in faces where face < images.count {
            let attachment = NSTextAttachment(data: nil, ofType: nil)
            attachment.image = NSImage(cgImage: images[face], size: size)
            attachment.bounds = NSRect(origin: .zero, size: size)
            result.append(NSAttributedString(attachment: attachment))
            result.append(NSAttributedString(string: "  ", attributes: body))
        }
        result.append(NSAttributedString(string: "\n" + rule + "\n\n", attributes: body))
        return result
    }

    private static func text(_ tileSet: String) -> NSAttributedString {
        let result = NSMutableAttributedString()
        result.append(section(
            tr("Cel gry", "Goal"),
            tr("Zdejmij z planszy wszystkie 144 kamienie, łącząc je w pary.",
               "Remove all 144 tiles from the board by matching them in pairs.")))
        result.append(section(
            tr("Które kamienie są wolne", "Which tiles are free"),
            tr("Kamień możesz zdjąć, gdy nic na nim nie leży i ma odsłonięty lewy lub prawy bok. Każde rozdanie ma co najmniej jedno rozwiązanie.",
               "You can take a tile when nothing lies on top of it and its left or right side is open. Every deal has at least one solution.")))
        result.append(section(
            tr("Co pasuje do siebie", "What matches"),
            tr("Kamienie muszą być identyczne. Są tylko dwa wyjątki: kwiaty i pory roku. Te kamienie nie mają cyfr, tylko wspólny znaczek w lewym górnym rogu. Ten sam znaczek oznacza, że pasują do siebie.",
               "Tiles must be identical. There are only two exceptions: flowers and seasons. Those tiles have no digits, only a shared mark in the top left corner. The same mark means they match.")))
        result.append(group(
            tr("Kwiaty: śliwa, orchidea, chryzantema, bambus", "Flowers: plum, orchid, chrysanthemum, bamboo"),
            [34, 35, 36, 37],
            tr("Znaczek: kwiatek. Każdy kwiat pasuje do każdego innego kwiatu.",
               "Mark: a small flower. Any flower matches any other flower."),
            tileSet))
        result.append(group(
            tr("Pory roku: wiosna, lato, jesień, zima", "Seasons: spring, summer, autumn, winter"),
            [38, 39, 40, 41],
            tr("Znaczek: czterokolorowe kółko. Każda pora roku pasuje do każdej innej pory roku.",
               "Mark: a four-colored circle. Any season matches any other season."),
            tileSet))
        let note = tr("Kwiat nie pasuje do pory roku. W zestawie Sakura kwiaty wiśni z cyfrą to koła, więc muszą mieć tę samą cyfrę.",
                      "A flower doesn't match a season. In the Sakura set, cherry blossoms with a digit are circles, so they must have the same digit.")
        result.append(NSAttributedString(string: note + "\n\n", attributes: body))
        result.append(section(
            tr("Punktacja", "Scoring"),
            tr("Para: 2 punkty. Jeśli poprzednia para była z tej samej klasy (znaki, bambusy, koła, wiatry, smoki, kwiaty, pory roku): +2. Jeśli była dokładnie taka sama: +4. Od trzeciej pary z tej samej klasy z rzędu: dodatkowe +2. Cofnięcie ruchu odbiera punkty za parę i jeszcze 1 punkt.",
               "A pair: 2 points. If the previous pair was of the same class (characters, bamboos, circles, winds, dragons, flowers, seasons): +2. If it was exactly the same: +4. From the third pair of the same class in a row: another +2. Undoing a move takes back the points for the pair and 1 extra point.")))
        result.append(section(
            tr("Mysz", "Mouse"),
            tr("Kliknij dwa pasujące kamienie. Przytrzymaj prawy przycisk na kamieniu, żeby zobaczyć wszystkie pasujące, które widać na planszy.",
               "Click two matching tiles. Hold the right button on a tile to see all matching tiles visible on the board.")))
        result.append(section(
            tr("Klawiatura", "Keyboard"),
            tr("Strzałki wybierają wolny kamień, spacja lub Enter zaznacza, Esc odznacza.",
               "Arrow keys pick a free tile, Space or Enter selects it, Esc deselects it.")))
        result.append(section(
            tr("Powrót do menu", "Back to the menu"),
            tr("Przycisk „Menu główne” na dole okna albo klawisz Esc. Rozpoczęta gra poczeka: wrócisz do niej przyciskiem „Wróć do gry” lub ponownie klawiszem Esc.",
               "Use the “Main Menu” button at the bottom of the window or press Esc. Your game will wait: return to it with the “Back to Game” button or by pressing Esc again.")))
        result.append(section(
            tr("Ustawienia", "Settings"),
            tr("Zębatka w prawym dolnym rogu menu głównego otwiera wszystkie ustawienia: kamienie, tło, język i opcje gry. Te same opcje znajdziesz na górnej belce.",
               "The gear in the bottom right corner of the main menu opens all settings: tiles, background, language and game options. You'll find the same options in the menu bar at the top of the screen.")))
        result.append(section(
            tr("Skróty", "Shortcuts"),
            tr("Esc: menu główne\n⌘N lub F2: nowa gra\n⌘R: ta sama plansza od początku\n⌘Z lub Ctrl+Z: cofnij ruch\nH: wskazówka\nF4: statystyka\nF5 lub ⌘,: opcje\nF7: zmień wygląd\nF1: pomoc",
               "Esc: main menu\n⌘N or F2: new game\n⌘R: restart this board\n⌘Z or Ctrl+Z: undo\nH: hint\nF4: statistics\nF5 or ⌘,: options\nF7: change appearance\nF1: help")))
        return result
    }
}
