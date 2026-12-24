import Foundation

public enum Tint: String, CaseIterable, Sendable {
    case blue, teal, green, orange, pink, purple
}

public struct DesktopName: Equatable, Sendable {
    public let title: String
    public let tint: Tint

    public init?(_ input: String, tint: Tint) {
        let title = input.components(separatedBy: .newlines).joined(separator: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty else { return nil }
        self.title = title
        self.tint = tint
    }
}

public struct DesktopNames {
    private let defaults: UserDefaults

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    public subscript(id: UUID) -> DesktopName? {
        get {
            guard let item = defaults.dictionary(forKey: "desktop.\(id.uuidString)"),
                  let title = item["title"] as? String else { return nil }
            return DesktopName(title, tint: Tint(rawValue: item["tint"] as? String ?? "") ?? .blue)
        }
        nonmutating set {
            let key = "desktop.\(id.uuidString)"
            if let newValue {
                defaults.set(["title": newValue.title, "tint": newValue.tint.rawValue], forKey: key)
            } else {
                defaults.removeObject(forKey: key)
            }
        }
    }
}
