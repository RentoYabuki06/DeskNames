import Foundation

public struct Desktop: Identifiable, Equatable, Sendable {
    public let id: UUID
    /// A hint for the UI, recomputed from the current display order.
    public let position: Int
}

public struct Display: Identifiable, Equatable, Sendable {
    public enum Current: Equatable, Sendable {
        case desktop(UUID)
        case fullScreen
        case unknown
    }

    public let id: String
    public let desktops: [Desktop]
    public let current: Current
    public let skipped: Int

    public var currentID: UUID? {
        if case .desktop(let id) = current { return id }
        return nil
    }
}

public struct SpaceLayout: Equatable, Sendable {
    public let displays: [Display]
    public let activeDisplayID: String?

    public var activeDisplay: Display? {
        if displays.count == 1 { return displays.first }
        return displays.first { $0.id == activeDisplayID }
    }

    public func contains(_ id: UUID) -> Bool {
        displays.contains { $0.desktops.contains { $0.id == id } }
    }

    private static func desktopID(_ space: [String: Any]) -> UUID? {
        guard let raw = space["uuid"] as? String,
              let id = UUID(uuidString: raw),
              id.uuidString != "00000000-0000-0000-0000-000000000000" else { return nil }
        return id
    }

    // Only ordinary desktops have editable names. Never fall back to an array
    // index, a display identifier or a transient WindowServer space number.
    public init(snapshot: [[String: Any]], activeDisplayID: String?) {
        self.activeDisplayID = activeDisplayID?.uppercased()
        let records = snapshot.compactMap { record -> (String, [[String: Any]], [String: Any])? in
            guard let display = record["Display Identifier"] as? String, !display.isEmpty,
                  let spaces = record["Spaces"] as? [[String: Any]] else { return nil }
            let desktops = spaces.filter { $0["type"] as? Int == 0 }
            return (display.uppercased(), desktops, record["Current Space"] as? [String: Any] ?? [:])
        }

        var counts: [UUID: Int] = [:]
        for (_, desktops, _) in records {
            for id in desktops.compactMap(Self.desktopID) { counts[id, default: 0] += 1 }
        }
        displays = records.map { display, spaces, current in
            let desktops = spaces.enumerated().compactMap { index, space -> Desktop? in
                guard let id = Self.desktopID(space), counts[id] == 1 else { return nil }
                return Desktop(id: id, position: index + 1)
            }

            let selected: Display.Current
            if current["type"] as? Int == 4 {
                selected = .fullScreen
            } else if current["type"] as? Int == 0, let id = Self.desktopID(current),
                      desktops.contains(where: { $0.id == id }) {
                selected = .desktop(id)
            } else {
                selected = .unknown
            }
            return Display(id: display, desktops: desktops, current: selected,
                           skipped: spaces.count - desktops.count)
        }
    }
}
