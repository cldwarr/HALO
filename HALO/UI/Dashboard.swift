import SwiftUI

enum PanelInk {
  static let label = Color(white: 0.84)
  static let secondary = Color(white: 0.68)
  static let cpu = Color(red: 0.33, green: 0.74, blue: 1)
  static let memory = Color(red: 0.48, green: 0.87, blue: 0.74)
}

struct WidgetTitle: View {
  let widget: Widget
  var body: some View {
    HStack(spacing: 8) {
      Image(systemName: widget.icon).font(.system(size: 12, weight: .medium))
        .frame(width: 16, height: 16).accessibilityHidden(true)
      Text(LocalizedStringKey(widget.id)).font(.callout.weight(.medium)).lineLimit(1)
      Spacer(minLength: 0)
    }.foregroundStyle(PanelInk.label)
  }
}

struct CardMenu: View {
  let model: Model
  var widget: Widget? = nil
  var body: some View {
    let cards = model.widgets.cards
    let others = model.widgets.order.filter { !cards.contains($0) }
    Button(model.editingCards ? "Done" : "Edit dashboard") { model.editingCards.toggle() }
    if !others.isEmpty {
      Menu("Add widget") { choices(others, replacing: nil) }
    }
    if let widget, let i = cards.firstIndex(of: widget) {
      Picker(
        "Card size",
        selection: Binding(
          get: { model.widgets.size(widget) }, set: { model.widgets.resize(widget, $0) })
      ) {
        ForEach(CardSize.allCases, id: \.self) { size in Text(size.rawValue).tag(size) }
      }
      Toggle(
        "Double height",
        isOn: Binding(
          get: { model.widgets.tall?.contains(widget) == true },
          set: { value in
            var set = model.widgets.tall ?? []
            if value { set.insert(widget) } else { set.remove(widget) }
            model.widgets.tall = set
          }))
      Menu("Widget settings") {
        Toggle(
          "Show title",
          isOn: Binding(
            get: { !model.widgets.hiddenTitles.contains(widget) },
            set: { model.widgets.setTitle(widget, visible: $0) }))
        if [Widget.power, .audio, .timer, .clipboard, .ai].contains(widget) {
          NoticeSettings(widget: widget)
        }
      }
      if !others.isEmpty { Menu("Replace with") { choices(others, replacing: widget) } }
      if i > 0 { Button("Move earlier") { model.widgets.swapCards(widget, cards[i - 1]) } }
      if i + 1 < cards.count {
        Button("Move later") { model.widgets.swapCards(widget, cards[i + 1]) }
      }
      Button("Hide from dashboard") { model.widgets.pin(widget, false) }
    }
    Divider()
    Button("Choose widgets") { model.editWidgets?() }
  }
  private func choices(_ list: [Widget], replacing old: Widget?) -> some View {
    ForEach(list) { item in
      Button {
        if let old {
          model.widgets.replaceCard(old, with: item)
        } else {
          model.widgets.pin(item, true)
        }
      } label: {
        Label(LocalizedStringKey(item.id), systemImage: item.icon)
      }
    }
  }
}

private struct CardDrag {
  let widget: Widget
  let value: DragGesture.Value
}
struct Dashboard: View {
  let model: Model
  // Keep the returning card above newly inserted siblings until the next selection.
  @Environment(\.accessibilityReduceMotion) private var systemReduce
  @AppStorage("reduce") private var reduce = false
  @AppStorage("eco") private var eco = false
  @State private var front: Widget?
  @GestureState private var drag: CardDrag?
  var body: some View {
    let cards = model.widgets.cards
    let plan = model.cardPlan
    if plan.height > plan.visibleHeight {
      // Removing the scroll container would recreate the selected card mid-transition.
      ScrollView { grid(cards, plan) }
        .scrollDisabled(model.selected != nil)
        .frame(height: model.selected == nil ? plan.visibleHeight : nil)
    } else {
      grid(cards, plan)
    }
  }

  private func grid(_ cards: [Widget], _ plan: CardLayout) -> some View {
    let expanded = model.selected != nil
    let visible = model.selected.map { [$0] } ?? cards
    let target = drag.flatMap { plan.index(at: $0.value.location) }
    let preview =
      drag.flatMap { movement in
        target.map { model.widgets.insertionOrder(movement.widget, at: $0) }
      } ?? cards
    let motion: Animation? =
      systemReduce || reduce || eco ? nil : .spring(response: 0.26, dampingFraction: 0.86)
    let size = model.size
    let bounds = CGRect(
      x: 0, y: 0, width: expanded ? size.width - 2 * DisplayLayout.cardInset : plan.width,
      height: expanded
        ? size.height - model.layout.cardTop(model.style) - DisplayLayout.cardInset : plan.height)
    return ZStack(alignment: .topLeading) {
      if visible.isEmpty {
        Menu("Add widget") {
          ForEach(model.widgets.order) { w in
            Button {
              model.widgets.pin(w, true)
            } label: {
              Label(LocalizedStringKey(w.id), systemImage: w.icon)
            }
          }
        }.fixedSize().frame(width: plan.width, height: plan.height)
      }
      // Preserve the selected card's identity while its siblings fade away.
      ForEach(Array(visible.enumerated()), id: \.element.id) { i, widget in
        let moving = drag?.widget == widget
        let slot = moving ? i : (preview.firstIndex(of: widget) ?? i)
        let cell = expanded ? bounds : plan.frames[slot]
        let delta = moving ? (drag?.value.translation ?? .zero) : .zero
        DashboardCard(widget: widget, model: model, expanded: expanded)
          .gesture(
            DragGesture(minimumDistance: 4, coordinateSpace: .named("cardGrid"))
              .updating($drag) { value, state, _ in state = CardDrag(widget: widget, value: value) }
              .onEnded { value in
                if let destination = plan.index(at: value.location),
                  cards.indices.contains(destination)
                {
                  withAnimation(motion) { model.widgets.moveCard(widget, to: destination) }
                }
              },
            isEnabled: !expanded && cards.count > 1
          )
          .geometryGroup()
          .frame(width: cell.width, height: cell.height)
          .background(
            moving ? Color(white: 0.1) : .clear,
            in: .rect(cornerRadius: model.cardRadius, style: .circular)
          )
          .modifier(
            CardTension(
              delta: delta, active: moving && motion != nil, cell: cell,
              target: target.map { plan.frames[$0] })
          )
          .shadow(color: moving ? .black.opacity(0.35) : .clear, radius: moving ? 6 : 0, y: 3)
          .contentShape(Rectangle())
          .overlay(alignment: .trailing) {
            if !expanded {
              CardEdge(model: model, widget: widget)
            }
          }
          .contextMenu { if !expanded { CardMenu(model: model, widget: widget) } }
          .offset(x: cell.minX + delta.width, y: cell.minY + delta.height)
          .animation(moving ? nil : motion, value: drag == nil ? nil : target)
          .zIndex(moving ? 2 : (model.selected ?? front) == widget ? 1 : 0)
          .transition(.opacity)
      }
    }.frame(width: bounds.width, height: bounds.height, alignment: .topLeading)
      .coordinateSpace(name: "cardGrid")
      .onChange(of: model.selected, initial: true) { _, selected in
        if let selected { front = selected }
      }
      .onChange(of: drag?.widget) { _, value in model.movingCard = value != nil }
      .onDisappear { model.movingCard = false }
  }
}
struct DashboardCard: View {
  let widget: Widget
  let model: Model
  let expanded: Bool
  @AppStorage("opacity") var opacity = 0.16
  @State private var hovered = false
  @Environment(\.accessibilityReduceMotion) private var systemReduce
  @AppStorage("reduce") private var reduce = false
  @AppStorage("eco") private var eco = false
  private var reveal: AnyTransition {
    systemReduce || reduce || eco
      ? .opacity : .opacity.combined(with: .scale(scale: 0.91, anchor: .topLeading))
  }
  @State private var latestSample: Sample?
  var body: some View {
    VStack(alignment: .leading, spacing: 4) {
      if expanded || !model.widgets.hiddenTitles.contains(widget) {
        WidgetTitle(widget: widget).padding(.trailing, 24)
          .overlay(alignment: .trailing) {
            Image(systemName: expanded ? "chevron.down" : "line.3.horizontal")
              .opacity(expanded || hovered ? 1 : 0)
              .font(.caption.weight(.medium)).foregroundStyle(PanelInk.secondary)
              .accessibilityHidden(true)
          }
          .frame(height: 20)
          .contentShape(Rectangle())
          .accessibilityElement(children: .combine)
          .accessibilityAddTraits(.isButton)
          .accessibilityAction { model.selected = expanded ? nil : widget }
          .help(expanded ? "Collapse widget" : "Click to expand or drag to reorder")
      }
      ZStack {
        if widget == .actions {
          Actions(compact: !expanded).buttonStyle(.plain)
        } else if expanded || model.widgets.tall?.contains(widget) == true {
          details
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .transition(reveal)
        } else {
          content.font(.callout).buttonStyle(.plain)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .transition(reveal)
        }
      }.frame(maxWidth: .infinity, maxHeight: .infinity).clipped()
    }
    .padding(.horizontal, expanded ? 16 : 12).padding(.vertical, 8)
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .background {
      if widget == .music, let image = model.playback.cover?.backdrop {
        ZStack {
          Image(decorative: image, scale: 1).interpolation(.high).resizable()
            .id(ObjectIdentifier(image)).transition(.opacity)
        }
        .animation(
          systemReduce || reduce || eco ? nil : .easeInOut(duration: 0.68),
          value: ObjectIdentifier(image)
        )
        .opacity(0.32)
        .clipShape(.rect(cornerRadius: model.cardRadius, style: .circular))
        .allowsHitTesting(false)
      }
    }
    .background {
      // An opaque surface masks other cards passing underneath.
      RoundedRectangle(cornerRadius: model.cardRadius, style: .circular)
        .fill(Color(white: expanded ? 0.065 : hovered ? opacity : 0.09))
        .animation(.easeOut(duration: 0.13), value: hovered && !expanded)
    }
    .contentShape(Rectangle())
    .allowsHitTesting(!model.editingCards)
    .accessibilityHidden(model.editingCards)
    .overlay {
      if model.editingCards && !expanded {
        ZStack {
          RoundedRectangle(cornerRadius: model.cardRadius, style: .circular).fill(
            Color(white: 0.11))
          VStack(spacing: 8) {
            WidgetTitle(widget: widget)
            HStack(spacing: 6) {
              ForEach(CardSize.allCases, id: \.self) { option in
                Button {
                  model.widgets.resize(widget, option)
                } label: {
                  Text(option.rawValue).frame(width: 32, height: 24)
                    .background(
                      .white.opacity(model.widgets.size(widget) == option ? 0.28 : 0.09),
                      in: Capsule())
                }
              }
              Button {
                model.widgets.pin(widget, false)
              } label: {
                Image(systemName: "minus.circle").frame(width: 24, height: 24)
              }.accessibilityLabel("Hide from dashboard")
            }.buttonStyle(.plain)
          }.padding(.horizontal, 12)
        }
      }
    }
    .onTapGesture { if !model.editingCards { model.selected = expanded ? nil : widget } }
    .onHover { hovered = $0 }
    .overlay(alignment: .topTrailing) {
      if widget == .music, let level = model.playback.pendingVolume, !model.editingCards {
        Label("\(Int(level.rounded()))%", systemImage: "speaker.wave.2.fill")
          .font(.caption.monospacedDigit()).padding(.horizontal, 8).padding(.vertical, 4)
          .background(.black.opacity(0.9), in: Capsule()).padding(6).allowsHitTesting(false)
      }
    }
    .task(id: widget == .music && model.playback.player == .yandex) {
      guard widget == .music, model.playback.player == .yandex else { return }
      while !Task.isCancelled {
        if AXIsProcessTrusted() { model.playback.refresh() }
        do { try await Task.sleep(for: .seconds(eco || EnergyPolicy.conserving ? 6 : 3)) } catch {
          return
        }
      }
    }
  }
  @ViewBuilder private var details: some View {
    switch widget {
    case .bluetooth, .wifi, .disk, .github, .currency, .recorder, .screenshots, .qr, .awake, .focus,
      .translate, .speedTest, .developer, .downloads:
      ExtraCard(
        model: model, widget: widget,
        expanded: expanded || model.widgets.tall?.contains(widget) == true)
    case .weather, .notes, .network, .calculator, .eyedropper, .links, .world, .reminders:
      UtilityCard(widget: widget, expanded: expanded)
    case .monitor: MonitorView(latest: $latestSample)
    case .ai: ActivityView(feed: model.feed)
    case .actions: EmptyView()
    case .timer: TimerView(timers: model.timers)
    case .calendar: AgendaView(agenda: model.agenda)
    case .clipboard: HistoryView(history: model.history)
    case .shelf: ShelfView(shelf: model.shelf, dragging: model.engine.dragging)
    case .music: Music(playback: model.playback)
    case .power, .audio: HardwareView(hardware: model.hardware, widget: widget)
    }
  }
  @ViewBuilder private var content: some View {
    switch widget {
    case .bluetooth, .wifi, .disk, .github, .currency, .recorder, .screenshots, .qr, .awake, .focus,
      .translate, .speedTest, .developer, .downloads:
      ExtraCard(
        model: model, widget: widget,
        expanded: expanded || model.widgets.tall?.contains(widget) == true)
    case .weather, .notes, .network, .calculator, .eyedropper, .links, .world, .reminders:
      UtilityCard(widget: widget, expanded: expanded)
    case .music: MusicCard(playback: model.playback)
    case .timer: TimerCard(timers: model.timers)
    case .monitor: SummaryMetrics(latest: $latestSample)
    case .shelf: ShelfCard(shelf: model.shelf)
    case .clipboard: ClipboardCard(history: model.history)
    case .power:
      if let b = model.hardware.battery {
        PowerCard(battery: b)
      } else {
        Text("No data available").foregroundStyle(.secondary)
      }
    case .audio: AudioOutput(hardware: model.hardware, compact: true)
    case .actions: EmptyView()
    case .ai:
      if let event = model.feed.latest {
        VStack(alignment: .leading, spacing: 4) {
          HStack {
            Text(event.project).font(.headline)
            Spacer()
            if let seconds = event.seconds {
              Text(clock(Double(seconds))).monospacedDigit().foregroundStyle(.secondary)
            }
          }
          Text(event.task)
          Text(LocalizedStringKey(event.status.rawValue)).foregroundStyle(
            event.status == .failed ? .red : .mint
          ).font(.caption)
        }.lineLimit(1)
      } else {
        Text("No active tasks").foregroundStyle(.secondary)
      }
    case .calendar:
      if let events = model.agenda.events {
        let next = events.filter { $0.date >= .now }.prefix(2)
        if next.isEmpty {
          Text("No upcoming events").foregroundStyle(.secondary)
        } else {
          VStack(alignment: .leading, spacing: 4) {
            ForEach(next) { meeting in
              HStack {
                Text(meeting.date, style: .time).monospacedDigit().foregroundStyle(
                  PanelInk.secondary)
                Text(meeting.title).lineLimit(1)
              }
            }
          }
        }
      } else {
        Text("Allow Calendar access in System Settings").font(.caption).foregroundStyle(.secondary)
      }
    }
  }
}

private struct SummaryMetrics: View {
  @Binding var latest: Sample?
  @AppStorage("eco") private var eco = false
  @AppStorage("rate") private var rate = 2.0
  var body: some View {
    VStack(spacing: 8) {
      metric("CPU", latest?.cpu, PanelInk.cpu)
      metric("RAM", latest?.ram, PanelInk.memory)
    }.task(id: eco ? 5 : rate) {
      let sampler = Sampler()
      _ = await sampler.sample(includeStorage: false)
      do {
        try await Task.sleep(for: .milliseconds(240))
        while !Task.isCancelled {
          let sample = await sampler.sample(includeStorage: false)
          try Task.checkCancellation()
          latest = sample
          try await Task.sleep(for: .seconds(eco || EnergyPolicy.conserving ? 5 : max(2, rate)))
        }
      } catch {}
    }
  }

  private func metric(_ name: String, _ fraction: Double?, _ color: Color) -> some View {
    HStack(spacing: 8) {
      Text(name).font(.caption.weight(.medium)).frame(width: 32, alignment: .leading)
      GeometryReader { geo in
        Capsule().fill(.white.opacity(0.10)).overlay(alignment: .leading) {
          Capsule().fill(color).frame(width: geo.size.width * (fraction ?? 0))
        }
      }.frame(height: 4)
      Text(fraction.map { "\(Int($0*100))%" } ?? "—").monospacedDigit().frame(
        width: 40, alignment: .trailing)
    }
  }
}

private struct CardEdge: View {
  let model: Model
  let widget: Widget
  @State private var hovered = false
  @GestureState private var preview: CardSize?
  var body: some View {
    Capsule().fill(.white.opacity(hovered || model.editingCards || preview != nil ? 0.42 : 0))
      .frame(width: 3, height: 26).frame(width: 12, height: 68)
      .contentShape(Rectangle())
      .onHover { hovered = $0 }
      .overlay(alignment: .trailing) {
        if let preview {
          Text(preview.rawValue).font(.headline).frame(width: 32, height: 28)
            .background(.black, in: Capsule()).padding(.trailing, 14).allowsHitTesting(false)
        }
      }
      .gesture(
        DragGesture(minimumDistance: 3, coordinateSpace: .global)
          .updating($preview) { value, state, _ in
            state = model.widgets.size(widget).resized(by: value.translation.width)
          }.onEnded { value in
            model.widgets.resize(
              widget, model.widgets.size(widget).resized(by: value.translation.width))
          }
      )
      .onChange(of: preview != nil) { _, active in model.movingCard = active }
      .onDisappear { if preview != nil { model.movingCard = false } }
      .help("Drag to resize")
      .accessibilityLabel("Card size")
      .accessibilityAdjustableAction { direction in
        model.widgets.resize(
          widget, model.widgets.size(widget).resized(by: direction == .increment ? 48 : -48))
      }
  }
}
