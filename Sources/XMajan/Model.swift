import Foundation

// MARK: - Kamienie

enum Suit: Int {
    case characters, bamboos, circles, winds, dragons, flowers, seasons
}

/// Wzory kamieni mają numery 0...41, w tej samej kolejności co w plikach `kamienie_*.png`.
enum Face {
    static let count = 42

    static func suit(_ face: Int) -> Suit {
        switch face {
        case 0...8: return .characters
        case 9...17: return .bamboos
        case 18...26: return .circles
        case 27...30: return .winds
        case 31...33: return .dragons
        case 34...37: return .flowers
        default: return .seasons
        }
    }

    /// Kamienie o tym samym kluczu tworzą parę. Wszystkie kwiaty pasują do siebie, pory roku też.
    static func matchKey(_ face: Int) -> Int {
        switch suit(face) {
        case .flowers: return 100
        case .seasons: return 101
        default: return face
        }
    }

    static func matches(_ a: Int, _ b: Int) -> Bool {
        return matchKey(a) == matchKey(b)
    }

    /// 72 pary, czyli komplet 144 kamieni.
    static func allPairs() -> [[Int]] {
        var pairs: [[Int]] = []
        for face in 0..<34 {
            pairs.append([face, face])
            pairs.append([face, face])
        }
        for first in [34, 38] {
            let group = [first, first + 1, first + 2, first + 3].shuffled()
            pairs.append([group[0], group[1]])
            pairs.append([group[2], group[3]])
        }
        return pairs
    }
}

// MARK: - Plansze

struct BoardDef: Codable {
    let id: String
    let name: String
    /// [x, y, warstwa]; x i y w połówkach kamienia.
    let tiles: [[Int]]
}

final class BoardGeometry {
    let count: Int
    let xs: [Int]
    let ys: [Int]
    let zs: [Int]
    let minX: Int
    let minY: Int
    let maxZ: Int
    /// Wymiary planszy liczone w całych kamieniach.
    let columns: Double
    let rows: Double
    private let above: [[Int]]
    private let left: [[Int]]
    private let right: [[Int]]

    init(_ board: BoardDef) {
        let px = board.tiles.map { $0[0] }
        let py = board.tiles.map { $0[1] }
        let pz = board.tiles.map { $0[2] }
        let n = board.tiles.count
        var a = [[Int]](repeating: [], count: n)
        var l = [[Int]](repeating: [], count: n)
        var r = [[Int]](repeating: [], count: n)
        for i in 0..<n {
            for j in 0..<n where j != i {
                let dx = px[j] - px[i]
                let dy = py[j] - py[i]
                if pz[j] > pz[i] && abs(dx) < 2 && abs(dy) < 2 {
                    a[i].append(j)
                } else if pz[j] == pz[i] && abs(dy) < 2 {
                    if dx == -2 { l[i].append(j) }
                    if dx == 2 { r[i].append(j) }
                }
            }
        }
        xs = px
        ys = py
        zs = pz
        count = n
        above = a
        left = l
        right = r
        let loX = px.min() ?? 0
        let loY = py.min() ?? 0
        minX = loX
        minY = loY
        maxZ = pz.max() ?? 0
        columns = Double((px.max() ?? 0) + 2 - loX) / 2.0
        rows = Double((py.max() ?? 0) + 2 - loY) / 2.0
    }

    /// Kamień jest wolny, gdy nic na nim nie leży i ma odsłonięty lewy albo prawy bok.
    func isFree(_ i: Int, _ present: [Bool]) -> Bool {
        if !present[i] { return false }
        for j in above[i] where present[j] { return false }
        var leftBlocked = false
        for j in left[i] where present[j] { leftBlocked = true }
        if !leftBlocked { return true }
        for j in right[i] where present[j] { return false }
        return true
    }

    /// Czy kamień jest choć częściowo zakryty od góry.
    func isCovered(_ i: Int, _ present: [Bool]) -> Bool {
        for j in above[i] where present[j] { return true }
        return false
    }
}

// MARK: - Rozgrywka

struct Move: Codable {
    let a: Int
    let b: Int
    let points: Int
    let chain: Int
}

struct SavedGame: Codable {
    let boardID: String
    let faces: [Int]
    let history: [Move]
    let score: Int
    let elapsed: Int
}

final class Game {
    let board: BoardDef
    let geometry: BoardGeometry
    let faces: [Int]
    private(set) var present: [Bool]
    private(set) var history: [Move] = []
    private(set) var score = 0
    var elapsed = 0

    /// Nowe rozdanie.
    init(board: BoardDef) {
        self.board = board
        let geo = BoardGeometry(board)
        geometry = geo
        faces = Game.deal(geo)
        present = [Bool](repeating: true, count: geo.count)
    }

    /// To samo rozdanie od początku.
    init(replaying other: Game) {
        board = other.board
        geometry = other.geometry
        faces = other.faces
        present = [Bool](repeating: true, count: other.geometry.count)
    }

    /// Odtworzenie zapisanej gry. Zwraca nil, gdy zapis nie pasuje do planszy.
    init?(saved: SavedGame, board: BoardDef) {
        let geo = BoardGeometry(board)
        let validFaces = saved.faces.allSatisfy { $0 >= 0 && $0 < Face.count }
        let validMoves = saved.history.allSatisfy { m in
            m.a >= 0 && m.b >= 0 && m.a < geo.count && m.b < geo.count
        }
        guard saved.faces.count == geo.count, validFaces, validMoves else { return nil }
        var p = [Bool](repeating: true, count: geo.count)
        for m in saved.history {
            p[m.a] = false
            p[m.b] = false
        }
        self.board = board
        geometry = geo
        faces = saved.faces
        present = p
        history = saved.history
        score = saved.score
        elapsed = saved.elapsed
    }

    var saved: SavedGame {
        return SavedGame(boardID: board.id, faces: faces, history: history, score: score, elapsed: elapsed)
    }

    var remaining: Int { return present.filter { $0 }.count }
    var started: Bool { return !history.isEmpty }
    var isWon: Bool { return remaining == 0 }

    func isFree(_ i: Int) -> Bool { return geometry.isFree(i, present) }

    var freeTiles: [Int] { return (0..<geometry.count).filter { isFree($0) } }

    /// Wszystkie możliwe do zdjęcia pary.
    func availablePairs() -> [[Int]] {
        let free = freeTiles
        var result: [[Int]] = []
        for i in 0..<free.count {
            for j in (i + 1)..<max(i + 1, free.count) {
                if Face.matches(faces[free[i]], faces[free[j]]) {
                    result.append([free[i], free[j]])
                }
            }
        }
        return result
    }

    func canRemove(_ a: Int, _ b: Int) -> Bool {
        return a != b && isFree(a) && isFree(b) && Face.matches(faces[a], faces[b])
    }

    /// Punktacja: 2 za parę; +2, gdy poprzednia para była z tej samej klasy;
    /// +4, gdy był to ten sam wzór; od trzeciej pary z rzędu dodatkowe +2.
    @discardableResult
    func remove(_ a: Int, _ b: Int) -> Move {
        var points = 2
        var chain = 1
        if let last = history.last {
            let previous = faces[last.a]
            if Face.suit(previous) == Face.suit(faces[a]) {
                chain = last.chain + 1
                points += Face.matches(previous, faces[a]) ? 4 : 2
                if chain >= 3 { points += 2 }
            }
        }
        let move = Move(a: a, b: b, points: points, chain: chain)
        present[a] = false
        present[b] = false
        history.append(move)
        score += points
        return move
    }

    /// Cofnięcie zabiera punkty za parę i kosztuje dodatkowo 1 punkt.
    func undo() -> Move? {
        guard let move = history.popLast() else { return nil }
        present[move.a] = true
        present[move.b] = true
        score = max(0, score - move.points - 1)
        return move
    }

    // MARK: Rozdawanie

    /// Układa kamienie tak, żeby planszę na pewno dało się rozebrać:
    /// zdejmuje z pełnej planszy losowe wolne pary i nadaje im pasujące wzory.
    private static func deal(_ geo: BoardGeometry) -> [Int] {
        for _ in 0..<300 {
            if let result = tryDeal(geo) { return result }
        }
        var all: [Int] = []
        for pair in Face.allPairs() { all.append(contentsOf: pair) }
        return all.shuffled()
    }

    private static func tryDeal(_ geo: BoardGeometry) -> [Int]? {
        var present = [Bool](repeating: true, count: geo.count)
        var faces = [Int](repeating: 0, count: geo.count)
        for pair in Face.allPairs().shuffled() {
            let free = (0..<geo.count).filter { geo.isFree($0, present) }.shuffled()
            if free.count < 2 { return nil }
            let order = pair.shuffled()
            faces[free[0]] = order[0]
            faces[free[1]] = order[1]
            present[free[0]] = false
            present[free[1]] = false
        }
        return faces
    }
}

/// 125 -> "2:05"
func formatTime(_ seconds: Int) -> String {
    let h = seconds / 3600
    let m = (seconds % 3600) / 60
    let s = seconds % 60
    if h > 0 { return String(format: "%d:%02d:%02d", h, m, s) }
    return String(format: "%d:%02d", m, s)
}
