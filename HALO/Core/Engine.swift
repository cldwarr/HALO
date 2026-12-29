import CoreGraphics
import Foundation

enum Mode: Equatable { case hidden, idle, compact, hover, expanded, notification, dragging }
struct Notice: Equatable {
  let source: Widget
  let text: String
  let priority: Int
  var symbol: String? = nil
  var level: Double? = nil
}
struct Engine {
  var hidden = false, dragging = false, expanded = false, hovering = false, compact = false
  mutating func completeHover(_ inside: Bool) {
    guard !dragging, hovering == inside, !hidden else { return }
    expanded = inside
  }
  var queue: [Notice] = []
  var mode: Mode {
    if dragging { return .dragging }
    if hidden { return .hidden }
    if expanded { return .expanded }
    if hovering { return .hover }
    if !queue.isEmpty { return .notification }
    return compact ? .compact : .idle
  }
  mutating func push(_ item: Notice) {
    queue.removeAll { $0.source == item.source }
    queue.append(item)
    queue.sort { $0.priority > $1.priority }
  }
}
enum NotchStyle: String, CaseIterable { case wings, bridge }
enum GridStyle: String, CaseIterable {
  case square, row

}
enum DetailHeight: Int, CaseIterable {
  case status = 64
  case controls = 116
  case summary = 148
  case full = 182
}

struct DisplayLayout: Equatable {
  let physical: Bool
  let canvasWidth: CGFloat
  let clearance: CGFloat
  let center: CGFloat, width: CGFloat, top: CGFloat
  init(
    frame: CGRect, inset: CGFloat, left: CGRect?, right: CGRect?, offset: CGFloat,
    menuHeight: CGFloat = 0
  ) {
    canvasWidth = min(1120, frame.width)
    clearance = max(inset, menuHeight)
    if inset > 0, let left, let right, right.minX > left.maxX {
      physical = true
      center = (left.maxX + right.minX) / 2
      width = right.minX - left.maxX
      top = inset
    } else {
      physical = false
      center = frame.midX + min(1, max(-1, offset)) * max(0, (frame.width - canvasWidth) / 2)
      width = 112
      top = max(24, inset)
    }
  }
  // Header, spacing and vertical padding stay with the expanding card.
  static let cardInset: CGFloat = 16
  static let cardRadius: CGFloat = 16
  static let bridgeRadius = cardRadius + cardInset
  static let controlsGap: CGFloat = 8
  static let controlsHeight: CGFloat = 32
  static let layoutWidth: CGFloat = 104
  static let actionsWidth: CGFloat = 72

  // Coordinates are relative to the center of the panel's top edge.
  static func controlFrame(panel: CGSize, leading: Bool) -> CGRect {
    let edge = panel.width / 2 - cardInset
    let width = leading ? layoutWidth : actionsWidth
    return CGRect(
      x: leading ? -edge : edge - width, y: panel.height + controlsGap,
      width: width, height: controlsHeight)
  }

  func cardTop(_ style: NotchStyle) -> CGFloat {
    contentInset(style) + Self.cardInset
  }
  static let cardChrome: CGFloat = 40
  static let canvasHeight: CGFloat = 480
  func panelFrame(on screen: CGRect, visibleTop: CGFloat) -> CGRect {
    let edge = physical ? screen.maxY : min(visibleTop, screen.maxY - clearance)
    return CGRect(
      x: center - canvasWidth / 2, y: edge - Self.canvasHeight, width: canvasWidth,
      height: Self.canvasHeight)
  }
  var cameraHeight: CGFloat { physical ? max(clearance, top) : 0 }
  func contentInset(_ style: NotchStyle) -> CGFloat {
    cameraHeight + (physical && style == .bridge ? 10 : 0)
  }
  func cards(
    _ count: Int, grid: GridStyle, scale: Double, sizes: [CardSize] = [], tall: [Bool] = []
  ) -> CardLayout {
    CardLayout(
      count: count, grid: grid, scale: scale, available: canvasWidth - 72, sizes: sizes, tall: tall)
  }
  func size(
    _ mode: Mode, scale: Double, compactHover: Bool = false, style: NotchStyle = .wings,
    grid: GridStyle = .square, detail: DetailHeight? = nil, count: Int = 4, sizes: [CardSize] = [],
    tall: [Bool] = []
  ) -> CGSize {
    let wings = physical && style == .wings
    let inset = contentInset(style)
    switch mode {
    case .hidden: return .zero
    case .idle: return CGSize(width: width, height: physical ? cameraHeight : 16)
    case .hover, .compact:
      let active = mode == .compact || compactHover
      let extra: CGFloat = mode == .hover ? 4 : 0
      if wings {
        return CGSize(width: width + (active ? 68 : 20) + extra, height: cameraHeight + extra)
      }
      return CGSize(
        width: width, height: cameraHeight + (active ? 30 : 18) + extra)
    case .expanded, .dragging:
      if detail != nil || mode == .dragging {
        let content = mode == .dragging ? DetailHeight.full : (detail ?? .full)
        return CGSize(
          width: min(canvasWidth - 40, max(width + 80, 544 * scale)),
          height: cardTop(style) + CGFloat(content.rawValue) + Self.cardChrome + Self.cardInset)
      }
      let plan = cards(count, grid: grid, scale: scale, sizes: sizes, tall: tall)
      return CGSize(
        width: plan.width + 2 * Self.cardInset,
        height: cardTop(style) + plan.visibleHeight + Self.cardInset)
    case .notification:
      return CGSize(width: max(340, width + 72), height: inset + 54)
    }
  }
}
