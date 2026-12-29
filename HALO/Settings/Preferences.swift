import ServiceManagement
import SwiftUI

enum Pane: String, CaseIterable {
  case general = "General"
  case appearance = "Appearance"
  case motion = "Animations"
  case widgets = "Widgets"
  case notices = "Notifications"
  case performance = "Performance"
  case privacy = "Privacy"
  case about = "About"
  var icon: String {
    switch self {
    case .general: "gearshape"
    case .appearance: "paintpalette"
    case .motion: "move.3d"
    case .widgets: "square.grid.2x2"
    case .notices: "bell"
    case .performance: "speedometer"
    case .privacy: "hand.raised"
    case .about: "info.circle"
    }
  }
}
struct Preferences: View {
  @Bindable var model: Model
  @State private var pane: Pane?
  init(model: Model, initial: Pane = .general) {
    self.model = model
    _pane = State(initialValue: initial)
  }
  @State private var login = SMAppService.mainApp.status == .enabled
  @State private var error = ""
  @State private var preview = true
  @State private var screens = NSScreen.screens
  @AppStorage("display") var display = 0
  @AppStorage("language") var language = ""
  @AppStorage("pinned") var pinned = false
  @AppStorage("fullscreen") var fullscreen = false
  @AppStorage("offset") var offset = 0.0
  @AppStorage("scale") var scale = 1.0
  @AppStorage("corner") var corner = DisplayLayout.bridgeRadius
  @AppStorage("delay") var delay = 0.24
  @AppStorage("speed") var speed = 1.0
  @AppStorage("bounce") var bounce = 0.0
  @AppStorage("reduce") var reduce = false
  @AppStorage("quiet") var quiet = false
  @AppStorage("duration") var duration = 3.0
  @AppStorage("eco") var eco = false
  @AppStorage("rate") var rate = 2.0
  @AppStorage("remote") var remote = false
  @AppStorage("player") var player = ""
  @AppStorage("clipboardHours") var hours = 1
  @AppStorage("retainCopies") var retain = false
  @AppStorage("limit") var limit = 12
  @AppStorage("exclude") var exclude = ""
  @AppStorage("accent") var accent = 0
  @AppStorage("opacity") var opacity = 0.16
  @Environment(\.accessibilityReduceMotion) var systemReduce
  var body: some View {
    NavigationSplitView {
      List(Pane.allCases, id: \.self, selection: $pane) { p in
        Label(LocalizedStringKey(p.rawValue), systemImage: p.icon).frame(minHeight: 32).tag(p)
      }.navigationSplitViewColumnWidth(192)
    } detail: {
      Form { content }.formStyle(.grouped).navigationTitle(
        Text(LocalizedStringKey((pane ?? .general).rawValue)))
    }.frame(width: 740, height: 540)
      .environment(\.locale, language.isEmpty ? .autoupdatingCurrent : Locale(identifier: language))
      .onReceive(
        NotificationCenter.default.publisher(
          for: NSApplication.didChangeScreenParametersNotification)
      ) { _ in screens = NSScreen.screens }
  }
  private var layoutPicker: some View {
    Picker("Widget layout", selection: $model.grid) {
      Text("Row").tag(GridStyle.row)
      Text("Grid").tag(GridStyle.square)
    }.pickerStyle(.segmented)
  }
  private func motionControl(
    _ name: LocalizedStringKey, value: Binding<Double>, range: ClosedRange<Double>, readout: Text
  ) -> some View {
    LabeledContent(name) {
      HStack(spacing: 8) {
        Slider(value: value, in: range) { Text(name) }.labelsHidden().accessibilityValue(readout)
        readout.monospacedDigit().foregroundStyle(.secondary).frame(width: 64, alignment: .trailing)
      }.frame(width: 264)
    }
  }
  private func move(_ widget: Widget, _ delta: Int) {
    guard let i = model.widgets.order.firstIndex(of: widget),
      model.widgets.order.indices.contains(i + delta)
    else { return }
    withAnimation(systemReduce || reduce ? nil : .easeInOut(duration: 0.16)) {
      model.widgets.order.swapAt(i, i + delta)
    }
  }
  @ViewBuilder var content: some View {
    switch pane ?? .general {
    case .general:
      Toggle(
        "Launch at login",
        isOn: Binding(
          get: { login },
          set: { value in
            do {
              if value {
                try SMAppService.mainApp.register()
              } else {
                try SMAppService.mainApp.unregister()
              }
              error =
                SMAppService.mainApp.status == .requiresApproval
                ? localized("Approve in Login Items") : ""
            } catch { self.error = error.localizedDescription }
            login = SMAppService.mainApp.status == .enabled
          }))
      if !error.isEmpty { Text(error).foregroundStyle(.orange) }
      Picker("Language", selection: $language) {
        Text("Automatic").tag("")
        Text("English").tag("en")
        Text("Русский").tag("ru")
      }
      Toggle("Keep open on pointer exit", isOn: $pinned)
      Toggle("Hide when menu bar is hidden", isOn: $fullscreen)
    case .appearance:
      CompactSettings()
      Picker("Notch style", selection: $model.style) {
        Text("Side expansion").tag(NotchStyle.wings)
        Text("Bridge").tag(NotchStyle.bridge)
      }.pickerStyle(.segmented)
      Text(model.style == .bridge ? "Keeps menu icons accessible." : "Expands across the menu bar.")
        .font(.caption).foregroundStyle(.secondary)
      layoutPicker
      Button {
        preview.toggle()
      } label: {
        NotchPreview(model: model, expanded: preview, corner: corner, scale: scale)
          .animation(
            AnimationSystem.transition(
              preview ? .expanded : .idle,
              reduce: systemReduce || reduce || eco, speed: speed, bounce: bounce), value: preview
          )
          .frame(maxWidth: .infinity, minHeight: 116, alignment: .top)
          .modifier(PreviewSurface(eco: eco))
      }.buttonStyle(.plain).accessibilityLabel("Preview")
      Picker("Display", selection: $display) {
        Text("Automatic").tag(0)
        ForEach(screens, id: \.self) { screen in Text(screen.localizedName).tag(screen.number) }
      }
      Slider(value: $offset, in: -1...1) { Text("Virtual position") }
      Slider(value: $scale, in: 0.94...1.16) { Text("Width") }
      Slider(value: $corner, in: 24...32) { Text("Corner radius") }
      Slider(value: $opacity, in: 0.12...0.32) { Text("Selection opacity") }
      LabeledContent("Accent") {
        HStack(spacing: 8) {
          ForEach(0..<4) { i in
            let name: LocalizedStringKey = ["Blue", "Indigo", "Mint", "Orange"][i]
            Button {
              accent = i
            } label: {
              Circle().fill(palette(i)).frame(width: 20, height: 20)
                .overlay {
                  if accent == i {
                    Image(systemName: "checkmark").font(.system(size: 11, weight: .semibold))
                      .foregroundStyle(i < 2 ? Color.white : Color.black)
                  }
                }.frame(width: 28, height: 28)
                .overlay {
                  if accent == i { Circle().strokeBorder(.primary.opacity(0.65), lineWidth: 1.5) }
                }
                .contentShape(Circle())
            }.buttonStyle(.plain).help(Text(name)).accessibilityLabel(Text(name))
              .accessibilityAddTraits(accent == i ? .isSelected : [])
          }
        }
      }
    case .motion:
      MotionSettings()
      Toggle("Reduce Motion", isOn: $reduce)
      motionControl(
        "Speed", value: $speed, range: 0.6...1.6,
        readout: Text(verbatim: speed.formatted(.number.precision(.fractionLength(2))) + "×"))
      motionControl(
        "Damping", value: $bounce, range: -0.1...0.1,
        readout: Text(
          verbatim: bounce.formatted(
            .number.precision(.fractionLength(2)).sign(strategy: .always(includingZero: false)))))
      motionControl(
        "Hover delay", value: $delay, range: 0.05...0.8,
        readout: Text("\(Int((delay*1000).rounded())) ms"))
    case .widgets:
      LayoutTools(model: model)
      layoutPicker
      WorkspaceSettings(model: model)
      Section("Choose widgets") {
        CardPicker(model: model)
        Text("Unpinning keeps the widget enabled. Drag the list below to reorder cards.").font(
          .caption
        ).foregroundStyle(.secondary)
      }
      Section("Drag to reorder") {
        ForEach(model.widgets.order) { widget in
          Toggle(
            isOn: Binding(
              get: { model.widgets.active.contains(widget) },
              set: { model.widgets.enable(widget, $0) })
          ) {
            HStack {
              Label(LocalizedStringKey(widget.id), systemImage: widget.icon)
              Spacer()
              Button {
                move(widget, -1)
              } label: {
                Image(systemName: "chevron.up")
              }
              .disabled(widget == model.widgets.order.first).accessibilityLabel("Move up")
              Button {
                move(widget, 1)
              } label: {
                Image(systemName: "chevron.down")
              }
              .disabled(widget == model.widgets.order.last).accessibilityLabel("Move down")
            }.buttonStyle(.borderless)
          }
        }.onMove { model.widgets.order.move(fromOffsets: $0, toOffset: $1) }
      }
      Picker("Player", selection: $player) {
        Text("Off").tag("")
        ForEach(Player.allCases, id: \.self) { p in Text(p.rawValue).tag(p.rawValue) }
      }.onChange(of: player) { model.configure() }
      if player == Player.yandex.rawValue {
        Text("Yandex Music uses Accessibility. Only available player controls are shown.").font(
          .caption)
      }
      Text("Calendar reads today’s events when enabled.").font(.caption)
    case .notices:
      Toggle("Do Not Disturb", isOn: $quiet).onChange(of: quiet) {
        if quiet { model.engine.queue = [] }
      }
      Slider(value: $duration, in: 2...4) { Text("Duration") }
      ForEach([Widget.power, .audio, .timer, .ai, .clipboard, .monitor]) { w in
        NoticeSettings(widget: w)
      }
    case .performance:
      Toggle("Eco Mode", isOn: $eco)
      HStack(spacing: 12) {
        Slider(value: $rate, in: 1...5, step: 1) { Text("Sample interval") }.disabled(eco)
        Text("\(Int(eco ? 5 : rate)) s").monospacedDigit().foregroundStyle(.secondary)
      }
      Diagnostics(model: model)
      Text("Sampling stops when the monitor closes.").foregroundStyle(.secondary)
    case .privacy:
      Toggle("Fetch artwork from i.scdn.co", isOn: $remote).onChange(of: remote) {
        model.playback.refresh()
      }
      Text("Playback uses Automation. Calendar access is optional.").foregroundStyle(.secondary)
      Button("Privacy settings") {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy")
        {
          NSWorkspace.shared.open(url)
        }
      }
      Section("Clipboard") {
        Toggle(
          "Automatically save copies",
          isOn: Binding(
            get: { model.widgets.active.contains(.clipboard) },
            set: { model.widgets.enable(.clipboard, $0) }))

        Stepper(value: $limit, in: 1...32) {
          HStack {
            Text("Limit")
            Text("\(limit)")
          }
        }.onChange(of: limit) { model.history.trim() }
        TextField("Excluded bundle IDs", text: $exclude)
        Picker("Keep ordinary copies", selection: $hours) {
          Text("One hour").tag(1)
          Text("One day").tag(24)
          Text("One week").tag(168)
          Text("30 days").tag(720)
        }.onChange(of: hours) { model.history.trim() }
        Toggle("Keep history after quitting", isOn: $retain).onChange(of: retain) {
          model.history.save()
        }
        if model.history.storageFailed {
          Text("History storage unavailable").foregroundStyle(.orange)
        }
        Text(
          "Favorites do not expire. Optional local storage is unencrypted. Turning off capture clears history. Unmarked secrets may be saved."
        )
        .font(.callout).foregroundStyle(.secondary)
        Button("Clear history", role: .destructive) {
          model.history.items = []
          model.history.trim()
        }
      }
    case .about:
      VStack(spacing: 16) {
        Brand().frame(width: 92, height: 92)
        Text("HALO").font(.title.weight(.semibold))
        Text(Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "0.1.0")
          .monospacedDigit()
        UpdatePane()
      }.frame(maxWidth: .infinity).padding(24)
    }
  }
}
struct NoticeSettings: View {
  let widget: Widget
  @AppStorage var mute: Bool
  @AppStorage var boost: Bool
  init(widget: Widget) {
    self.widget = widget
    _mute = AppStorage(wrappedValue: false, "mute" + widget.id)
    _boost = AppStorage(wrappedValue: false, "boost" + widget.id)
  }
  var body: some View {
    Section(LocalizedStringKey(widget.id)) {
      Toggle("Mute", isOn: $mute)
      Toggle("High priority", isOn: $boost)
    }
  }
}
func palette(_ index: Int) -> Color { [.blue, .indigo, .mint, .orange][min(3, max(0, index))] }
extension NSScreen {
  var number: Int { (deviceDescription[.init("NSScreenNumber")] as? NSNumber)?.intValue ?? 0 }
}

struct PreviewSurface: ViewModifier {
  let eco: Bool
  @Environment(\.accessibilityReduceTransparency) var reduce
  @ViewBuilder func body(content: Content) -> some View {
    if #available(macOS 26, *), !eco && !reduce {
      content.glassEffect(.regular, in: .rect(cornerRadius: 12))
    } else {
      content.background(.regularMaterial, in: .rect(cornerRadius: 12))
    }
  }
}

struct NotchPreview: View {
  let model: Model
  let expanded: Bool
  let corner: CGFloat
  let scale: CGFloat
  var body: some View {
    let cards = model.widgets.cards
    let plan = model.cardPlan
    let bridge = model.style == .bridge
    let rows = max(1, (plan.height + 8) / 108)
    let width = min(396, max(180, plan.width * 0.52))
    let height = min(64, rows * 28 - 4)
    let shape = Silhouette(
      radius: expanded ? 12 + (corner - 16) * 0.375 : 10, neck: bridge ? 104 : 0,
      bar: bridge ? 20 : 0, spread: expanded ? 1 : 0, shoulderRadius: 12 + (corner - 16) * 0.375)
    shape.fill(.black)
      .frame(
        width: expanded ? width + 40 : (bridge ? 120 : 168),
        height: expanded ? height + (bridge ? 54 : 48) : (bridge ? 40 : 24)
      )
      .overlay(alignment: .top) {
        if expanded {
          ZStack(alignment: .topLeading) {
            if cards.isEmpty {
              Text("No widgets selected").font(.caption).foregroundStyle(PanelInk.secondary).frame(
                width: width, height: height)
            }
            ForEach(cards) { w in
              if let i = cards.firstIndex(of: w) {
                let cell = plan.frames[i]
                let sx = (width + 4) / (plan.width + 8)
                let sy = (height + 4) / (plan.height + 8)
                Image(systemName: w.icon).font(.system(size: 11, weight: .medium))
                  .foregroundStyle(PanelInk.label)
                  .frame(
                    width: (cell.width + 8) * sx - 4, height: max(4, (cell.height + 8) * sy - 4)
                  )
                  .background(
                    .white.opacity(0.12),
                    in: .rect(cornerRadius: (corner - 16) * 0.375, style: .circular)
                  )
                  .offset(x: cell.minX * sx, y: cell.minY * sy)
              }
            }
          }.frame(width: width, height: height, alignment: .topLeading).padding(
            .top, bridge ? 42 : 36)
        }
      }.clipShape(shape)
  }
}
