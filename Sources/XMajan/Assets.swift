import AppKit
import ImageIO

struct Option {
    let id: String
    let polish: String
    let english: String

    /// Nazwa w bieżącym języku.
    var name: String { return tr(polish, english) }
}

@MainActor
enum Assets {
    static let tileSets: [Option] = [
        Option(id: "klasyczny", polish: "Klasyczny", english: "Classic"),
        Option(id: "cyfry", polish: "Duże znaki", english: "Large Symbols"),
        Option(id: "nefryt", polish: "Nefrytowy", english: "Jade"),
        Option(id: "noc", polish: "Nocny", english: "Night"),
        Option(id: "sakura", polish: "Sakura", english: "Sakura")
    ]

    static let backgrounds: [Option] = [
        Option(id: "zen", polish: "Ogród zen", english: "Zen Garden"),
        Option(id: "staw", polish: "Staw koi", english: "Koi Pond"),
        Option(id: "swit", polish: "Świt w górach", english: "Mountain Dawn"),
        Option(id: "bambus", polish: "Bambusy", english: "Bamboo"),
        Option(id: "drewno", polish: "Drewno", english: "Wood"),
        Option(id: "lampiony", polish: "Lampiony", english: "Lanterns"),
        Option(id: "sakura", polish: "Sakura", english: "Sakura")
    ]

    /// Zwraca podany identyfikator, a gdy już go nie ma na liście, pierwszy z listy.
    static func known(_ id: String, in options: [Option]) -> String {
        return options.contains(where: { $0.id == id }) ? id : options[0].id
    }

    // Wymiary obrazka kamienia w atlasie (piksele).
    static let faceWidth: CGFloat = 180
    static let faceHeight: CGFloat = 240
    static let depth: CGFloat = 22
    static let shadowMargin: CGFloat = 40

    static let folder: URL = {
        #if SWIFT_PACKAGE
        // Swift Package Manager kopiuje cały folder Resources do pakietu zasobów.
        // W płaskim pakiecie (swift build) Bundle sam traktuje ten folder jako
        // katalog zasobów, więc sprawdzamy oba miejsca.
        let base = Bundle.module.resourceURL ?? Bundle.module.bundleURL
        let nested = base.appendingPathComponent("Resources")
        let marker = nested.appendingPathComponent("plansze.json").path
        return FileManager.default.fileExists(atPath: marker) ? nested : base
        #else
        // build.sh kopiuje zawartość folderu Resources prosto do XMajan.app/Contents/Resources.
        return Bundle.main.resourceURL ?? Bundle.main.bundleURL
        #endif
    }()

    static func url(_ file: String) -> URL {
        return folder.appendingPathComponent(file)
    }

    private static var imageCache: [String: CGImage] = [:]

    static func cgImage(_ file: String) -> CGImage? {
        if let cached = imageCache[file] { return cached }
        guard let source = CGImageSourceCreateWithURL(url(file) as CFURL, nil),
              let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else {
            print("Brak pliku graficznego: \(file)")
            return nil
        }
        imageCache[file] = image
        return image
    }

    static func nsImage(_ file: String) -> NSImage? {
        return NSImage(contentsOf: url(file))
    }

    private static var tileCache: [String: [CGImage]] = [:]

    /// 42 obrazki kamieni wycięte z atlasu (7 kolumn, 6 wierszy).
    static func tiles(_ set: String) -> [CGImage] {
        if let cached = tileCache[set] { return cached }
        guard let atlas = cgImage("kamienie_\(set).png") else { return [] }
        let w = faceWidth + depth
        let h = faceHeight + depth
        var result: [CGImage] = []
        for i in 0..<Face.count {
            let cell = CGRect(x: CGFloat(i % 7) * w, y: CGFloat(i / 7) * h, width: w, height: h)
            if let image = atlas.cropping(to: cell) { result.append(image) }
        }
        tileCache[set] = result
        return result
    }

    static func loadBoards() -> [BoardDef] {
        guard let data = try? Data(contentsOf: url("plansze.json")),
              let boards = try? JSONDecoder().decode([BoardDef].self, from: data) else { return [] }
        return boards
    }

    // MARK: Dźwięki

    private static var sounds: [String: NSSound] = [:]

    static func preloadSounds() {
        for name in ["wybor", "para", "blokada", "cofnij", "wskazowka", "rozdanie", "wygrana", "przegrana"] {
            if let sound = NSSound(contentsOf: url("d_\(name).wav"), byReference: false) {
                sounds[name] = sound
            }
        }
    }

    static func play(_ name: String) {
        guard let sound = sounds[name] else { return }
        if sound.isPlaying { sound.stop() }
        sound.play()
    }
}
