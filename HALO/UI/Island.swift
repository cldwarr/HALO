import SwiftUI

private struct NavigationState: Equatable {
  let widget: Widget?
  let height: DetailHeight?
}

enum AnimationSystem {
  static let mergeTime = 0.15
  static func navigation(gentle: Bool, speed: Double, damping: Double) -> Animation {
    if gentle { return .easeOut(duration: 0.12) }
    return .spring(
      response: 0.43 / speed, dampingFraction: min(1, 0.88 + damping), blendDuration: 0.10)
  }

  static func transition(_ mode: Mode, reduce: Bool, speed: Double, bounce: Double) -> Animation {
    if reduce { return .easeOut(duration: 0.12) }
    switch UserDefaults.standard.string(forKey: "motionProfile") {
    case "soft": return .easeInOut(duration: 0.36 / speed)
    case "quick": return .easeOut(duration: 0.18 / speed)
    default: break
    }
    let (response, damping) =
      mode == .hover
      ? (0.20, 0.80) : mode == .expanded || mode == .dragging ? (0.44, 0.78) : (0.35, 0.87)
    return .spring(response: response / speed, dampingFraction: min(1, damping + bounce))
  }
}
struct Island: View {
  let model: Model
  @Environment(\.accessibilityReduceMotion) var reduced
  @AppStorage("reduce") var reduce = false
  @AppStorage("speed") var speed = 1.0
  @AppStorage("bounce") var bounce = 0.0
  @AppStorage("panelOpacity") var panelOpacity = 1.0
  @Environment(\.accessibilityReduceTransparency) var solid
  @AppStorage("language") var language = ""
  @AppStorage("accent") var accent = 0
  @AppStorage("eco") var eco = false
  var body: some View {
    let mode = model.engine.mode
    let open = mode == .expanded || mode == .dragging
    let size = model.size
    let shape = model.outline.motionEnabled(!(reduced || reduce || eco))
    let navigation = NavigationState(widget: model.selected, height: model.detailHeight)
    let outline = shape.navigating(open && navigation.widget != nil)
    let inset = model.layout.contentInset(model.style)
    let gentle = reduced || reduce || eco
    VStack(spacing: 0) {
      if open {
        Dashboard(model: model)
          .frame(maxWidth: .infinity, maxHeight: .infinity)
          .clipped()
          .padding(.horizontal, DisplayLayout.cardInset + 8)
          .padding(.bottom, DisplayLayout.cardInset).padding(
            .top, model.layout.cardTop(model.style)
          )
          .transition(
            .asymmetric(
              insertion: .opacity.animation(
                .easeOut(duration: 0.14).delay(gentle ? 0 : 0.10 / speed)),
              removal: .opacity.animation(.easeIn(duration: 0.09))))
      } else if let notice = model.liveNotice {
        Compact(model: model, notice: notice)
          .padding(.top, model.style == .bridge ? model.layout.cameraHeight : 0)
          .id(notice.source).transition(.opacity.combined(with: .scale(scale: gentle ? 1 : 0.94)))
          .accessibilityLabel(notice.text)
          .animation(gentle ? nil : .easeInOut(duration: 0.18), value: notice.source)
      } else if mode == .notification, let n = model.engine.queue.first {
        HStack(spacing: 12) {
          if n.source == .music {
            Artwork(playback: model.playback).frame(width: 26, height: 26).clipShape(
              .rect(cornerRadius: 6)
            ).id(n.text).transition(.opacity)
          } else if n.symbol == "bolt.fill" {
            Image(systemName: "battery.100percent.bolt").foregroundStyle(
              LinearGradient(colors: [.mint, .green], startPoint: .leading, endPoint: .trailing)
            ).symbolEffect(.bounce, value: gentle ? "" : n.text)
          } else {
            Image(systemName: n.symbol ?? n.source.icon).foregroundStyle(
              n.source == .power ? Color.orange : .white
            )
            .symbolEffect(.pulse, options: .nonRepeating, isActive: !gentle && n.source == .timer)
          }
          if let level = n.level {
            ProgressView(value: level).tint(.white).animation(
              gentle ? nil : .easeOut(duration: 0.1), value: level)
          }
          Text(n.text).monospacedDigit().contentTransition(.numericText())
        }.font(.headline)
          .lineLimit(1).padding(.horizontal, 24).padding(.top, inset)
      } else if model.mini {
        MusicCard(playback: model.playback).padding(.horizontal, 24).padding(.top, inset)
          .buttonStyle(.plain)
      } else if mode == .compact || mode == .hover {
        if model.engine.compact {
          Compact(model: model).padding(
            .top, model.style == .bridge ? model.layout.cameraHeight : 0)
        } else {
          Color.clear
        }
      } else if mode == .idle && !model.layout.physical {
        Capsule().fill(.white.opacity(0.52)).frame(width: 28, height: 4)
      }
    }
    .frame(width: size.width + 16, height: size.height, alignment: .center)
    .background(Color.black.opacity(solid || !open ? 1 : panelOpacity)).clipShape(outline)
    .contentShape(outline)
    .onTapGesture { if !open { model.open() } }
    .overlay(alignment: .bottom) {
      IslandBar(model: model, open: open && !model.merging, gentle: gentle, speed: speed)
        .padding(.horizontal, DisplayLayout.cardInset + 8)
        .allowsHitTesting(open && !model.merging)
        .accessibilityHidden(!open)
    }
    .animation(
      AnimationSystem.transition(
        mode, reduce: reduced || reduce || eco, speed: speed, bounce: bounce), value: mode
    )
    .animation(
      AnimationSystem.navigation(gentle: gentle, speed: speed, damping: bounce), value: navigation
    )
    .animation(gentle ? nil : .easeOut(duration: 0.14), value: model.approaching && mode == .idle)
    .animation(.easeInOut(duration: gentle ? 0 : 0.22), value: model.grid)
    .animation(gentle ? nil : .spring(duration: 0.30, bounce: 0.08), value: model.widgets.cards)
    .animation(gentle ? nil : .spring(duration: 0.28, bounce: 0.04), value: model.widgets.sizes)
    .frame(width: model.layout.canvasWidth, height: DisplayLayout.canvasHeight, alignment: .top)
    .tint(palette(accent)).environment(
      \.locale, language.isEmpty ? .autoupdatingCurrent : Locale(identifier: language)
    ).preferredColorScheme(.dark).environment(\.colorScheme, .dark)
  }
}
struct IslandBar: View {
  let model: Model
  let open: Bool
  let gentle: Bool
  let speed: Double
  var body: some View {
    HStack(spacing: 0) {
      HStack(spacing: 8) {
        Button {
          model.grid = model.grid == .row ? .square : .row
        } label: {
          Image(systemName: model.grid == .square ? "rectangle.split.3x1" : "square.grid.2x2")
            .frame(width: 24, height: 24)
        }.help(model.grid == .square ? "Row" : "Grid").accessibilityLabel("Widget layout")
        Menu {
          ForEach(model.widgets.order) { item in
            Toggle(
              isOn: Binding(
                get: { model.widgets.cards.contains(item) }, set: { model.widgets.pin(item, $0) })
            ) {
              Label(LocalizedStringKey(item.id), systemImage: item.icon)
            }
          }
        } label: {
          Image(systemName: "plus").frame(width: 24, height: 24)
        }
        .menuIndicator(.hidden).menuStyle(.borderlessButton).tint(PanelInk.secondary).fixedSize()
        .accessibilityLabel(
          "Add widget")
        Button {
          if model.editingCards { model.editingCards = false } else { model.editWidgets?() }
        } label: {
          Image(systemName: model.editingCards ? "checkmark" : "slider.horizontal.3").frame(
            width: 24, height: 24)
        }
        .help(model.editingCards ? "Done" : "Choose widgets").accessibilityLabel(
          model.editingCards ? "Done" : "Choose widgets")
      }
      .controlIsland(
        width: DisplayLayout.layoutWidth, model: model, open: open && model.selected == nil,
        gentle: gentle, speed: speed)
      Spacer(minLength: 0)
      HStack(spacing: 8) {
        Menu {
          ForEach(model.widgets.active) { widget in
            Button {
              model.selected = widget
            } label: {
              Label(LocalizedStringKey(widget.id), systemImage: widget.icon)
            }
          }
          Divider()
          Menu("Workspaces") {
            ForEach(model.widgets.spaces.indices, id: \.self) { i in
              Button {
                model.widgets.select(i)
              } label: {
                Label(
                  model.widgets.spaces[i].name,
                  systemImage: i == model.widgets.page ? "checkmark" : "rectangle")
              }
            }
            Button("New workspace") { model.widgets.create(localized("Workspace")) }
          }
          Picker("Notch style", selection: Binding(get: { model.style }, set: { model.style = $0 }))
          {
            Text("Side expansion").tag(NotchStyle.wings)
            Text("Bridge").tag(NotchStyle.bridge)
          }
          Button("Choose widgets") { model.editWidgets?() }
        } label: {
          Image(systemName: "ellipsis").frame(width: 24, height: 24)
        }
        .menuIndicator(.hidden).menuStyle(.borderlessButton).tint(PanelInk.secondary).fixedSize()
        .accessibilityLabel("Widgets")
        Button {
          model.close()
        } label: {
          Image(systemName: "xmark").frame(width: 24, height: 24)
        }.accessibilityLabel("Close")
      }
      .controlIsland(
        width: DisplayLayout.actionsWidth, model: model, open: open, gentle: gentle, speed: speed)
    }
    .font(.system(size: 12, weight: .medium)).buttonStyle(.plain)
    .foregroundStyle(PanelInk.label)
  }
}

extension View {
  fileprivate func controlIsland(
    width: CGFloat, model: Model, open: Bool, gentle: Bool, speed: Double
  ) -> some View {
    frame(width: width, height: DisplayLayout.controlsHeight)
      .contentShape(Capsule())
      .contextMenu { CardMenu(model: model) }
      .modifier(ControlDrop(progress: open ? 1 : 0, gentle: gentle))
      .animation(
        gentle
          ? .easeOut(duration: 0.12)
          : open
            ? .easeInOut(duration: 0.18 / speed).delay(0.16 / speed)
            : .easeInOut(duration: AnimationSystem.mergeTime / speed), value: open
      )
      .frame(width: width, height: DisplayLayout.controlsHeight)
      .geometryGroup()
      .allowsHitTesting(open)
      .accessibilityHidden(!open)
  }
}

// One reversible phase draws both separation and absorption.
private struct ControlDrop: ViewModifier, Animatable {
  var progress: CGFloat
  let gentle: Bool
  nonisolated var animatableData: CGFloat {
    get { progress }
    set { progress = newValue }
  }

  func body(content: Content) -> some View {
    let t = min(1, max(0, progress))
    let phase = gentle ? 1 : t
    let reveal = gentle ? t : min(1, max(0, (phase - 0.55) / 0.40))
    let travel = DisplayLayout.controlsHeight + DisplayLayout.controlsGap
    let drop = travel * phase * (2 - phase)
    let height = 0.42 + 0.58 * phase
    let rise = DisplayLayout.controlsHeight * (1 - height)
    ZStack {
      if phase > 0 && t > 0 {
        IslandGlass(reveal: reveal)
          .overlay { Capsule().strokeBorder(.white.opacity(0.13 * reveal), lineWidth: 0.5) }
          .scaleEffect(x: 0.48 + 0.52 * phase, y: height, anchor: .bottom)
          .offset(y: drop)
          .allowsHitTesting(false)
        if phase < 1 {
          LiquidJoin(phase: phase, travel: drop + rise).fill(.black).allowsHitTesting(false)
        }
        content
          .modifier(CursorShine(enabled: !gentle && phase == 1))
          .opacity(gentle ? 1 : reveal)
          .scaleEffect(0.82 + 0.18 * phase)
          .offset(y: drop + rise / 2)
      }
    }
    .frame(height: DisplayLayout.controlsHeight)
    .opacity(gentle ? t : 1)
  }
}

// A short symmetric Bézier neck narrows to a point as the capsule clears the edge.
private struct LiquidJoin: Shape {
  let phase: CGFloat
  let travel: CGFloat
  func path(in rect: CGRect) -> Path {
    let x = rect.midX
    let top = rect.maxY - 1
    let bottom = rect.minY + travel + 2
    guard bottom > top else { return Path() }
    let pinch = min(1, max(0, (phase - 0.34) / 0.43))
    let release = min(1, max(0, (phase - 0.77) / 0.23))
    let half = (bottom - top) / 2 * (1 - release)
    let waist = (1 - pinch) * rect.width * 0.16
    let lip = waist + (1 - release) * 13
    var path = Path()
    if waist > 0 {
      // A single contour prevents a hairline seam across the narrowest point.
      path.move(to: CGPoint(x: x - lip, y: top))
      for sign: CGFloat in [-1, 1] {
        let start = sign < 0 ? top : bottom
        let end = sign < 0 ? bottom : top
        let mid = (start + end) / 2
        let edge = x + sign * waist
        path.addCurve(
          to: CGPoint(x: edge, y: mid),
          control1: CGPoint(x: edge, y: start),
          control2: CGPoint(x: edge, y: mid + sign * half * 0.55))
        path.addCurve(
          to: CGPoint(x: x + sign * lip, y: end),
          control1: CGPoint(x: edge, y: mid - sign * half * 0.55),
          control2: CGPoint(x: edge, y: end))
        path.addLine(to: CGPoint(x: x - sign * lip, y: end))
      }
      path.closeSubpath()
    } else {
      for sign: CGFloat in [1, -1] {
        let y = sign > 0 ? top : bottom
        let tip = y + sign * half
        let rounding = lip * release * 0.4
        path.move(to: CGPoint(x: x - lip, y: y))
        path.addCurve(
          to: CGPoint(x: x, y: tip),
          control1: CGPoint(x: x, y: y), control2: CGPoint(x: x - rounding, y: tip))
        path.addCurve(
          to: CGPoint(x: x + lip, y: y),
          control1: CGPoint(x: x + rounding, y: tip), control2: CGPoint(x: x, y: y))
        path.closeSubpath()
      }
    }
    return path
  }
}

struct Compact: View {
  let model: Model
  var notice: Notice? = nil
  @AppStorage("leftActivity") var left = ""
  @AppStorage("rightActivity") var right = ""
  private var activities: [Widget] { model.activities }
  private func preferred(_ key: String) -> Widget? {
    guard let widget = Widget(rawValue: key),
      activities.contains(widget) || (widget == .power && model.hardware.battery != nil)
        || (widget == .audio && !model.hardware.output.isEmpty)
    else { return nil }
    return widget
  }
  private var source: Widget {
    notice?.source ?? model.pinnedActivity ?? preferred(right) ?? activities.first ?? .ai
  }
  private var leading: Widget {
    notice?.source ?? model.pinnedActivity ?? preferred(left) ?? activities.first(where: {
      $0 != source
    }) ?? source
  }
  private var tint: Color {
    switch source {
    case .timer: .orange
    case .power: model.hardware.battery?.plugged == true ? .green : .orange
    case .clipboard: .mint
    case .ai: model.feed.latest?.status == .failed ? .red : .cyan
    default: .white
    }
  }
  var body: some View {
    let wings = model.layout.physical && model.style == .wings
    HStack(spacing: 0) {
      Group {
        switch leading {
        case .music:
          Artwork(playback: model.playback).frame(width: 18, height: 18)
            .clipShape(.rect(cornerRadius: 4))
        case .audio: Image(systemName: model.hardware.airPods ? "airpodspro" : "headphones")
        case .power:
          Image(
            systemName: model.hardware.battery?.plugged == true ? "bolt.fill" : "battery.25percent")
        case .ai: Image(systemName: "terminal")
        default: Image(systemName: leading.icon)
        }
      }.foregroundStyle(leading == source ? tint : .white).frame(width: 34)
      Spacer(minLength: 0)
      Group {
        switch source {
        case .timer:
          if let end = model.timers.nearest {
            Text(timerInterval: Date.distantPast...end, countsDown: true)
          }
        case .downloads:
          if let progress = model.transfer.progress {
            Text(progress, format: .percent.precision(.fractionLength(0)))
          } else {
            Image(systemName: "arrow.down")
          }
        case .calendar:
          if let date = model.agenda.imminent {
            Text(timerInterval: Date.distantPast...date, countsDown: true)
          }
        case .developer:
          if let value = model.feed.build?.percent, model.feed.build?.status == .running {
            Text(String(value) + "%")
          } else {
            Image(systemName: model.feed.capture?.status == .running ? "record.circle" : "hammer")
          }
        case .recorder:
          if let date = model.utility.started { Text(date, style: .timer).foregroundStyle(.red) }
        case .music: PlayingBars(playing: model.playback.track?.playing == true)
        case .power:
          if let battery = model.hardware.battery {
            Text("\(battery.percent)%").foregroundStyle(tint)
          }
        case .audio:
          if let percent = model.hardware.charge?.listening {
            Text("\(percent)%")
          } else {
            Image(systemName: "checkmark")
          }
        case .ai:
          switch model.feed.latest?.status {
          case .failed: Image(systemName: "exclamationmark.triangle.fill")
          case .waiting: Image(systemName: "hourglass")
          case .running: Image(systemName: "ellipsis")
          default: Image(systemName: "checkmark")
          }
        default: Image(systemName: "checkmark").foregroundStyle(tint)
        }
      }.font(.system(size: wings ? 11 : 13, weight: .medium)).monospacedDigit()
        .multilineTextAlignment(.center).lineLimit(1).minimumScaleFactor(0.65)
        .frame(width: wings ? 31 : 50)
    }.padding(.horizontal, wings ? 10 : 16)
  }
}
