import AppKit
import QuartzCore

@MainActor
protocol BoardViewDelegate: AnyObject {
    /// nil oznacza kliknięcie poza kamieniami.
    func boardClicked(_ tile: Int?)
    func boardRightPressed(_ tile: Int)
    func boardRightReleased()
    func boardEscapePressed()
}

private final class TileNode {
    let tile = CALayer()
    let shadow = CALayer()
    let mark = CALayer()
    let hover = CALayer()
    let focus = CALayer()
}

final class BoardView: NSView {
    weak var delegate: BoardViewDelegate?
    var animationsOn = true {
        didSet { if animationsOn != oldValue { refreshPetals() } }
    }
    /// Płatki wiśni opadające w tle, za kamieniami (motyw Sakura).
    var petalsOn = false {
        didSet { if petalsOn != oldValue { refreshPetals() } }
    }

    private var game: Game?
    private var images: [CGImage] = []
    private var nodes: [Int: TileNode] = [:]

    private var selectedTile: Int?
    private var flashed: [Int] = []
    private var flashImage = "wskazowka.png"
    private var hoveredTile: Int?
    private var focusedTile: Int?
    private var rightButtonHeld = false

    private let backgroundLayer = CALayer()
    private let petalsLayer = CALayer()
    private var petals: CAEmitterLayer?
    private let boardLayer = CALayer()
    private let effectsLayer = CALayer()

    private var tileW: CGFloat = 60
    private var tileH: CGFloat = 80
    private var step: CGFloat = 8
    private var originX: CGFloat = 0
    private var originTop: CGFloat = 0

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        let root = CALayer()
        root.backgroundColor = NSColor.black.cgColor
        root.masksToBounds = true
        layer = root
        wantsLayer = true
        backgroundLayer.contentsGravity = .resizeAspectFill
        backgroundLayer.masksToBounds = true
        root.addSublayer(backgroundLayer)
        root.addSublayer(petalsLayer)
        root.addSublayer(boardLayer)
        root.addSublayer(effectsLayer)
        relayout()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) nie jest używany")
    }

    override var acceptsFirstResponder: Bool { return true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { return true }

    override func setFrameSize(_ newSize: NSSize) {
        super.setFrameSize(newSize)
        relayout()
    }

    // MARK: - Wygląd

    func setBackground(_ image: CGImage?) {
        quietly { backgroundLayer.contents = image }
    }

    private func refreshPetals() {
        petals?.removeFromSuperlayer()
        petals = nil
        guard petalsOn && animationsOn, let image = Assets.cgImage("platek.png") else { return }
        let cell = CAEmitterCell()
        cell.contents = image
        cell.birthRate = 2.2
        cell.lifetime = 26
        cell.velocity = 42
        cell.velocityRange = 16
        cell.emissionLongitude = -CGFloat.pi / 2
        cell.emissionRange = CGFloat.pi / 7
        cell.xAcceleration = -1.5
        cell.yAcceleration = -1
        cell.spin = 0.5
        cell.spinRange = 1.6
        cell.scale = 0.26
        cell.scaleRange = 0.12
        let emitter = CAEmitterLayer()
        emitter.emitterShape = .line
        emitter.emitterCells = [cell]
        petals = emitter
        petalsLayer.addSublayer(emitter)
        placePetals()
    }

    private func placePetals() {
        guard let emitter = petals else { return }
        emitter.frame = bounds
        emitter.emitterPosition = CGPoint(x: bounds.midX, y: bounds.height + 24)
        emitter.emitterSize = CGSize(width: bounds.width * 1.1, height: 1)
    }

    func setImages(_ newImages: [CGImage]) {
        images = newImages
        quietly {
            for (i, node) in nodes { node.tile.contents = image(for: i) }
        }
    }

    private func image(for tile: Int) -> CGImage? {
        guard let game = game else { return nil }
        let face = game.faces[tile]
        return face < images.count ? images[face] : nil
    }

    // MARK: - Pokazanie gry

    func show(_ newGame: Game, animated: Bool) {
        NSObject.cancelPreviousPerformRequests(withTarget: self)
        game = newGame
        selectedTile = nil
        flashed = []
        hoveredTile = nil
        focusedTile = nil
        quietly {
            for (_, node) in nodes {
                node.tile.removeFromSuperlayer()
                node.shadow.removeFromSuperlayer()
            }
            nodes.removeAll()
            effectsLayer.sublayers?.forEach { $0.removeFromSuperlayer() }
            updateMetrics()
            for i in 0..<newGame.geometry.count where newGame.present[i] {
                addNode(i)
            }
        }
        if animated && animationsOn { animateDeal() }
    }

    private func addNode(_ i: Int) {
        guard let game = game, nodes[i] == nil else { return }
        let node = TileNode()
        node.tile.contents = image(for: i)
        node.tile.minificationFilter = .trilinear
        node.shadow.contents = Assets.cgImage("cien.png")
        node.hover.contents = Assets.cgImage("najazd.png")
        node.focus.contents = Assets.cgImage("fokus.png")
        for overlay in [node.mark, node.hover, node.focus] {
            overlay.isHidden = true
            node.tile.addSublayer(overlay)
        }
        let z = CGFloat(game.geometry.zs[i]) * 1000
        node.shadow.zPosition = z
        node.tile.zPosition = CGFloat(drawOrder(i)) + 500
        boardLayer.addSublayer(node.shadow)
        boardLayer.addSublayer(node.tile)
        nodes[i] = node
        place(node, i)
    }

    /// Kolejność malowania: warstwa, a w warstwie od prawego górnego rogu do lewego dolnego.
    private func drawOrder(_ i: Int) -> Int {
        guard let g = game?.geometry else { return 0 }
        return g.zs[i] * 1000 + (g.ys[i] - g.xs[i]) + 100
    }

    // MARK: - Geometria

    private func updateMetrics() {
        guard let g = game?.geometry else { return }
        let depthRatio = Assets.depth / Assets.faceWidth
        let heightRatio = Assets.faceHeight / Assets.faceWidth
        let levels = CGFloat(g.maxZ + 1)
        let columns = CGFloat(g.columns)
        let rows = CGFloat(g.rows)
        let margin: CGFloat = 26
        let availableW = max(100, bounds.width - 2 * margin)
        let availableH = max(100, bounds.height - 2 * margin)
        let byWidth = availableW / (columns + levels * depthRatio)
        let byHeight = availableH / (rows * heightRatio + levels * depthRatio)
        let fitted = max(12, min(byWidth, byHeight, 130))
        tileW = (fitted * 2).rounded(.down) / 2
        tileH = tileW * heightRatio
        step = tileW * depthRatio
        let totalW = columns * tileW + levels * step
        let totalH = rows * tileH + levels * step
        originX = ((bounds.width - totalW) / 2 + step).rounded()
        originTop = ((bounds.height - totalH) / 2 + CGFloat(g.maxZ) * step).rounded()
    }

    /// Prostokąt lica kamienia (układ widoku: y rośnie w górę).
    private func faceRect(_ i: Int) -> CGRect {
        guard let g = game?.geometry else { return .zero }
        let z = CGFloat(g.zs[i])
        let x = originX + CGFloat(g.xs[i] - g.minX) / 2 * tileW + z * step
        let top = originTop + CGFloat(g.ys[i] - g.minY) / 2 * tileH - z * step
        return CGRect(x: x, y: bounds.height - top - tileH, width: tileW, height: tileH)
    }

    /// Lico razem ze ściankami po lewej i od dołu.
    private func imageRect(_ i: Int) -> CGRect {
        let face = faceRect(i)
        return CGRect(x: face.minX - step, y: face.minY - step, width: tileW + step, height: tileH + step)
    }

    private func place(_ node: TileNode, _ i: Int) {
        let rect = imageRect(i)
        node.tile.frame = rect
        let inner = CGRect(origin: .zero, size: rect.size)
        node.mark.frame = inner
        node.hover.frame = inner
        node.focus.frame = inner
        let m = Assets.shadowMargin * tileW / Assets.faceWidth
        node.shadow.frame = rect.insetBy(dx: -m, dy: -m)
    }

    private func relayout() {
        quietly {
            backgroundLayer.frame = bounds
            petalsLayer.frame = bounds
            placePetals()
            boardLayer.frame = bounds
            effectsLayer.frame = bounds
            updateMetrics()
            for (i, node) in nodes { place(node, i) }
        }
    }

    private func quietly(_ work: () -> Void) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        work()
        CATransaction.commit()
    }

    // MARK: - Zaznaczenia

    func setSelected(_ tile: Int?) {
        let old = selectedTile
        selectedTile = tile
        if let o = old { refreshMark(o) }
        if let t = tile { refreshMark(t) }
    }

    /// Podświetla kamienie; `seconds == nil` oznacza: do odwołania.
    func flash(_ tiles: [Int], image: String, seconds: Double?) {
        clearFlash()
        flashed = tiles
        flashImage = image
        for i in tiles {
            refreshMark(i)
            if seconds != nil, animationsOn, let node = nodes[i] {
                let pulse = CABasicAnimation(keyPath: "opacity")
                pulse.fromValue = 1.0
                pulse.toValue = 0.15
                pulse.duration = 0.3
                pulse.autoreverses = true
                pulse.repeatCount = 3
                node.mark.add(pulse, forKey: "pulse")
            }
        }
        if let s = seconds {
            perform(#selector(clearFlash), with: nil, afterDelay: s)
        }
    }

    @objc func clearFlash() {
        NSObject.cancelPreviousPerformRequests(withTarget: self, selector: #selector(clearFlash), object: nil)
        let old = flashed
        flashed = []
        for i in old {
            nodes[i]?.mark.removeAllAnimations()
            refreshMark(i)
        }
    }

    private func refreshMark(_ i: Int) {
        guard let node = nodes[i] else { return }
        quietly {
            if flashed.contains(i) {
                node.mark.contents = Assets.cgImage(flashImage)
                node.mark.isHidden = false
            } else if selectedTile == i {
                node.mark.contents = Assets.cgImage("wybor.png")
                node.mark.isHidden = false
            } else {
                node.mark.isHidden = true
            }
        }
    }

    private func setHovered(_ tile: Int?) {
        if hoveredTile == tile { return }
        quietly {
            if let old = hoveredTile { nodes[old]?.hover.isHidden = true }
            if let new = tile { nodes[new]?.hover.isHidden = false }
        }
        hoveredTile = tile
    }

    private func setFocused(_ tile: Int?) {
        if focusedTile == tile { return }
        quietly {
            if let old = focusedTile { nodes[old]?.focus.isHidden = true }
            if let new = tile { nodes[new]?.focus.isHidden = false }
        }
        focusedTile = tile
    }

    // MARK: - Animacje

    private func animateDeal() {
        let sorted = nodes.keys.sorted { drawOrder($0) < drawOrder($1) }
        var delay = 0.0
        for i in sorted {
            guard let node = nodes[i] else { continue }
            let start = CACurrentMediaTime() + delay
            let fade = CABasicAnimation(keyPath: "opacity")
            fade.fromValue = 0.0
            fade.toValue = 1.0
            fade.duration = 0.18
            fade.beginTime = start
            fade.fillMode = .backwards
            let drop = CABasicAnimation(keyPath: "transform.translation.y")
            drop.fromValue = 44.0
            drop.toValue = 0.0
            drop.duration = 0.28
            drop.beginTime = start
            drop.fillMode = .backwards
            drop.timingFunction = CAMediaTimingFunction(name: .easeOut)
            node.tile.add(fade, forKey: "dealFade")
            node.shadow.add(fade, forKey: "dealFade")
            node.tile.add(drop, forKey: "dealDrop")
            delay += 0.006
        }
    }

    func removeTiles(_ tiles: [Int]) {
        for i in tiles {
            if hoveredTile == i { hoveredTile = nil }
            if focusedTile == i { focusedTile = nil }
            if selectedTile == i { selectedTile = nil }
            guard let node = nodes.removeValue(forKey: i) else { continue }
            let layer = node.tile
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            node.shadow.removeFromSuperlayer()
            node.mark.isHidden = true
            node.hover.isHidden = true
            node.focus.isHidden = true
            if animationsOn {
                CATransaction.setCompletionBlock { layer.removeFromSuperlayer() }
                layer.zPosition = 9000
                layer.opacity = 0
                let fade = CABasicAnimation(keyPath: "opacity")
                fade.fromValue = 1.0
                fade.toValue = 0.0
                let grow = CABasicAnimation(keyPath: "transform.scale")
                grow.fromValue = 1.0
                grow.toValue = 1.25
                let group = CAAnimationGroup()
                group.animations = [fade, grow]
                group.duration = 0.32
                group.timingFunction = CAMediaTimingFunction(name: .easeIn)
                layer.add(group, forKey: "out")
            } else {
                layer.removeFromSuperlayer()
            }
            CATransaction.commit()
        }
    }

    func restoreTiles(_ tiles: [Int]) {
        quietly {
            for i in tiles { addNode(i) }
        }
        if !animationsOn { return }
        for i in tiles {
            guard let node = nodes[i] else { continue }
            let fade = CABasicAnimation(keyPath: "opacity")
            fade.fromValue = 0.0
            fade.toValue = 1.0
            fade.duration = 0.22
            node.tile.add(fade, forKey: "in")
            node.shadow.add(fade, forKey: "in")
        }
    }

    func shake(_ tile: Int) {
        guard animationsOn, let node = nodes[tile] else { return }
        let shake = CAKeyframeAnimation(keyPath: "transform.translation.x")
        shake.values = [0.0, -5.0, 5.0, -3.0, 3.0, 0.0]
        shake.duration = 0.3
        node.tile.add(shake, forKey: "shake")
    }

    /// Deszcz płatków po wygranej.
    func celebrate() {
        guard animationsOn, let petal = Assets.cgImage("platek.png") else { return }
        let emitter = CAEmitterLayer()
        emitter.frame = bounds
        emitter.emitterPosition = CGPoint(x: bounds.midX, y: bounds.height + 30)
        emitter.emitterShape = .line
        emitter.emitterSize = CGSize(width: bounds.width, height: 1)
        let cell = CAEmitterCell()
        cell.contents = petal
        cell.birthRate = 34
        cell.lifetime = 10
        cell.velocity = 100
        cell.velocityRange = 50
        cell.emissionLongitude = -CGFloat.pi / 2
        cell.emissionRange = CGFloat.pi / 5
        cell.yAcceleration = -26
        cell.spin = 1.0
        cell.spinRange = 2.5
        cell.scale = 0.38
        cell.scaleRange = 0.18
        emitter.emitterCells = [cell]
        effectsLayer.addSublayer(emitter)
    }

    // MARK: - Mysz

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        for area in trackingAreas { removeTrackingArea(area) }
        let options: NSTrackingArea.Options = [.mouseMoved, .mouseEnteredAndExited, .activeInKeyWindow, .inVisibleRect]
        addTrackingArea(NSTrackingArea(rect: bounds, options: options, owner: self, userInfo: nil))
    }

    private func tile(at event: NSEvent) -> Int? {
        guard let game = game else { return nil }
        let point = convert(event.locationInWindow, from: nil)
        var best: Int?
        var bestOrder = Int.min
        for i in 0..<game.geometry.count where game.present[i] {
            if imageRect(i).contains(point) && drawOrder(i) > bestOrder {
                best = i
                bestOrder = drawOrder(i)
            }
        }
        return best
    }

    override func mouseMoved(with event: NSEvent) {
        guard let game = game, let t = tile(at: event), game.isFree(t) else {
            setHovered(nil)
            return
        }
        setHovered(t)
    }

    override func mouseExited(with event: NSEvent) {
        setHovered(nil)
    }

    override func mouseDown(with event: NSEvent) {
        window?.makeFirstResponder(self)
        setFocused(nil)
        if event.modifierFlags.contains(.control) {
            rightMouseDown(with: event)
            return
        }
        delegate?.boardClicked(tile(at: event))
    }

    override func mouseUp(with event: NSEvent) {
        releaseRightButton()
    }

    override func rightMouseDown(with event: NSEvent) {
        if let t = tile(at: event) {
            rightButtonHeld = true
            delegate?.boardRightPressed(t)
        }
    }

    override func rightMouseUp(with event: NSEvent) {
        releaseRightButton()
    }

    private func releaseRightButton() {
        if !rightButtonHeld { return }
        rightButtonHeld = false
        delegate?.boardRightReleased()
    }

    // MARK: - Klawiatura

    override func keyDown(with event: NSEvent) {
        switch event.keyCode {
        case 123: moveFocus(-1, 0)
        case 124: moveFocus(1, 0)
        case 125: moveFocus(0, -1)
        case 126: moveFocus(0, 1)
        case 36, 49, 76:
            if let f = focusedTile { delegate?.boardClicked(f) }
        case 53:
            setFocused(nil)
            delegate?.boardEscapePressed()
        default:
            super.keyDown(with: event)
        }
    }

    /// Przenosi ramkę na najbliższy wolny kamień w danym kierunku.
    private func moveFocus(_ dx: CGFloat, _ dy: CGFloat) {
        guard let game = game else { return }
        let free = game.freeTiles
        var from = CGPoint(x: bounds.midX, y: bounds.midY)
        if let f = focusedTile {
            let r = faceRect(f)
            from = CGPoint(x: r.midX, y: r.midY)
        }
        var best: Int?
        var bestCost = CGFloat.greatestFiniteMagnitude
        for i in free where i != focusedTile {
            let r = faceRect(i)
            let vx = r.midX - from.x
            let vy = r.midY - from.y
            let along = vx * dx + vy * dy
            let across = abs(vx * dy) + abs(vy * dx)
            if focusedTile != nil && along <= 1 { continue }
            let cost = abs(along) + across * 2
            if cost < bestCost {
                bestCost = cost
                best = i
            }
        }
        if let b = best { setFocused(b) }
    }
}
