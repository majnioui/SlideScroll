/// How a window, or an entry in the saved layout, is recognised: by window ID
/// while its app keeps running, by app and title after a relaunch or reboot.
public struct LayoutKey: Equatable {
    public var id: UInt32
    public var app: String
    public var title: String

    public init(id: UInt32, app: String, title: String) {
        self.id = id
        self.app = app
        self.title = title
    }
}

/// One window's entry in the saved layout, in strip order. `stacked` means
/// "in the same column as the entry before it".
public protocol SavedEntry {
    var key: LayoutKey { get }
    var stacked: Bool { get set }
}

/// For each of `windows`, the position in `entries` of the entry it belongs
/// to. Every ID match is made before any title match, and each entry goes to
/// one window at most, so windows sharing a title (several "Untitled" ones)
/// each get an entry of their own, or none. Entries in `taken` are already
/// held by other windows.
public func matchSaved(_ entries: [LayoutKey], to windows: [LayoutKey], taken: Set<Int> = []) -> [Int?] {
    var out = [Int?](repeating: nil, count: windows.count)
    var used = taken
    for (k, key) in windows.enumerated() {
        if let i = entries.indices.first(where: { !used.contains($0) && entries[$0].id == key.id && entries[$0].app == key.app }) {
            used.insert(i)
            out[k] = i
        }
    }
    for (k, key) in windows.enumerated() where out[k] == nil && !key.title.isEmpty {
        if let i = entries.indices.first(where: { !used.contains($0) && entries[$0].app == key.app && entries[$0].title == key.title }) {
            used.insert(i)
            out[k] = i
        }
    }
    return out
}

/// Where an entry being merged came from.
private enum MergeTag: Equatable { case current(Int), previous(Int) }

/// The layout to save: `current`, the windows in the strips now, plus the
/// entries of `previous` for windows not open right now, so they get their
/// place back later. Each of those goes back beside the entry it followed
/// before, stacked under it if it was, so a stack whose windows reopen at
/// different times still comes back together. At most `limit` entries.
public func mergeSaved<E: SavedEntry>(current: [E], previous: [E], limit: Int) -> [E] {
    var out = current.enumerated().map { (MergeTag.current($0.offset), $0.element) }
    // Where each previous entry is now: among the current ones if its window
    // is still open, or nowhere yet.
    let open = matchSaved(current.map(\.key), to: previous.map(\.key))
    for (pi, old) in previous.enumerated() where open[pi] == nil {
        guard out.count < limit else { break }
        var entry = old
        let anchorTag: MergeTag? = pi == 0 ? nil : open[pi - 1].map(MergeTag.current) ?? .previous(pi - 1)
        var at: Int
        if let tag = anchorTag, let anchor = out.firstIndex(where: { $0.0 == tag }) {
            at = anchor + 1
            if !entry.stacked {
                // A column of its own: after the whole of the anchor's column.
                while at < out.count && out[at].1.stacked { at += 1 }
            }
        } else {
            // First in the strip, or what it followed is no longer kept.
            entry.stacked = false
            at = pi == 0 ? 0 : out.count
        }
        // The window that was stacked under this one is open, at the top of
        // a column now (it's alone there because this one is closed): go
        // right above it and keep it stacked, or saving while only it is
        // open would forget the stack.
        if pi + 1 < previous.count, previous[pi + 1].stacked, let below = open[pi + 1],
           let bi = out.firstIndex(where: { $0.0 == .current(below) }), !out[bi].1.stacked {
            if bi != at {
                entry.stacked = entry.stacked && bi > 0 && anchorTag != nil && out[bi - 1].0 == anchorTag
                at = bi
            }
            out[bi].1.stacked = true
        }
        out.insert((.previous(pi), entry), at: at)
    }
    if var first = out.first?.1, first.stacked {
        first.stacked = false
        out[0].1 = first
    }
    return out.map(\.1)
}

extension Strip {
    /// Move column `from` so it ends up at `to` (both in `columns`), keeping
    /// focus on the same column.
    public mutating func moveColumn(from: Int, to: Int) {
        guard from != to, columns.indices.contains(from), columns.indices.contains(to) else { return }
        let focusedCol = focusPinned == nil ? focused : nil
        columns.insert(columns.remove(at: from), at: to)
        guard let f = focusedCol else { return }
        if f == from {
            focused = to
        } else if from < f && to >= f {
            focused = f - 1
        } else if from > f && to <= f {
            focused = f + 1
        }
    }
}

extension Strip {
    /// Rebuild saved stacks: a window whose saved entry is stacked under the
    /// entry before it joins the column of the window holding that entry.
    /// Only when one of the two is newly seen (`isNew`), so a stack the user
    /// split stays split; the other may have turned up earlier, as when two
    /// apps open at different times. The window's whole column moves with it
    /// when it's at the top, so a stack rebuilt from the bottom up joins the
    /// window that goes above it. `slot` is a window's saved entry, and
    /// `stacked` whether that entry is stacked.
    public mutating func restoreStacks(slot: (W) -> Int?, stacked: (Int) -> Bool, isNew: (W) -> Bool) {
        var holders = columns.flatMap(\.windows).compactMap { w in slot(w).map { ($0, w) } }
        holders.sort { $0.0 < $1.0 }
        for (si, w) in holders where si > 0 && stacked(si) {
            guard let above = holders.first(where: { $0.0 == si - 1 })?.1, isNew(w) || isNew(above),
                  let ci = index(of: w), columns[ci].windows.first == w,
                  let ai = index(of: above), ai != ci else { continue }
            let to = ai < ci ? ai + 1 : ai
            moveColumn(from: ci, to: to)
            mergeIntoPrevious(to)
        }
    }
}
