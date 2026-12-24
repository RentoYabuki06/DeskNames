import Foundation
import Testing
import DeskNamesCore

private func space(_ id: UUID, type: Int = 0, number: Int = 10) -> [String: Any] {
    ["uuid": id.uuidString, "type": type, "ManagedSpaceID": number, "id64": number]
}

private func display(_ spaces: [[String: Any]], current: [String: Any], id: String = "Main") -> [String: Any] {
    ["Spaces": spaces, "Current Space": current, "Display Identifier": id]
}

@Test func namesFollowUUIDThroughReorderingAndRestart() throws {
    let suite = "DeskNames.tests.\(UUID())"
    let defaults = try #require(UserDefaults(suiteName: suite))
    defer { defaults.removePersistentDomain(forName: suite) }
    let names = DesktopNames(defaults: defaults)

    let a = UUID(), b = UUID(), c = UUID()
    let initial = SpaceLayout(snapshot: [
        display([space(a, number: 1), space(b, number: 2), space(c, number: 3)], current: space(b))
    ], activeDisplayID: nil)
    let editing = try #require(initial.activeDisplay?.currentID)
    names[a] = DesktopName("開発", tint: .blue)
    names[b] = DesktopName("執筆", tint: .green)
    names[c] = DesktopName("資料", tint: .purple)

    // Move B to the end, reusing all the old numeric IDs in the original order.
    let after = SpaceLayout(snapshot: [
        display([space(c, number: 1), space(a, number: 2), space(b, number: 3)], current: space(b))
    ], activeDisplayID: nil)
    let screen = try #require(after.activeDisplay)
    let restored = DesktopNames(defaults: try #require(UserDefaults(suiteName: suite)))
    #expect(screen.currentID == b)
    #expect(screen.desktops.map(\.position) == [1, 2, 3])
    #expect(screen.desktops.map { restored[$0.id]?.title } == ["資料", "開発", "執筆"])
    #expect(restored[b]?.tint == .green)
    restored[editing] = DesktopName("原稿", tint: .teal)
    #expect(restored[screen.desktops[2].id]?.title == "原稿")
    #expect(restored[screen.desktops[1].id]?.title == "開発")

    let replacement = UUID()
    let fresh = SpaceLayout(snapshot: [
        display([space(c), space(a), space(replacement)], current: space(replacement))
    ], activeDisplayID: nil)
    #expect(!fresh.contains(b))
    let replacementID = try #require(fresh.activeDisplay?.currentID)
    #expect(restored[replacementID] == nil)
    restored[a] = nil
    #expect(names[a] == nil)
    #expect(names[b]?.title == "原稿")
}

@Test func rejectsAmbiguousOrUnavailableIDs() throws {
    let duplicateID = UUID()
    let duplicate = space(duplicateID)
    let bad: [String: Any] = ["type": 0, "uuid": "", "ManagedSpaceID": 5]
    let zero: [String: Any] = ["type": 0, "uuid": "00000000-0000-0000-0000-000000000000"]
    let valid = UUID()
    let layout = SpaceLayout(snapshot: [
        display([duplicate, bad, zero, space(valid), duplicate, ["type": 0]], current: bad)
    ], activeDisplayID: "Main")
    let screen = try #require(layout.activeDisplay)
    #expect(screen.skipped == 5)
    #expect(screen.desktops.map(\.id) == [valid])
    #expect(screen.desktops.first?.position == 4)
    #expect(screen.current == .unknown)
    #expect(layout.target(for: valid)?.tileIndex == 3)
    #expect(layout.target(for: valid)?.tileCount == 6)
    #expect(layout.target(for: duplicateID) == nil)
}

@Test func clickResolvesTheLatestTileByUUID() throws {
    let a = UUID(), b = UUID(), c = UUID()
    let fullscreen = space(UUID(), type: 4)
    let initial = SpaceLayout(snapshot: [
        display([space(a), space(b), space(c)], current: space(c))
    ], activeDisplayID: nil)
    let selected = try #require(initial.activeDisplay?.desktops.first?.id)
    #expect(initial.target(for: selected)?.tileIndex == 0)
    #expect(initial.target(for: c)?.isCurrent == true)

    let moved = SpaceLayout(snapshot: [
        display([space(c)], current: space(c), id: "ABC"),
        display([space(b), fullscreen, space(a)], current: fullscreen, id: "DEF"),
    ], activeDisplayID: "ABC")
    let destination = try #require(moved.target(for: selected))
    #expect(destination.displayID == "DEF")
    #expect(destination.tileIndex == 2)
    #expect(destination.tileCount == 3)
    #expect(!destination.isCurrent)

    let replaced = SpaceLayout(snapshot: [
        display([space(b), fullscreen, space(UUID())], current: space(b), id: "DEF")
    ], activeDisplayID: "DEF")
    #expect(replaced.target(for: selected) == nil)
}

@Test func multipleDisplaysAndFullScreen() throws {
    let a = UUID(), b = UUID()
    let full = space(UUID(), type: 4)
    let snapshot = [
        display([full, space(a)], current: full, id: "ABC"),
        display([space(b)], current: ["type": 0, "uuid": b.uuidString.lowercased()], id: "DEF"),
    ]
    let first = SpaceLayout(snapshot: snapshot, activeDisplayID: "abc")
    #expect(first.activeDisplay?.current == .fullScreen)
    #expect(first.activeDisplay?.desktops.map(\.id) == [a])
    #expect(first.activeDisplay?.desktops.first?.position == 1)
    #expect(SpaceLayout(snapshot: snapshot, activeDisplayID: "DEF").activeDisplay?.currentID == b)
    #expect(SpaceLayout(snapshot: snapshot, activeDisplayID: nil).activeDisplay == nil)
}

@Test func trimsWhitespaceAndPreservesJapaneseText() {
    #expect(DesktopName(" \n\t　", tint: .blue) == nil)
    #expect(DesktopName("  📚 論文\n校正　", tint: .pink)?.title == "📚 論文 校正")
}

@Test func allSevenDesktopOrdersPreserveIdentity() throws {
    let ids = (0..<7).map { _ in UUID() }
    let titles = Dictionary(uniqueKeysWithValues: ids.enumerated().map { ($1, "名前\($0)") })
    let selected = ids[3]
    var checked = 0

    func check(_ prefix: [UUID], remaining: [UUID]) throws {
        if remaining.isEmpty {
            let spaces = prefix.enumerated().map { space($1, number: $0 + 1) }
            let snapshot = [display(spaces, current: space(selected))]
            let layout = SpaceLayout(snapshot: snapshot, activeDisplayID: "Main")
            let active = try #require(layout.activeDisplay)
            #expect(active.currentID == selected)
            #expect(active.desktops.map { titles[$0.id] } == prefix.map { titles[$0] })
            #expect(layout.target(for: selected)?.tileIndex == prefix.firstIndex(of: selected))
            checked += 1
            return
        }
        for id in remaining {
            try check(prefix + [id], remaining: remaining.filter { $0 != id })
        }
    }

    try check([], remaining: ids)
    #expect(checked == 5040)
}
