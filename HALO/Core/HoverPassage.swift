import Foundation

/// Keeps hover alive across a resize without expanding the clickable area.
struct HoverPassage {
  private let previous: CGRect
  private let destination: CGRect
  private var closest: CGFloat

  init?(from old: CGSize, to new: CGSize, at point: CGPoint) {
    guard new.width < old.width || new.height < old.height else { return nil }
    let island = point.y >= old.height && [true, false].contains {
      DisplayLayout.controlFrame(panel: old, leading: $0).contains(point)
    }
    let extra = island ? DisplayLayout.controlsGap + DisplayLayout.controlsHeight : 0
    previous = CGRect(x: -old.width / 2 - 8, y: 0, width: old.width + 16, height: old.height + extra)
    guard previous.contains(point) else { return nil }
    destination = CGRect(x: -new.width / 2, y: 0, width: new.width, height: new.height)
    closest = Self.distance(point, to: destination)
  }

  mutating func allows(_ point: CGPoint) -> Bool {
    guard previous.contains(point) else { return false }
    let distance = Self.distance(point, to: destination)
    closest = min(closest, distance)
    // Allow small corrections, but cancel deliberate movement away.
    return distance <= closest + 16
  }

  private static func distance(_ point: CGPoint, to rect: CGRect) -> CGFloat {
    hypot(max(0, abs(point.x) - rect.maxX), max(0, point.y - rect.maxY))
  }
}
