import SlideScrollCore

// Saved layouts: matching windows to entries, keeping entries for closed
// windows, and bringing stacks back.

private struct Entry: SavedEntry, Equatable {
    var key: LayoutKey
    var stacked = false
    init(_ id: UInt32, _ app: String, _ title: String, stacked: Bool = false) {
        key = LayoutKey(id: id, app: app, title: title)
        self.stacked = stacked
    }
}

func windowsSharingATitleTakeEntriesOfTheirOwn() {
    let entries = [LayoutKey(id: 1, app: "TextEdit", title: "Untitled"), LayoutKey(id: 2, app: "TextEdit", title: "Untitled")]
    // After a relaunch the IDs are new: each window gets a different entry.
    expect(matchSaved(entries, to: [LayoutKey(id: 7, app: "TextEdit", title: "Untitled"),
                                    LayoutKey(id: 8, app: "TextEdit", title: "Untitled")]) == [0, 1])
    // A third window with the same title gets none.
    expect(matchSaved(entries, to: [LayoutKey(id: 7, app: "TextEdit", title: "Untitled"),
                                    LayoutKey(id: 8, app: "TextEdit", title: "Untitled"),
                                    LayoutKey(id: 9, app: "TextEdit", title: "Untitled")]) == [0, 1, nil])
    // An ID match wins over a title match made earlier in the list.
    expect(matchSaved(entries, to: [LayoutKey(id: 9, app: "TextEdit", title: "Untitled"),
                                    LayoutKey(id: 1, app: "TextEdit", title: "Untitled")]) == [1, 0])
    // Entries other windows already hold aren't handed out again.
    expect(matchSaved(entries, to: [LayoutKey(id: 9, app: "TextEdit", title: "Untitled")], taken: [0]) == [1])
    // No title, no fallback.
    expect(matchSaved([LayoutKey(id: 1, app: "A", title: "")], to: [LayoutKey(id: 2, app: "A", title: "")]) == [nil])
}

func closedWindowsKeepTheirPlaceInTheSavedLayout() {
    // Saved: Safari with Terminal stacked under it, then Notes.
    let previous = [Entry(1, "Safari", "a"), Entry(2, "Terminal", "b", stacked: true), Entry(3, "Notes", "c")]
    // Only Safari and Notes are open now, with Mail between them.
    let current = [Entry(1, "Safari", "a"), Entry(4, "Mail", "d"), Entry(3, "Notes", "c")]
    let merged = mergeSaved(current: current, previous: previous, limit: 100)
    expect(merged.map(\.key.app) == ["Safari", "Terminal", "Mail", "Notes"], "Terminal stays under Safari")
    expect(merged.map(\.stacked) == [false, true, false, false])

    // A closed column of its own goes after the whole column it followed.
    let stack = [Entry(1, "Safari", "a"), Entry(5, "Xcode", "e", stacked: true)]
    let after = mergeSaved(current: stack, previous: [Entry(1, "Safari", "a"), Entry(6, "Music", "f")], limit: 100)
    expect(after.map(\.key.app) == ["Safari", "Xcode", "Music"])
    expect(after.map(\.stacked) == [false, true, false])

    // The first entry is never stacked, and the limit holds.
    let first = mergeSaved(current: [Entry(1, "Safari", "a")],
                           previous: [Entry(9, "Terminal", "b", stacked: true), Entry(8, "Notes", "c")], limit: 2)
    expect(first.map(\.key.app) == ["Terminal", "Safari"])
    expect(first.map(\.stacked) == [false, false])

    // Saving again changes nothing.
    expect(mergeSaved(current: current, previous: merged, limit: 100) == merged)

    // Only the lower window of a stack is open: it's alone in its column
    // now, but saving keeps it under the closed one, and keeps doing so.
    let lower = [Entry(1, "Safari", "a"), Entry(2, "Terminal", "b", stacked: true)]
    let onlyLower = mergeSaved(current: [Entry(2, "Terminal", "b")], previous: lower, limit: 100)
    expect(onlyLower.map(\.key.app) == ["Safari", "Terminal"])
    expect(onlyLower.map(\.stacked) == [false, true])
    expect(mergeSaved(current: [Entry(2, "Terminal", "b")], previous: onlyLower, limit: 100) == onlyLower)

    // The same in the middle of a strip, where the closed window followed
    // another column: it goes between the two, the stack intact.
    let middle = [Entry(3, "Notes", "c"), Entry(1, "Safari", "a"), Entry(2, "Terminal", "b", stacked: true)]
    let kept = mergeSaved(current: [Entry(3, "Notes", "c"), Entry(2, "Terminal", "b")], previous: middle, limit: 100)
    expect(kept.map(\.key.app) == ["Notes", "Safari", "Terminal"])
    expect(kept.map(\.stacked) == [false, false, true])

    // A window moved since stays where it is; the closed one goes above it.
    let moved = mergeSaved(current: [Entry(2, "Terminal", "b"), Entry(3, "Notes", "c")], previous: middle, limit: 100)
    expect(moved.map(\.key.app) == ["Safari", "Terminal", "Notes"])
    expect(moved.map(\.stacked) == [false, true, false])
}

func stacksComeBackWhenAppsOpenAtDifferentTimes() {
    // Saved entries: 0 Safari, 1 Terminal stacked under it, 2 Notes.
    let stacked = { (si: Int) in si == 1 }
    let slots: [UInt32: Int] = [10: 0, 20: 1, 30: 2]

    // Safari and Notes were found first; Terminal turns up a scan later,
    // opening right of focus, which is Notes.
    var s = Strip<UInt32>(gap: 10, peek: 8)
    s.sync([10, 30], newWidth: 485)
    s.focused = 1
    s.sync([10, 30, 20], newWidth: 485)
    expect(s.columns.map(\.windows) == [[10], [30], [20]])
    s.restoreStacks(slot: { slots[$0] }, stacked: stacked, isNew: { $0 == 20 })
    expect(s.columns.map(\.windows) == [[10, 20], [30]])
    expect(s.focusedWindow == 30, "focus stays on Notes")

    // The other way round: Terminal was there first, Safari arrives later.
    var t = Strip<UInt32>(gap: 10, peek: 8)
    t.sync([30, 20], newWidth: 485)
    t.focused = 1
    t.sync([30, 20, 10], newWidth: 485)
    t.restoreStacks(slot: { slots[$0] }, stacked: stacked, isNew: { $0 == 10 })
    expect(t.columns.map(\.windows) == [[30], [10, 20]])

    // Three in a stack, the top one last: the two below were stacked
    // already, and their column joins it.
    let three: [UInt32: Int] = [1: 0, 2: 1, 3: 2]
    var v = Strip<UInt32>(gap: 10, peek: 8)
    v.sync([2, 3], newWidth: 485)
    v.restoreStacks(slot: { three[$0] }, stacked: { $0 > 0 }, isNew: { _ in true })
    expect(v.columns.map(\.windows) == [[2, 3]])
    v.sync([2, 3, 1], newWidth: 485)
    v.restoreStacks(slot: { three[$0] }, stacked: { $0 > 0 }, isNew: { $0 == 1 })
    expect(v.columns.map(\.windows) == [[1, 2, 3]])

    // A stack the user split stays split while neither window is new.
    var u = Strip<UInt32>(gap: 10, peek: 8)
    u.sync([10, 20, 30], newWidth: 485)
    u.restoreStacks(slot: { slots[$0] }, stacked: stacked, isNew: { _ in false })
    expect(u.columns.map(\.windows) == [[10], [20], [30]])
}

func movingAColumnKeepsFocusOnIt() {
    var s = Strip<UInt32>(gap: 10, peek: 8)
    s.sync([0, 1, 2, 3], newWidth: 485)
    s.focused = 1
    s.moveColumn(from: 3, to: 0)
    expect(s.columns.map(\.windows) == [[3], [0], [1], [2]])
    expect(s.focusedWindow == 1)
    s.moveColumn(from: 2, to: 3)
    expect(s.columns.map(\.windows) == [[3], [0], [2], [1]])
    expect(s.focusedWindow == 1)
    s.moveColumn(from: 0, to: 2)
    expect(s.focusedWindow == 1)
    s.moveColumn(from: 9, to: 0)
    expect(s.columns.count == 4, "out of range does nothing")
}
