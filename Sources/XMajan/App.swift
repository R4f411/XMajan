import AppKit

@main
@MainActor
enum Program {
    static let delegate = AppDelegate()

    static func main() {
        let app = NSApplication.shared
        app.delegate = delegate
        app.setActivationPolicy(.regular)
        app.run()
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate, NSMenuItemValidation, BoardViewDelegate {
    private let store = Store()
    private var boards: [BoardDef] = []

    private var window: NSWindow!
    private var boardView: BoardView!
    private var statusBar: StatusBar!
    private var menuView: MenuView!
    private var tipView: TipView!

    private var clock: Timer?
    private var keyMonitor: Any?

    private var game: Game?
    private var selected: Int?
    private var gameOver = false
    private var hintIndex = 0

    // MARK: - Uruchomienie

    func applicationDidFinishLaunching(_ notification: Notification) {
        Language.current = Language.resolve(store.settings.language)
        boards = Assets.loadBoards()
        if boards.isEmpty {
            _ = ask(tr("Nie znaleziono plików gry", "Game files not found"),
                    tr("Brakuje plików gry. Zbuduj aplikację ponownie skryptem build.sh.", "The game files are missing. Rebuild the app with the build.sh script."),
                    [tr("Zakończ", "Quit")], escape: nil)
            NSApp.terminate(nil)
            return
        }
        Assets.preloadSounds()
        repairSettings()
        #if SWIFT_PACKAGE
        NSApp.applicationIconImage = Assets.nsImage("ikona.png")
        #endif
        NSApp.mainMenu = makeMainMenu()
        makeWindow()
        applyAppearance(newGame: true)

        clock = Timer.scheduledTimer(timeInterval: 1, target: self, selector: #selector(tick(_:)), userInfo: nil, repeats: true)
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self = self else { return event }
            return self.handleFunctionKey(event) ? nil : event
        }

        showMenu()
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        perform(#selector(offerSavedGame), with: nil, afterDelay: 0.2)
    }

    /// Zestawy usunięte w nowszej wersji gry zastępuje domyślnymi.
    private func repairSettings() {
        var s = store.settings
        s.tileSet = Assets.known(s.tileSet, in: Assets.tileSets)
        s.background = Assets.known(s.background, in: Assets.backgrounds)
        store.settings = s
    }

    private func makeWindow() {
        let rect = NSRect(x: 0, y: 0, width: 1180, height: 780)
        window = NSWindow(contentRect: rect, styleMask: [.titled, .closable, .miniaturizable, .resizable], backing: .buffered, defer: false)
        window.title = "XMajan"
        window.minSize = NSSize(width: 820, height: 600)
        window.collectionBehavior = [.fullScreenPrimary]
        window.isReleasedWhenClosed = false
        window.delegate = self

        let root = NSView(frame: rect)
        root.wantsLayer = true
        let barHeight: CGFloat = 36

        boardView = BoardView(frame: NSRect(x: 0, y: barHeight, width: rect.width, height: rect.height - barHeight))
        boardView.autoresizingMask = [.width, .height]
        boardView.delegate = self
        root.addSubview(boardView)

        statusBar = StatusBar(frame: NSRect(x: 0, y: 0, width: rect.width, height: barHeight))
        statusBar.autoresizingMask = [.width]
        statusBar.onMenu = { [weak self] in self?.showMainMenu(nil) }
        root.addSubview(statusBar)

        menuView = MenuView(frame: rect, boards: boards)
        menuView.autoresizingMask = [.width, .height]
        menuView.onChoose = { [weak self] board in self?.startBoard(board) }
        menuView.onResume = { [weak self] in self?.resumeGame() }
        menuView.onSettings = { [weak self] in self?.showSettings() }
        root.addSubview(menuView)

        tipView = TipView(frame: NSRect(x: 0, y: 52, width: 100, height: 34))
        tipView.autoresizingMask = [.minXMargin, .maxXMargin]
        tipView.isHidden = true
        root.addSubview(tipView)

        window.contentView = root
        window.center()
        window.setFrameUsingName("OknoGry")
        window.setFrameAutosaveName("OknoGry")
    }

    @objc private func offerSavedGame() {
        guard let saved = store.savedGame else { return }
        store.clearSavedGame()
        guard let board = boards.first(where: { $0.id == saved.boardID }),
              let restored = Game(saved: saved, board: board), !restored.isWon else { return }
        var resume = store.settings.alwaysContinue
        if !resume {
            let answer = ask(tr("Kontynuować zapisaną grę?", "Continue the saved game?"),
                             tr("Plansza \(board.title), pozostało kamieni: \(restored.remaining). Rezygnacja liczy się jako przegrana.",
                                "Board: \(board.title), tiles left: \(restored.remaining). Choosing not to continue counts as a loss."),
                             [tr("Kontynuuj", "Continue"), tr("Nowa gra", "New Game")], escape: 0)
            resume = answer == 0
        }
        if resume {
            begin(restored)
        } else {
            recordResult(restored, win: false)
        }
    }

    // MARK: - Menu programu

    private func menuItem(_ title: String, _ action: Selector?, _ key: String = "", _ modifiers: NSEvent.ModifierFlags = [.command], own: Bool = true) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: key)
        item.keyEquivalentModifierMask = modifiers
        if own { item.target = self }
        return item
    }

    private func makeMainMenu() -> NSMenu {
        let main = NSMenu()

        let appMenu = NSMenu(title: "XMajan")
        appMenu.addItem(menuItem(tr("O grze XMajan", "About XMajan"), #selector(showAbout(_:))))
        appMenu.addItem(NSMenuItem.separator())
        appMenu.addItem(menuItem(tr("Opcje…", "Options…"), #selector(showOptions(_:)), ","))
        appMenu.addItem(NSMenuItem.separator())
        appMenu.addItem(menuItem(tr("Ukryj XMajan", "Hide XMajan"), #selector(NSApplication.hide(_:)), "h", own: false))
        appMenu.addItem(menuItem(tr("Ukryj pozostałe", "Hide Others"), #selector(NSApplication.hideOtherApplications(_:)), "h", [.command, .option], own: false))
        appMenu.addItem(NSMenuItem.separator())
        appMenu.addItem(menuItem(tr("Zakończ XMajan", "Quit XMajan"), #selector(NSApplication.terminate(_:)), "q", own: false))

        let gameMenu = NSMenu(title: tr("Gra", "Game"))
        gameMenu.addItem(menuItem(tr("Menu główne (Esc)", "Main Menu (Esc)"), #selector(showMainMenu(_:)), "l"))
        gameMenu.addItem(NSMenuItem.separator())
        gameMenu.addItem(menuItem(tr("Nowa gra (F2)", "New Game (F2)"), #selector(newGame(_:)), "n"))
        gameMenu.addItem(menuItem(tr("Ta sama plansza od początku", "Restart This Board"), #selector(restartGame(_:)), "r"))
        gameMenu.addItem(NSMenuItem.separator())
        gameMenu.addItem(menuItem(tr("Cofnij", "Undo"), #selector(undoMove(_:)), "z"))
        gameMenu.addItem(menuItem(tr("Wskazówka", "Hint"), #selector(showHint(_:)), "h", []))
        gameMenu.addItem(NSMenuItem.separator())
        gameMenu.addItem(menuItem(tr("Statystyka… (F4)", "Statistics… (F4)"), #selector(showStatistics(_:)), "t"))
        gameMenu.addItem(menuItem(tr("Opcje… (F5)", "Options… (F5)"), #selector(showOptions(_:))))
        gameMenu.addItem(menuItem(tr("Zmień wygląd… (F7)", "Change Appearance… (F7)"), #selector(showAppearance(_:)), "w", [.command, .shift]))

        let languageMenu = NSMenu(title: tr("Język", "Language"))
        for language in Language.allCases {
            let item = menuItem(language.ownName, #selector(chooseLanguage(_:)))
            item.representedObject = language.rawValue
            item.state = language == Language.current ? .on : .off
            languageMenu.addItem(item)
        }

        let windowMenu = NSMenu(title: tr("Okno", "Window"))
        windowMenu.addItem(menuItem(tr("Zminimalizuj", "Minimize"), #selector(NSWindow.performMiniaturize(_:)), "m", own: false))
        windowMenu.addItem(menuItem(tr("Pełny ekran", "Full Screen"), #selector(NSWindow.toggleFullScreen(_:)), "f", [.command, .control], own: false))

        let helpMenu = NSMenu(title: tr("Pomoc", "Help"))
        helpMenu.addItem(menuItem(tr("Jak grać (F1)", "How to Play (F1)"), #selector(showHelp(_:)), "?"))

        for submenu in [appMenu, gameMenu, languageMenu, windowMenu, helpMenu] {
            let holder = NSMenuItem(title: submenu.title, action: nil, keyEquivalent: "")
            holder.submenu = submenu
            main.addItem(holder)
        }
        return main
    }

    @objc private func chooseLanguage(_ sender: Any?) {
        guard let item = sender as? NSMenuItem, let code = item.representedObject as? String else { return }
        store.settings.language = code
        // Menu wymieniamy dopiero po zakończeniu obsługi kliknięcia w nie.
        perform(#selector(applyLanguage), with: nil, afterDelay: 0)
    }

    /// Przełącza wszystkie napisy na język z ustawień. Działa też w trakcie gry.
    @objc private func applyLanguage() {
        Language.current = Language.resolve(store.settings.language)
        NSApp.mainMenu = makeMainMenu()
        menuView.refreshTexts()
        statusBar.refreshTexts()
        tipView.hideTip()
        updateStatus()
        if let g = game, !menuVisible { window.title = windowTitle(g) }
    }

    private func windowTitle(_ g: Game) -> String {
        return "XMajan – \(g.board.title)"
    }

    func validateMenuItem(_ menuItem: NSMenuItem) -> Bool {
        guard let action = menuItem.action else { return true }
        if action == #selector(undoMove(_:)) { return isPlaying && (game?.started ?? false) }
        if action == #selector(showHint(_:)) { return isPlaying }
        if action == #selector(restartGame(_:)) { return isPlaying }
        if action == #selector(showMainMenu(_:)) { return isPlaying }
        if action == #selector(newGame(_:)) { return isPlaying }
        return true
    }

    private var menuVisible: Bool {
        return menuView != nil && !menuView.isHidden
    }

    /// Gra trwa i widać planszę (w menu głównym gra czeka).
    private var isPlaying: Bool {
        return game != nil && !gameOver && !menuVisible
    }

    /// Klawisze funkcyjne i Ctrl+Z.
    private func handleFunctionKey(_ event: NSEvent) -> Bool {
        if NSApp.modalWindow != nil { return false }
        if event.modifierFlags.contains(.control) && event.charactersIgnoringModifiers == "z" {
            undoMove(nil)
            return true
        }
        let modifiers = event.modifierFlags.intersection([.command, .control, .option])
        if isPlaying && modifiers.isEmpty && event.charactersIgnoringModifiers?.lowercased() == "h" {
            showHint(nil)
            return true
        }
        switch event.keyCode {
        case 122: showHelp(nil)
        case 120: newGame(nil)
        case 118: showStatistics(nil)
        case 96: showOptions(nil)
        case 98: showAppearance(nil)
        default: return false
        }
        return true
    }

    // MARK: - Przebieg gry

    /// Menu główne po zakończonej grze, bez możliwości powrotu.
    private func showMenu() {
        game = nil
        gameOver = false
        openMenu()
    }

    /// Wraca do menu głównego w trakcie gry. Rozpoczęta gra czeka i można ją dokończyć.
    @objc private func showMainMenu(_ sender: Any?) {
        guard isPlaying, let g = game else { return }
        if !g.started { game = nil }
        openMenu()
    }

    private func openMenu() {
        select(nil)
        boardView.clearFlash()
        tipView.hideTip()
        boardView.isHidden = true
        statusBar.isHidden = true
        menuView.resumeBoard = game?.board
        menuView.isHidden = false
        window.title = "XMajan"
        window.makeFirstResponder(menuView)
    }

    /// Wraca z menu głównego do przerwanej gry.
    private func resumeGame() {
        guard let g = game, menuVisible else { return }
        showBoard(g)
    }

    private func showBoard(_ g: Game) {
        menuView.isHidden = true
        boardView.isHidden = false
        statusBar.isHidden = false
        window.title = windowTitle(g)
        window.makeFirstResponder(boardView)
        updateStatus()
    }

    private func startBoard(_ board: BoardDef) {
        if let g = game, g.started {
            let answer = ask(tr("Zakończyć rozpoczętą grę?", "End the current game?"),
                             tr("Plansza \(g.board.title) nie jest jeszcze ukończona. Porzucona gra liczy się w statystyce jako przegrana.",
                                "The \(g.board.title) board isn't finished yet. An abandoned game counts as a loss in your statistics."),
                             [tr("Zacznij nową", "Start New Game"), tr("Wróć do gry", "Back to Game")], escape: 1)
            if answer != 0 {
                resumeGame()
                return
            }
            recordResult(g, win: false)
        }
        applyAppearance(newGame: true)
        begin(Game(board: board))
    }

    private func begin(_ newGame: Game) {
        game = newGame
        selected = nil
        gameOver = false
        hintIndex = 0
        boardView.animationsOn = store.settings.animations
        boardView.show(newGame, animated: true)
        showBoard(newGame)
        play("rozdanie")
        if !newGame.started { tip(tr("Łącz wolne kamienie w pary. Klawisz H pokazuje wskazówkę.", "Match free tiles in pairs. Press H for a hint.")) }
    }

    @objc private func tick(_ timer: Timer) {
        guard isPlaying, let g = game, g.started else { return }
        if !NSApp.isActive || window.isMiniaturized { return }
        g.elapsed += 1
        updateStatus()
    }

    private func updateStatus() {
        guard let g = game else { return }
        let pairs = g.availablePairs().count
        let time = formatTime(g.elapsed)
        statusBar.items = [
            tr("Dostępne pary: \(pairs)", "Available pairs: \(pairs)"),
            tr("Pozostałe kamienie: \(g.remaining)", "Tiles left: \(g.remaining)"),
            tr("Wynik: \(g.score)", "Score: \(g.score)"),
            tr("Czas: \(time)", "Time: \(time)")
        ]
    }

    private func select(_ tile: Int?) {
        selected = tile
        boardView.setSelected(tile)
    }

    // MARK: BoardViewDelegate

    func boardClicked(_ tile: Int?) {
        guard let g = game, !gameOver else { return }
        guard let t = tile else {
            select(nil)
            return
        }
        if !g.isFree(t) {
            play("blokada")
            boardView.shake(t)
            if g.geometry.isCovered(t, g.present) {
                tip(tr("Ten kamień jest przykryty innym.", "This tile is covered by another one."))
            } else {
                tip(tr("Ten kamień jest zablokowany z obu stron.", "This tile is blocked on both sides."))
            }
            return
        }
        if let s = selected, s != t, g.canRemove(s, t) {
            removePair(s, t)
        } else if selected == t {
            select(nil)
            play("wybor")
        } else {
            select(t)
            play("wybor")
        }
    }

    func boardRightPressed(_ tile: Int) {
        guard let g = game, !gameOver else { return }
        var same: [Int] = []
        for i in 0..<g.geometry.count where g.present[i] {
            if Face.matches(g.faces[i], g.faces[tile]) && !g.geometry.isCovered(i, g.present) {
                same.append(i)
            }
        }
        boardView.flash(same, image: "para.png", seconds: nil)
    }

    func boardRightReleased() {
        boardView.clearFlash()
    }

    func boardEscapePressed() {
        if selected != nil {
            select(nil)
        } else {
            showMainMenu(nil)
        }
    }

    private func removePair(_ a: Int, _ b: Int) {
        guard let g = game else { return }
        let move = g.remove(a, b)
        hintIndex = 0
        select(nil)
        boardView.clearFlash()
        boardView.removeTiles([a, b])
        play("para")
        updateStatus()
        if g.isWon {
            gameOver = true
            perform(#selector(finishWin), with: nil, afterDelay: 0.7)
        } else if g.availablePairs().isEmpty {
            gameOver = true
            perform(#selector(finishStuck), with: nil, afterDelay: 0.7)
        } else if move.chain >= 2 {
            tip(tr("Seria \(move.chain): +\(move.points) pkt", "Streak \(move.chain): +\(move.points) pts"))
        }
    }

    // MARK: Koniec gry

    @objc private func finishWin() {
        guard let g = game else { return }
        let record = recordResult(g, win: true)
        let s = store.stats[g.board.id] ?? BoardStats()
        play("wygrana")
        boardView.celebrate()
        let time = formatTime(g.elapsed)
        let top = s.best.first?.score ?? g.score
        var text = tr("Wynik: \(g.score) pkt, czas: \(time).", "Score: \(g.score) pts, time: \(time).") + "\n"
        if record {
            text += tr("To nowy rekord tej planszy!", "That's a new record for this board!") + "\n"
        } else {
            text += tr("Najlepszy wynik: \(top) pkt.", "Best score: \(top) pts.") + "\n"
        }
        text += tr("Wygrane: \(s.won) z \(s.played) (\(s.percentage)%).", "Wins: \(s.won) of \(s.played) (\(s.percentage)%).")
        let answer = ask(tr("Wygrana!", "You won!"), text, [tr("Zagraj ponownie", "Play Again"), tr("Zakończ", "Quit")], escape: 0)
        showMenu()
        if answer == 1 { NSApp.terminate(nil) }
    }

    @objc private func finishStuck() {
        guard let g = game else { return }
        play("przegrana")
        let answer = ask(tr("Nie ma już ruchów", "No more moves"),
                         tr("Pozostało kamieni: \(g.remaining), wynik: \(g.score) pkt. Możesz cofnąć ruch i spróbować inaczej.",
                            "Tiles left: \(g.remaining), score: \(g.score) pts. You can undo your last move and try another way."),
                         [tr("Cofnij ruch", "Undo Move"), tr("Ta sama plansza", "Same Board"), tr("Menu główne", "Main Menu")], escape: 0)
        gameOver = false
        if answer == 0 {
            undoMove(nil)
            return
        }
        recordResult(g, win: false)
        if answer == 1 {
            begin(Game(replaying: g))
        } else {
            showMenu()
        }
    }

    @discardableResult
    private func recordResult(_ g: Game, win: Bool) -> Bool {
        var s = store.stats[g.board.id] ?? BoardStats()
        let record = s.record(win: win, score: g.score, seconds: g.elapsed)
        store.stats[g.board.id] = s
        return record
    }

    // MARK: - Polecenia

    @objc private func newGame(_ sender: Any?) {
        showMainMenu(sender)
    }

    @objc private func restartGame(_ sender: Any?) {
        guard isPlaying, let g = game else { return }
        if g.started {
            let answer = ask(tr("Zacząć tę planszę od początku?", "Restart this board?"),
                             tr("Porzucona gra liczy się w statystyce jako przegrana.", "An abandoned game counts as a loss in your statistics."),
                             [tr("Zacznij od początku", "Restart"), tr("Graj dalej", "Keep Playing")], escape: 1)
            if answer != 0 { return }
            recordResult(g, win: false)
        }
        begin(Game(replaying: g))
    }

    @objc private func undoMove(_ sender: Any?) {
        guard isPlaying, let g = game, let move = g.undo() else { return }
        hintIndex = 0
        select(nil)
        boardView.clearFlash()
        boardView.restoreTiles([move.a, move.b])
        play("cofnij")
        updateStatus()
    }

    @objc private func showHint(_ sender: Any?) {
        guard isPlaying, let g = game else { return }
        let pairs = g.availablePairs()
        if pairs.isEmpty { return }
        let pair = pairs[hintIndex % pairs.count]
        hintIndex += 1
        boardView.flash(pair, image: "wskazowka.png", seconds: 2.0)
        play("wskazowka")
    }

    @objc private func showStatistics(_ sender: Any?) {
        let dialog = StatisticsDialog(store: store, boards: boards, selectedID: game?.board.id)
        _ = dialog.run()
    }

    @objc private func showOptions(_ sender: Any?) {
        let dialog = OptionsDialog(settings: store.settings)
        if dialog.run() {
            var s = store.settings
            dialog.apply(to: &s)
            store.settings = s
            boardView.animationsOn = s.animations
            if !s.tips { tipView.hideTip() }
        }
    }

    @objc private func showAppearance(_ sender: Any?) {
        let dialog = AppearanceDialog(settings: store.settings, everything: false)
        if dialog.run() {
            var s = store.settings
            dialog.apply(to: &s)
            store.settings = s
            applyAppearance(newGame: false)
        }
    }

    /// Wszystkie ustawienia w jednym oknie, spod zębatki w menu głównym.
    private func showSettings() {
        let dialog = AppearanceDialog(settings: store.settings, everything: true)
        dialog.onStatistics = { [weak self] in self?.showStatistics(nil) }
        dialog.onHelp = { [weak self] in self?.showHelp(nil) }
        if dialog.run() {
            var s = store.settings
            dialog.apply(to: &s)
            store.settings = s
            if !s.tips { tipView.hideTip() }
            applyAppearance(newGame: false)
            applyLanguage()
        }
    }

    @objc private func showHelp(_ sender: Any?) {
        let dialog = HelpDialog(width: 560, tileSet: store.settings.tileSet)
        _ = dialog.run()
    }

    /// Standardowe okno „O grze” z informacją o autorze i klikalnym linkiem.
    @objc private func showAbout(_ sender: Any?) {
        let address = "https://github.com/R4f411"
        let centered = NSMutableParagraphStyle()
        centered.alignment = .center
        let font = NSFont.systemFont(ofSize: NSFont.smallSystemFontSize)
        let credits = NSMutableAttributedString(string: "Created by R4f411\n", attributes: [
            .font: font,
            .foregroundColor: NSColor.labelColor,
            .paragraphStyle: centered
        ])
        var link: [NSAttributedString.Key: Any] = [.font: font, .paragraphStyle: centered]
        if let url = URL(string: address) { link[.link] = url }
        credits.append(NSAttributedString(string: address, attributes: link))
        NSApp.orderFrontStandardAboutPanel(options: [.credits: credits])
    }

    /// Losowanie wyglądu odbywa się tylko na początku nowej gry.
    private func applyAppearance(newGame: Bool) {
        let s = store.settings
        var tileSet = s.tileSet
        var background = s.background
        if newGame && s.randomTiles, let option = Assets.tileSets.randomElement() { tileSet = option.id }
        if newGame && s.randomBackground, let option = Assets.backgrounds.randomElement() { background = option.id }
        boardView.animationsOn = s.animations
        boardView.setBackground(Assets.cgImage("tlo_\(background).jpg"))
        boardView.petalsOn = background == "sakura"
        boardView.setImages(Assets.tiles(tileSet))
    }

    // MARK: - Pomocnicze

    private func play(_ sound: String) {
        if store.settings.sounds { Assets.play(sound) }
    }

    private func tip(_ text: String) {
        if store.settings.tips { tipView.show(text) }
    }

    /// Zwraca numer naciśniętego przycisku (od zera). `escape` to numer przycisku reagującego na Esc.
    private func ask(_ title: String, _ text: String, _ buttons: [String], escape: Int?) -> Int {
        let alert = NSAlert()
        alert.messageText = title
        alert.informativeText = text
        for (n, name) in buttons.enumerated() {
            let button = alert.addButton(withTitle: name)
            if n > 0, let e = escape, e == n { button.keyEquivalent = "\u{1b}" }
        }
        let response = alert.runModal()
        return response.rawValue - NSApplication.ModalResponse.alertFirstButtonReturn.rawValue
    }

    // MARK: - Zamykanie

    func windowShouldClose(_ sender: NSWindow) -> Bool {
        NSApp.terminate(nil)
        return false
    }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        guard let g = game, g.started, !gameOver else { return .terminateNow }
        if store.settings.alwaysSave {
            store.saveGame(g)
            return .terminateNow
        }
        let answer = ask(tr("Zapisać grę przed wyjściem?", "Save the game before quitting?"),
                         tr("Zapisaną grę dokończysz po ponownym uruchomieniu. Niezapisana liczy się jako przegrana.",
                            "You can finish a saved game next time. An unsaved game counts as a loss."),
                         [tr("Zapisz", "Save"), tr("Nie zapisuj", "Don't Save"), tr("Anuluj", "Cancel")], escape: 2)
        if answer == 0 {
            store.saveGame(g)
            return .terminateNow
        }
        if answer == 1 {
            recordResult(g, win: false)
            return .terminateNow
        }
        return .terminateCancel
    }
}
