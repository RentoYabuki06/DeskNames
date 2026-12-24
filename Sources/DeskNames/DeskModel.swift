import AppKit
import DeskNamesCore

@MainActor
final class DeskModel: ObservableObject {
    private let reader = SpaceReader()
    let names = DesktopNames()

    @Published private(set) var layout: SpaceLayout?
    @Published var editingID: UUID?
    @Published var warning: String?
    @Published var needsAccessibility = false
    var onChange: (SpaceLayout?, SpaceLayout?) -> Void = { _, _ in }

    func navigate(to id: UUID) async throws {
        defer { refresh() }
        try await MissionControl.select(id) { reader?.read() }
    }

    func refresh() {
        let snapshot = reader?.read()
        guard layout != snapshot else { return }
        let previous = layout
        layout = snapshot
        if let editingID, snapshot?.contains(editingID) != true {
            self.editingID = nil
            warning = "編集先のデスクトップを確認できないため、変更を保存しませんでした。"
        }
        onChange(previous, layout)
    }

    func save(id: UUID, newName: DesktopName?) {
        // Revalidate the original UUID, even if the order changed during input.
        refresh()
        guard editingID == id, layout?.contains(id) == true else { return }
        names[id] = newName
        editingID = nil
        onChange(layout, layout)
    }
}
