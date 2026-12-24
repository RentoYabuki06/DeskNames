import CoreGraphics
import Foundation

public struct MissionControlLabel: Identifiable, Equatable, Sendable {
    public let id: UUID
    public let name: DesktopName
    public let isCurrent: Bool
    public let frame: CGRect
}

extension Display {
    /// AX uses global coordinates from the top left of the primary screen.
    /// AppKit uses the same screen's bottom left, even for secondary displays.
    public func labels(strip: CGRect, tiles: [CGRect], primaryHeight: CGFloat,
                       nameFor: (UUID) -> DesktopName?) -> [MissionControlLabel] {
        guard tiles.count == tileCount, strip.height >= 24, strip.width > 0,
              strip.midX.isFinite, strip.midY.isFinite, primaryHeight.isFinite,
              tiles.allSatisfy({ !$0.isEmpty && $0.midX.isFinite }),
              zip(tiles, tiles.dropFirst()).allSatisfy({ $0.midX < $1.midX })
        else { return [] }

        // On macOS 26 the compact buttons have a negative AX y origin.
        // The text is centered in the strip, or in its 28 pt caption area
        // below the thumbnails when expanded.
        let compact = strip.height < 60
        let centerY = compact ? strip.midY : strip.maxY - 14
        let height: CGFloat = compact ? 24 : 22
        return desktops.compactMap { desktop in
            guard let name = nameFor(desktop.id) else { return nil }
            let index = desktop.tileIndex
            let tile = tiles[index]
            let x = tile.midX
            let left = index == 0 ? strip.minX : (tiles[index - 1].midX + x) / 2
            let right = index + 1 == tiles.count ? strip.maxX : (tiles[index + 1].midX + x) / 2
            let room = 2 * min(x - max(strip.minX, left), min(strip.maxX, right) - x) - 6
            let width = floor(min(room, compact ? tile.width + 26 : min(190, max(104, tile.width))))
            guard width >= 48 else { return nil }
            let frame = CGRect(x: x - width / 2,
                               y: (primaryHeight - centerY - height / 2).rounded(),
                               width: width, height: height)
            return MissionControlLabel(id: desktop.id, name: name, isCurrent: currentID == desktop.id,
                                       frame: frame)
        }
    }
}
