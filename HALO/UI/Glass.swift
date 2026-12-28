import SwiftUI

struct IslandGlass: View {
  let reveal: CGFloat
  @Environment(\.accessibilityReduceTransparency) private var opaque
  var body: some View {
    ZStack {
      if !opaque && reveal > 0 {
        Capsule().fill(.black.opacity(0.76))
          .overlay {
            Capsule().fill(
              LinearGradient(
                colors: [.white.opacity(0.14), .white.opacity(0.02), .clear, .white.opacity(0.06)],
                startPoint: .topLeading, endPoint: .bottomTrailing))
            Capsule().strokeBorder(
              LinearGradient(
                colors: [.white.opacity(0.44), .clear, .white.opacity(0.18)], startPoint: .top,
                endPoint: .bottom), lineWidth: 0.65)
          }
      }
      Capsule().fill(.black.opacity(opaque ? 1 : 1 - reveal))
    }
  }
}
struct CursorShine: ViewModifier {
  let enabled: Bool
  @State private var point: CGPoint?
  @Environment(\.accessibilityReduceTransparency) private var opaque
  func body(content: Content) -> some View {
    content.background {
      if let point, enabled, !opaque {
        Circle().fill(
          RadialGradient(
            colors: [.white.opacity(0.19), .clear], center: .center, startRadius: 0, endRadius: 36)
        ).frame(width: 72, height: 72).position(point)
      }
    }.clipShape(Capsule()).onContinuousHover { phase in
      if enabled && !opaque, case .active(let p) = phase {
        point = p
      } else if point != nil {
        point = nil
      }
    }
  }
}
struct CardTension: ViewModifier {
  let delta: CGSize
  let active: Bool
  let cell: CGRect
  let target: CGRect?
  func body(content: Content) -> some View {
    let dx = (target?.midX ?? cell.midX) - cell.midX - delta.width
    let dy = (target?.midY ?? cell.midY) - cell.midY - delta.height
    let pull = active && target != nil && target != cell ? 0.4 * max(0, 1 - hypot(dx, dy) / 76) : 0
    content.scaleEffect(
      x: active ? 1.012 + min(0.034, abs(delta.width) / 4000) : 1,
      y: active ? 1.012 + min(0.034, abs(delta.height) / 3000) : 1
    )
    .offset(x: dx * pull, y: dy * pull)
  }
}
