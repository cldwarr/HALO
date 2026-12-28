import SwiftUI

struct Silhouette: Shape, Equatable {
  var radius: CGFloat
  var neck: CGFloat = 0
  var bar: CGFloat = 0
  var spread: CGFloat = 0
  var shoulderRadius = DisplayLayout.bridgeRadius
  var fluid = true
  private(set) var detail: CGFloat = 0
  func navigating(_ active: Bool) -> Self {
    var copy = self
    copy.detail = active ? 1 : 0
    return copy
  }
  func motionEnabled(_ value: Bool) -> Self {
    var copy = self
    copy.fluid = value
    return copy
  }
  var animatableData: AnimatablePair<CGFloat, AnimatablePair<CGFloat, CGFloat>> {
    get { .init(radius, .init(spread, detail)) }
    set {
      radius = newValue.first
      spread = newValue.second.first
      detail = newValue.second.second
    }
  }

  func path(in r: CGRect) -> Path {
    #if DEBUG
      if r.minX == 0 { MorphProbe.record(r.size) }
    #endif
    let w = r.width
    let h = r.height
    guard h > 0, w > 16 else { return Path() }
    let t = min(1, max(0, spread))
    let pull = fluid ? 4 * t * (1 - t) : 0
    // Soften the lower corners mid-transition without moving the camera joint.
    let phase = min(1, max(0, detail))
    let softness = fluid ? 40 * phase * (1 - phase) : 0
    let side = min(w / 2 - 1, 8 + 12 * pull)
    let bodyHeight = max(0, h - bar)
    let b = min(max(0, radius + 14 * pull + softness), bodyHeight * 0.49, w / 2 - side)
    let a = min(8 + 6 * pull, bodyHeight * 0.38)
    if neck > 0 {
      return bridge(in: r, bottom: b)
    }
    var p = Path()
    p.move(to: .zero)
    p.addQuadCurve(to: CGPoint(x: side, y: a), control: CGPoint(x: side, y: 0))
    let start = a
    let end = h - b
    let flex = min(18 * pull, max(0, end - start) * 0.3)
    p.addCurve(
      to: CGPoint(x: side, y: end),
      control1: CGPoint(x: side + flex, y: start + (end - start) * 0.32),
      control2: CGPoint(x: side, y: end - (end - start) * 0.3))
    lowerCorners(&p, left: side, right: w - side, base: h, radius: b)
    p.addCurve(
      to: CGPoint(x: w - side, y: start),
      control1: CGPoint(x: w - side, y: end - (end - start) * 0.3),
      control2: CGPoint(x: w - side - flex, y: start + (end - start) * 0.32))
    p.addQuadCurve(to: CGPoint(x: w, y: 0), control: CGPoint(x: w - side, y: 0))
    p.closeSubpath()
    return p.offsetBy(dx: r.minX, dy: r.minY)
  }

  // The straight sides continue the camera's physical edges through the menu bar.
  // Only short tangent corners join the horizontal ledge of an expanded panel.
  private func bridge(in r: CGRect, bottom: CGFloat) -> Path {
    // At rest the hardware supplies the entire silhouette, including its corners.
    guard r.height > bar else { return Path() }
    let half = max(neck / 2, r.width / 2 - 8)
    let left = r.midX - half
    let right = r.midX + half
    let l = r.midX - neck / 2
    let u = r.midX + neck / 2
    let extensionWidth = max(0, half - neck / 2)
    if extensionWidth == 0 {
      // Keep the bottom rounded even when only a few points extend below the camera.
      let b = min(max(0, radius), half, r.height / 2)
      return UnevenRoundedRectangle(bottomLeadingRadius: b, bottomTrailingRadius: b)
        .path(in: CGRect(x: l, y: r.minY, width: neck, height: r.height))
    }
    let top = r.minY + min(r.height, bar + min(10, extensionWidth / 3))
    let joint = min(10, extensionWidth / 3, top - r.minY)
    let corner = min(shoulderRadius, extensionWidth - joint, max(0, r.maxY - top - bottom))
    let b = min(bottom, max(0, r.maxY - top), half)
    var p = Path()
    p.move(to: CGPoint(x: l, y: r.minY))
    p.addLine(to: CGPoint(x: l, y: top - joint))
    p.addQuadCurve(to: CGPoint(x: l - joint, y: top), control: CGPoint(x: l, y: top))
    p.addLine(to: CGPoint(x: left + corner, y: top))
    // Concentric quarter circles keep the inset constant through the turn.
    if corner > 0 {
      p.addArc(center: CGPoint(x: left + corner, y: top + corner), radius: corner,
        startAngle: .degrees(-90), endAngle: .degrees(-180), clockwise: true)
    }
    p.addLine(to: CGPoint(x: left, y: r.maxY - b))
    lowerCorners(&p, left: left, right: right, base: r.maxY, radius: b)
    p.addLine(to: CGPoint(x: right, y: top + corner))
    if corner > 0 {
      p.addArc(center: CGPoint(x: right - corner, y: top + corner), radius: corner,
        startAngle: .zero, endAngle: .degrees(-90), clockwise: true)
    }
    p.addLine(to: CGPoint(x: u + joint, y: top))
    p.addQuadCurve(to: CGPoint(x: u, y: top - joint), control: CGPoint(x: u, y: top))
    p.addLine(to: CGPoint(x: u, y: r.minY))
    p.closeSubpath()
    return p
  }

  private func lowerCorners(
    _ path: inout Path, left: CGFloat, right: CGFloat, base: CGFloat, radius: CGFloat
  ) {
    guard radius > 0 else {
      path.addLine(to: CGPoint(x: right, y: base))
      return
    }
    path.addArc(center: CGPoint(x: left + radius, y: base - radius), radius: radius,
      startAngle: .degrees(180), endAngle: .degrees(90), clockwise: true)
    path.addLine(to: CGPoint(x: right - radius, y: base))
    path.addArc(center: CGPoint(x: right - radius, y: base - radius), radius: radius,
      startAngle: .degrees(90), endAngle: .zero, clockwise: true)
  }
}
