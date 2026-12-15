import Foundation
import SlideScrollCore

/// The strips as last saved, `~/Library/Application Support/slidescroll/layout.json`,
/// so column order, widths and stacks survive restarts.
struct SavedLayout: Codable {
    var columns: [SavedColumn] = []

    static var url: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Application Support/slidescroll/layout.json")
    }

    static func load() -> SavedLayout {
        guard let data = try? Data(contentsOf: url),
              let saved = try? decoder.decode(SavedLayout.self, from: data) else { return SavedLayout() }
        return saved
    }

    func save() {
        do {
            try FileManager.default.createDirectory(at: SavedLayout.url.deletingLastPathComponent(), withIntermediateDirectories: true)
            // Atomic: a crash mid-write never leaves a broken file.
            try SavedLayout.encoder.encode(self).write(to: SavedLayout.url, options: .atomic)
        } catch {
            Log.info("could not save layout: \(error)")
        }
    }

    /// For each window, the position of its entry, if it has one; entries in
    /// `taken` belong to other windows. See `matchSaved`.
    func match(_ windows: [LayoutKey], taken: Set<Int> = []) -> [Int?] {
        matchSaved(columns.map(\.key), to: windows, taken: taken)
    }

    private static let encoder: JSONEncoder = {
        let e = JSONEncoder()
        e.keyEncodingStrategy = .convertToSnakeCase
        e.outputFormatting = [.prettyPrinted, .sortedKeys]
        return e
    }()

    private static let decoder: JSONDecoder = {
        let d = JSONDecoder()
        d.keyDecodingStrategy = .convertFromSnakeCase
        return d
    }()
}

struct SavedColumn: Codable, SavedEntry {
    /// CGWindowID: stable while the app keeps running.
    var id: UInt32
    /// App and window title: the fallback after an app relaunch or reboot.
    var app: String
    var title: String
    var width: Double
    var restoreWidth: Double?
    /// In the same column (stack) as the entry before it.
    var stacked = false
    /// Relative height within its stack.
    var weight = 1.0
    /// The column is tabbed (set on the column's first entry).
    var tabbed = false
    /// SlideScroll made it tabbed because its windows didn't fit as a stack.
    var autoTabbed = false
    /// CGDirectDisplayID of the display whose strip it was on.
    var display: UInt32 = 0
    /// A lone window's own height, as a fraction of the full height.
    var height: Double?
    /// In a stack: the width the window had as a column of its own.
    var ownWidth: Double?

    init(id: UInt32, app: String, title: String, width: Double, restoreWidth: Double?, stacked: Bool,
         weight: Double, tabbed: Bool, autoTabbed: Bool, display: UInt32, height: Double?, ownWidth: Double?) {
        self.id = id
        self.app = app
        self.title = title
        self.width = width
        self.restoreWidth = restoreWidth
        self.stacked = stacked
        self.weight = weight
        self.tabbed = tabbed
        self.autoTabbed = autoTabbed
        self.display = display
        self.height = height
        self.ownWidth = ownWidth
    }

    // Entries written by older versions lack the newer fields.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(UInt32.self, forKey: .id)
        app = try c.decode(String.self, forKey: .app)
        title = try c.decode(String.self, forKey: .title)
        width = try c.decode(Double.self, forKey: .width)
        restoreWidth = try c.decodeIfPresent(Double.self, forKey: .restoreWidth)
        stacked = try c.decodeIfPresent(Bool.self, forKey: .stacked) ?? false
        weight = try c.decodeIfPresent(Double.self, forKey: .weight) ?? 1
        tabbed = try c.decodeIfPresent(Bool.self, forKey: .tabbed) ?? false
        autoTabbed = try c.decodeIfPresent(Bool.self, forKey: .autoTabbed) ?? false
        display = try c.decodeIfPresent(UInt32.self, forKey: .display) ?? 0
        height = try c.decodeIfPresent(Double.self, forKey: .height)
        ownWidth = try c.decodeIfPresent(Double.self, forKey: .ownWidth)
        // The file can be edited by hand: numbers that make no sense would
        // trap where they're rounded to integers, or leave windows unusable.
        let sane = { (v: Double, range: ClosedRange<Double>) in v.isFinite && range.contains(v) }
        if !sane(width, 1...100_000) { width = 800 }
        if let w = restoreWidth, !sane(w, 1...100_000) { restoreWidth = nil }
        if !sane(weight, 0.001...1000) { weight = 1 }
        if let h = height, !sane(h, 0.01...1) { height = nil }
        if let w = ownWidth, !sane(w, 1...100_000) { ownWidth = nil }
    }

    var key: LayoutKey { LayoutKey(id: id, app: app, title: title) }
}
