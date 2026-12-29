import SwiftUI

@main struct Halo: App {
  @NSApplicationDelegateAdaptor(Coordinator.self) var coordinator
  @AppStorage("language") var language = ""
  var body: some Scene {
    MenuBarExtra("HALO", systemImage: "circle.circle") {
      Button(localized("Open HALO")) { coordinator.present(.preferences(.widgets)) }
      Button(localized("Open dashboard")) { coordinator.model.open() }
      Button(localized("Show welcome tour")) { coordinator.present(.welcome) }
      Button(localized("Settings…")) { coordinator.present(.preferences(.general)) }
        .keyboardShortcut(",")
      Divider()
      Button(localized("Quit HALO")) { NSApp.terminate(nil) }.keyboardShortcut("q")
    }

  }
}
@MainActor final class Coordinator: NSObject, NSApplicationDelegate {
  let model = Model()
  let main = MainWindow()
  func present(_ destination: Destination) { main.present(destination, model: model) }
  func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool
  {
    present(main.completed ? .preferences(.widgets) : .welcome)
    return true
  }
  var overlay: Overlay?
  func applicationWillTerminate(_ notification: Notification) {
    model.utility.stop()
    model.history.flush()
  }
  func applicationDidFinishLaunching(_ notification: Notification) {
    model.editWidgets = { [weak self] in
      self?.model.close()
      self?.present(.preferences(.widgets))
    }
    if model.widgets.spaces.isEmpty { model.widgets.prepare(localized("Main")) }
    overlay = Overlay(model)
    model.configure()
    if !CommandLine.arguments.contains("--smoke") && !CommandLine.arguments.contains("--measure") {
      ReleaseUpdates.shared.start(manual: false)
    }
    #if DEBUG
      if CommandLine.arguments.contains("--smoke") {
        smoke()
        return
      }
    #endif
    if !main.completed && !CommandLine.arguments.contains("--measure") { present(.welcome) }
  }
}
@MainActor @Observable final class Model {
  private let smokeTest = CommandLine.arguments.contains("--smoke")
  let utility = UtilitySession()
  let transfer = FileTransfer()
  let feed = ActivityFeed()
  let timers = Timers()
  let agenda = Agenda()
  let shelf = Shelf()
  let history = History()
  let hardware = Hardware()
  @ObservationIgnored var expiry: Task<Void, Never>?
  func notify(
    _ source: Widget, _ text: String, _ priority: Int, symbol: String? = nil, level: Double? = nil
  ) {
    let d = UserDefaults.standard
    guard !d.bool(forKey: "quiet"), !d.bool(forKey: "mute" + source.id),
      widgets.active.contains(source)
    else { return }
    engine.push(
      .init(
        source: source, text: text,
        priority: d.bool(forKey: "boost" + source.id) ? priority + 5 : priority, symbol: symbol,
        level: level))
    expire()
  }
  func expire() {
    expiry?.cancel()
    guard !engine.queue.isEmpty, engine.mode == .notification else { return }
    let duration = UserDefaults.standard.object(forKey: "duration") as? Double ?? 3
    expiry = Task { [weak self] in
      do { try await Task.sleep(for: .seconds(duration)) } catch { return }
      guard let self, engine.mode == .notification else { return }
      engine.queue.removeFirst()
      expire()
    }
  }
  let playback = Playback()
  private var calendarEnabled = false
  func configure() {
    if widgets.disabled.contains(.awake) && utility.awake { utility.toggleAwake() }
    if widgets.disabled.contains(.recorder) { utility.stop() }
    if widgets.disabled.contains(.downloads) && transfer.active { transfer.cancel() }
    utility.changed = { [weak self] in self?.updateCompact() }
    agenda.changed = { [weak self] in self?.updateCompact() }
    transfer.changed = { [weak self] in self?.updateCompact() }
    feed.configure(ai: widgets.active.contains(.ai), dev: widgets.active.contains(.developer)) {
      [weak self] source, text in
      self?.updateCompact()
      self?.notify(source, text, self?.feed.latest?.status == .waiting ? 4 : 1, symbol: source.icon)
    }
    history.didSave = { [weak self] in
      guard let self, !engine.expanded && !engine.dragging else { return }
      notify(.clipboard, localized("Copied"), 1)
    }
    timers.changed = { [weak self] in self?.updateCompact() }
    timers.done = { [weak self] in self?.notify(.timer, localized("Time is up"), 3) }
    if widgets.disabled.contains(.timer) && widgets.disabled.contains(.focus) {
      timers.items = []
      timers.schedule()
    }
    history.configure(!smokeTest && widgets.active.contains(.clipboard))
    if widgets.active.contains(.shelf) { shelf.restore() } else { shelf.items = [] }
    let calendar = widgets.active.contains(.calendar)
    if calendar != calendarEnabled {
      agenda.load(calendar)
      calendarEnabled = calendar
    }
    hardware.notify = { [weak self] source, text, p in
      self?.notify(
        source, text, p,
        symbol: source == .power
          ? (self?.hardware.battery?.plugged == true ? "bolt.fill" : "battery.25percent")
          : (self?.hardware.airPods == true ? "airpodspro" : "hifispeaker"))
    }
    hardware.onVolume = { [weak self] level in
      guard let self, !engine.expanded else { return }
      notify(
        .audio, "\(Int((level*100).rounded()))%", 2,
        symbol: level == 0 ? "speaker.slash.fill" : "speaker.wave.2.fill", level: level)
    }
    hardware.configure(widgets.active)
    playback.changed = { [weak self] in
      guard let self else { return }
      updateCompact()
      guard let track = playback.track, track.playing else { return }
      let key = track.title + " · " + track.artist
      if lastTitle != nil && lastTitle != key && !engine.expanded {
        notify(.music, key, 1, symbol: "music.note")
      }
      lastTitle = key
    }
    let player =
      widgets.active.contains(.music)
      ? UserDefaults.standard.string(forKey: "player").flatMap(Player.init) : nil
    if player != playback.player { playback.select(player) }
    updateCompact()
  }
  var activeJob: Activity? {
    guard let event = feed.latest, widgets.active.contains(.ai),
      !UserDefaults.standard.bool(forKey: "quiet"),
      !UserDefaults.standard.bool(forKey: "mute" + Widget.ai.id),
      event.status == .running || event.status == .waiting
    else { return nil }
    return event
  }
  private var lastTitle: String?
  var pinnedActivity: Widget?
  var activities: [Widget] {
    var list: [Widget] = []
    if timers.nearest != nil { list.append(.timer) }
    if activeJob?.status == .waiting { list.append(.ai) }
    if playback.track?.playing == true { list.append(.music) }
    if activeJob?.status == .running { list.append(.ai) }
    if transfer.active { list.append(.downloads) }
    if agenda.imminent != nil { list.append(.calendar) }
    if utility.started != nil { list.append(.recorder) }
    if feed.build?.status == .running || feed.capture?.status == .running {
      list.append(.developer)
    }
    return list
  }
  func cycle(_ step: Int) {
    let list = activities
    guard list.count > 1 else { return }
    delay?.cancel()
    let index = pinnedActivity.flatMap { list.firstIndex(of: $0) } ?? 0
    pinnedActivity = list[(index + step + list.count) % list.count]
  }
  func updateCompact() {
    let list = activities
    if let pinnedActivity, !list.contains(pinnedActivity) { self.pinnedActivity = nil }
    let compact = !list.isEmpty
    if engine.compact != compact { engine.compact = compact }
  }
  var liveNotice: Notice? {
    guard engine.mode == .notification, let notice = engine.queue.first, notice.symbol == nil,
      [.clipboard, .audio, .power, .ai, .music].contains(notice.source)
    else { return nil }
    return notice
  }
  var approaching = false
  var engine = Engine() { didSet { if engine.mode != oldValue.mode { expire() } } }
  var editingCards = false
  var selected: Widget? { didSet { if selected != nil { editingCards = false } } }
  var cardPlan: CardLayout {
    layout.cards(
      widgets.cards.count, grid: grid, scale: scale, sizes: widgets.cardSizes,
      tall: widgets.cardHeights)
  }
  @ObservationIgnored var editWidgets: (() -> Void)?
  var layout = DisplayLayout(frame: .zero, inset: 0, left: nil, right: nil, offset: 0)
  var scale = 1.0
  var corner = DisplayLayout.bridgeRadius
  var cardRadius: CGFloat { corner - DisplayLayout.cardInset }
  var radius: Double { engine.expanded || engine.dragging ? corner : 12 }
  var style: NotchStyle =
    NotchStyle(rawValue: UserDefaults.standard.string(forKey: "notchStyle") ?? "") ?? .wings
  {
    didSet {
      if !smokeTest && !CommandLine.arguments.contains("--measure") {
        UserDefaults.standard.set(style.rawValue, forKey: "notchStyle")
      }
    }
  }
  var grid: GridStyle =
    GridStyle(rawValue: UserDefaults.standard.string(forKey: "widgetGrid") ?? "") ?? .square
  {
    didSet {
      if !smokeTest && !CommandLine.arguments.contains("--measure") {
        UserDefaults.standard.set(grid.rawValue, forKey: "widgetGrid")
      }
    }
  }
  var detailHeight: DetailHeight? {
    guard let selected else { return nil }
    switch selected {
    case .bluetooth, .wifi, .disk, .github, .currency, .recorder, .screenshots, .qr, .awake, .focus,
      .translate, .speedTest, .developer, .downloads:
      return .full
    case .ai: return feed.latest == nil ? .status : .summary
    case .calendar: return agenda.events?.isEmpty == false ? .full : .status
    case .audio: return hardware.output.isEmpty ? .status : .controls
    case .power: return hardware.battery == nil ? .status : .full
    case .music: return playback.track == nil ? .summary : .full
    case .actions: return .controls
    case .clipboard: return history.items.isEmpty ? .status : .full
    case .timer: return timers.items.isEmpty ? .status : .full
    case .shelf: return shelf.items.isEmpty ? .controls : .full
    case .eyedropper: return .status
    case .calculator, .network: return .controls
    case .monitor, .weather, .notes, .links, .world, .reminders:
      return .full
    }
  }
  var mini: Bool {
    engine.mode == .hover && (pinnedActivity == nil || pinnedActivity == .music)
      && playback.track?.playing == true
      && !UserDefaults.standard.bool(forKey: "skipMini")
  }
  var size: CGSize {
    if mini {
      return CGSize(width: max(328, layout.width + 76), height: layout.contentInset(style) + 68)
    }
    if approaching && engine.mode == .idle {
      return CGSize(width: layout.width, height: layout.physical ? layout.cameraHeight + 5 : 20)
    }
    return layout.size(
      liveNotice == nil ? engine.mode : .compact, scale: scale, compactHover: engine.compact,
      style: style, grid: grid,
      detail: detailHeight, count: engine.expanded ? widgets.cards.count : 4,
      sizes: engine.expanded ? widgets.cardSizes : [],
      tall: engine.expanded ? widgets.cardHeights : [])
  }
  var outline: Silhouette {
    let bridge = layout.physical && style == .bridge
    return Silhouette(
      radius: radius, neck: bridge ? layout.width : 0, bar: bridge ? layout.cameraHeight : 0,
      spread: mini || engine.expanded || engine.dragging || engine.mode == .notification ? 1 : 0)
  }
  @ObservationIgnored var delay: Task<Void, Never>?
  private(set) var merging = false
  @ObservationIgnored private var mergeTask: Task<Void, Never>?
  func interruptMerge() {
    guard merging else { return }
    mergeTask?.cancel()
    mergeTask = nil
    merging = false
  }
  func open() {
    delay?.cancel()
    interruptMerge()
    if !engine.dragging { selected = nil }
    engine.expanded = true
  }
  func close() {
    delay?.cancel()
    guard !merging else { return }
    let defaults = UserDefaults.standard
    guard engine.mode == .expanded, !defaults.bool(forKey: "reduce"),
      !defaults.bool(forKey: "eco"), !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
    else {
      finishClose()
      return
    }
    let speed =
      defaults.object(forKey: "speed") == nil ? 1 : max(0.1, defaults.double(forKey: "speed"))
    merging = true
    mergeTask = Task { [weak self] in
      do { try await Task.sleep(for: .seconds(AnimationSystem.mergeTime / speed)) } catch { return }
      self?.finishClose()
    }
  }
  private func finishClose() {
    editingCards = false
    mergeTask = nil
    merging = false
    selected = nil
    engine.expanded = false
    engine.hovering = false
  }
  @ObservationIgnored var dragFinished: (() -> Void)?
  @ObservationIgnored var movingCard = false {
    didSet {
      if oldValue != movingCard {
        if !movingCard { dragFinished?() }
        resumeHover()
      }
    }
  }
  @ObservationIgnored var menuDepth = 0 {
    didSet { resumeHover() }
  }
  private func resumeHover() {
    delay?.cancel()
    if !engine.hovering && engine.expanded { hover(false) }
  }
  func hover(_ inside: Bool) {
    delay?.cancel()
    if inside { interruptMerge() }
    engine.hovering = inside
    guard !movingCard, menuDepth == 0 else { return }
    let defaults = UserDefaults.standard
    if !inside && defaults.bool(forKey: "pinned") { return }
    let seconds =
      inside ? max(mini ? 0.85 : 0, defaults.object(forKey: "delay") as? Double ?? 0.24) : 0.32
    delay = Task { [weak self] in
      do { try await Task.sleep(for: .seconds(seconds)) } catch { return }
      guard let self, !engine.dragging else { return }
      if !inside && engine.expanded {
        close()
        return
      }
      engine.completeHover(inside)
      if !engine.expanded { selected = nil }
    }
  }
  var widgets =
    (UserDefaults.standard.data(forKey: "widgets").flatMap {
      try? JSONDecoder().decode(WidgetManager.self, from: $0)
    } ?? WidgetManager()).migrated()
  {
    didSet {
      if oldValue.current != widgets.current {
        selected = nil
        editingCards = false
      }
      if let selected, widgets.disabled.contains(selected) { self.selected = nil }
      engine.queue.removeAll { widgets.disabled.contains($0.source) }
      if oldValue.disabled != widgets.disabled { configure() }
      if !smokeTest && !CommandLine.arguments.contains("--measure") {
        UserDefaults.standard.set(try? JSONEncoder().encode(widgets), forKey: "widgets")
      }
    }
  }
}
