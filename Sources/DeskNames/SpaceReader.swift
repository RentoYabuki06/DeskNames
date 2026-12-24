import AppKit
import DeskNamesCore

/// The only private API boundary. Read a fresh WindowServer snapshot without
/// modifying Spaces, moving windows or reading the user's screen contents.
final class SpaceReader {
    private typealias Connection = @convention(c) () -> Int32
    private typealias CopySpaces = @convention(c) (Int32) -> Unmanaged<CFArray>?
    private typealias CopyActiveDisplay = @convention(c) (Int32) -> Unmanaged<CFString>?

    private let library: UnsafeMutableRawPointer
    private let connection: Connection
    private let copySpaces: CopySpaces
    private let copyActiveDisplay: CopyActiveDisplay?

    init?() {
        guard let handle = dlopen("/System/Library/PrivateFrameworks/SkyLight.framework/SkyLight",
                                  RTLD_LAZY | RTLD_LOCAL) else { return nil }
        guard let main = dlsym(handle, "SLSMainConnectionID"),
              let spaces = dlsym(handle, "SLSCopyManagedDisplaySpaces") else {
            dlclose(handle)
            return nil
        }
        library = handle
        connection = unsafeBitCast(main, to: Connection.self)
        copySpaces = unsafeBitCast(spaces, to: CopySpaces.self)
        copyActiveDisplay = dlsym(handle, "SLSCopyActiveMenuBarDisplayIdentifier").map {
            unsafeBitCast($0, to: CopyActiveDisplay.self)
        }
    }

    deinit { dlclose(library) }

    func read() -> SpaceLayout? {
        let id = connection()
        guard id != 0, let snapshot = copySpaces(id)?.takeRetainedValue() as? [[String: Any]]
        else { return nil }
        let active = copyActiveDisplay?(id)?.takeRetainedValue() as String?
        let layout = SpaceLayout(snapshot: snapshot, activeDisplayID: active)
        return layout.displays.isEmpty ? nil : layout
    }
}

extension NSScreen {
    var displayID: String? {
        guard let number = deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber,
              let uuid = CGDisplayCreateUUIDFromDisplayID(number.uint32Value)?.takeRetainedValue()
        else { return nil }
        return CFUUIDCreateString(nil, uuid) as String
    }

    static func matching(_ id: String) -> NSScreen? {
        if id == "MAIN" { return screens.first }
        return screens.first { $0.displayID?.uppercased() == id }
    }
}
