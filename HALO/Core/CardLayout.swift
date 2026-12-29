import CoreGraphics
import Foundation

/// One source of truth for panel size, card placement and drag destinations.
struct CardLayout: Equatable {
  static let gap: CGFloat = 8
  static let height: CGFloat = 100
  var visibleHeight: CGFloat { min(height, 316) }
  let frames: [CGRect]
  let width: CGFloat
  let height: CGFloat

  init(
    count: Int, grid: GridStyle, scale: CGFloat, available: CGFloat, sizes: [CardSize] = [],
    tall: [Bool] = []
  ) {
    let count = max(0, count)
    let n = max(1, count)
    let gap = Self.gap
    let limit = max(1, available)
    let preferred = grid == .row ? n : Int(ceil(sqrt(Double(n))))
    let capacity = max(1, Int((limit + gap) / 204))
    let rows = (n - 1) / min(capacity, preferred) + 1
    let standard: CGFloat = n == 1 ? 264 : (grid == .row ? 216 : 252)
    let target = max(196, (standard * scale).rounded())
    let custom = sizes.count == count && sizes.contains { $0 != .medium }
    let minimum = min(196, limit)
    var lines: [[CGFloat]] = []
    for row in 0..<rows where count > 0 {
      let columns = n / rows + (row < n % rows ? 1 : 0)
      let start = row * (n / rows) + min(row, n % rows)
      let widths: [CGFloat] = (start..<(start + columns)).map { index in
        switch custom ? sizes[index] : .medium {
        case .small: return minimum
        case .medium: return custom ? max(244, target) : target
        case .large: return max(360, target * 1.52).rounded()
        }
      }
      lines.append(widths)
    }
    let natural = lines.map { $0.reduce(0, +) + CGFloat($0.count - 1) * gap }.max() ?? target
    let span = min(limit, natural)
    width = span
    var bottom: CGFloat = 0
    var cells: [CGRect] = []
    for (row, line) in lines.enumerated() {
      let rowTop = bottom
      let free = max(0, span + gap - CGFloat(line.count) * (minimum + gap))
      let weights = line.map { max(1, $0 - minimum) }
      let total = weights.reduce(0, +)
      var cursor: CGFloat = 0
      for column in line.indices {
        let start = cursor.rounded(.down)
        cursor += minimum + free * weights[column] / total + gap
        let end = column == line.count - 1 ? span : cursor.rounded(.down) - gap
        let large = tall.indices.contains(cells.count) && tall[cells.count]
        let h = large ? Self.height * 2 + gap : Self.height
        var y = rowTop
        if row > 0 {
          y =
            cells.filter { $0.maxX > start && $0.minX < end }.map { $0.maxY + gap }.max() ?? rowTop
        }
        bottom = max(bottom, y + h + gap)
        cells.append(
          CGRect(
            x: start, y: y,
            width: end - start, height: h))
      }
    }
    height = max(Self.height, bottom - gap)
    frames = cells
  }
  func index(at point: CGPoint) -> Int? {
    frames.firstIndex { $0.insetBy(dx: -Self.gap / 2, dy: -Self.gap / 2).contains(point) }
  }
}
