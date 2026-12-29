import Foundation

/// Języki gry. Napisy stoją w kodzie parami: `tr("po polsku", "po angielsku")`.
enum Language: String, CaseIterable {
    case polish = "pl"
    case english = "en"

    /// Język, w którym gra właśnie się wyświetla.
    static var current: Language = .polish

    /// Nazwa języka w nim samym, taka sama w każdej wersji językowej.
    var ownName: String {
        switch self {
        case .polish: return "Polski"
        case .english: return "English"
        }
    }

    /// Język zapisany w ustawieniach, a gdy nikt go jeszcze nie wybrał, język systemu.
    static func resolve(_ code: String?) -> Language {
        if let code = code, let chosen = Language(rawValue: code) { return chosen }
        let system = Locale.preferredLanguages.first ?? "pl"
        return system.hasPrefix("pl") ? .polish : .english
    }
}

/// Napis w bieżącym języku gry.
func tr(_ polish: String, _ english: String) -> String {
    return Language.current == .polish ? polish : english
}

extension BoardDef {
    /// Nazwa planszy w bieżącym języku.
    var title: String {
        switch id {
        case "pagoda": return tr("Pagoda", "Pagoda")
        case "waz": return tr("Wąż", "Snake")
        case "sowa": return tr("Sowa", "Owl")
        case "swiatynia": return tr("Świątynia", "Temple")
        case "zuk": return tr("Żuk", "Beetle")
        case "osmiornica": return tr("Ośmiornica", "Octopus")
        default: return name
        }
    }
}
