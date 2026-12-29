import Foundation

// MARK: - Ustawienia

struct Settings: Codable {
    var sounds = true
    var tips = true
    var animations = true
    var alwaysSave = false
    var alwaysContinue = false
    var tileSet = "klasyczny"
    var background = "zen"
    var randomTiles = false
    var randomBackground = false
    /// Kod języka; nil oznacza język systemu. Opcjonalne, żeby dało się wczytać starsze ustawienia.
    var language: String?
}

// MARK: - Statystyki

struct ScoreEntry: Codable {
    let score: Int
    let seconds: Int
    let date: Date
}

struct BoardStats: Codable {
    var played = 0
    var won = 0
    var longestWins = 0
    var longestLosses = 0
    /// Dodatnia: trwająca seria wygranych, ujemna: trwająca seria przegranych.
    var currentStreak = 0
    var best: [ScoreEntry] = []

    var percentage: Int {
        if played == 0 { return 0 }
        return Int((Double(won) / Double(played) * 100).rounded())
    }

    /// Zwraca true, gdy wynik jest nowym rekordem planszy.
    mutating func record(win: Bool, score: Int, seconds: Int) -> Bool {
        played += 1
        if !win {
            currentStreak = currentStreak < 0 ? currentStreak - 1 : -1
            longestLosses = max(longestLosses, -currentStreak)
            return false
        }
        won += 1
        currentStreak = currentStreak > 0 ? currentStreak + 1 : 1
        longestWins = max(longestWins, currentStreak)
        var isRecord = true
        if let top = best.first { isRecord = score > top.score }
        best.append(ScoreEntry(score: score, seconds: seconds, date: Date()))
        best.sort { lhs, rhs in
            if lhs.score != rhs.score { return lhs.score > rhs.score }
            return lhs.seconds < rhs.seconds
        }
        if best.count > 5 { best.removeLast(best.count - 5) }
        return isRecord
    }
}

// MARK: - Zapis na dysku

final class Store {
    var settings: Settings {
        didSet { save(settings, key: "ustawienia") }
    }
    var stats: [String: BoardStats] {
        didSet { save(stats, key: "statystyki") }
    }

    init() {
        settings = Store.load(Settings.self, key: "ustawienia") ?? Settings()
        stats = Store.load([String: BoardStats].self, key: "statystyki") ?? [:]
    }

    private static func load<T: Decodable>(_ type: T.Type, key: String) -> T? {
        guard let data = UserDefaults.standard.data(forKey: key) else { return nil }
        return try? JSONDecoder().decode(type, from: data)
    }

    private func save<T: Encodable>(_ value: T, key: String) {
        if let data = try? JSONEncoder().encode(value) {
            UserDefaults.standard.set(data, forKey: key)
        }
    }

    // MARK: Zapisana gra

    var savedGame: SavedGame? {
        return Store.load(SavedGame.self, key: "zapisanaGra")
    }

    func saveGame(_ game: Game) {
        save(game.saved, key: "zapisanaGra")
    }

    func clearSavedGame() {
        UserDefaults.standard.removeObject(forKey: "zapisanaGra")
    }
}
